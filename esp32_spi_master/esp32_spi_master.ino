#include <SPI.h>

// =============================================================================
// ESP32 Dual-Terminal Multiplexed Firmware (SPI Master + UART2 + CTS/RTS)
// for Altera DE2-115 APB-UART (25 MHz)
//
// Wiring (ESP32 3.3V <-> DE2-115 JP5 GPIO[7:0], 9 day):
//   SPI (VSPI):
//     GPIO 5  (CS)   <-> DE2 GPIO[4] (PIN_AC21, JP5 Pin 5) - SPI_CS_N
//     GPIO 18 (SCK)  <-> DE2 GPIO[5] (PIN_Y16,  JP5 Pin 6) - SPI_SCLK
//     GPIO 23 (MOSI) <-> DE2 GPIO[6] (PIN_AD21, JP5 Pin 7) - SPI_MOSI
//     GPIO 19 (MISO) <-> DE2 GPIO[7] (PIN_AE16, JP5 Pin 8) - SPI_MISO
//   UART2 (HardwareSerial 2):
//     GPIO 16 (RX2)  <-- DE2 GPIO[0] (PIN_AB22, JP5 Pin 1) - UART_TX
//     GPIO 17 (TX2)  --> DE2 GPIO[1] (PIN_AC15, JP5 Pin 2) - UART_RX
//   Hardware Flow Control (CTS_N / RTS_N):
//     GPIO 21 (OUT)  --> DE2 GPIO[2] (PIN_AB21, JP5 Pin 3) - UART_CTS_N
//     GPIO 22 (IN)   <-- DE2 GPIO[3] (PIN_Y17,  JP5 Pin 4) - UART_RTS_N
//   Interrupt (IRQ):
//     GPIO 25 (IN)   <-- DE2 GPIO[8] (PIN_AD15, JP5 Pin 9) - UART_IRQ
//   Ground:
//     ESP32 GND      <-> DE2 GND     (JP5 Pin 12)
// =============================================================================

static const int PIN_SCK     = 18;
static const int PIN_MISO    = 19;
static const int PIN_MOSI    = 23;
static const int PIN_CS      = 5;

static const int PIN_RX2     = 16; // Nhan tu FPGA UART_TX
static const int PIN_TX2     = 17; // Phat vao FPGA UART_RX

static const int PIN_CTS_OUT = 21; // Dieu khien UART_CTS_N cua FPGA (0=cho phep phat)
static const int PIN_RTS_IN  = 22; // Doc chan UART_RTS_N tu FPGA (1=FPGA ban/chua doc)
static const int PIN_IRQ_IN  = 25; // Doc chan UART_IRQ tu FPGA (JP5 Pin 9, GPIO[8], PIN_AD15)

static const uint8_t TAG_SPI_CH  = 0x11;
static const uint8_t TAG_UART_CH = 0x12;
static const uint8_t TAG_CMD     = 0x13;
static const uint8_t TAG_MSG     = 0x14;

static SPISettings spiCfg(500000, MSBFIRST, SPI_MODE0);

// APB Register indices (cmd[3:0] = paddr[5:2])
static const uint8_t REG_TXDATA = 0x0;
static const uint8_t REG_RXDATA = 0x1;
static const uint8_t REG_CFG    = 0x2;
static const uint8_t REG_CTRL   = 0x3;
static const uint8_t REG_STAT   = 0x4;
static const uint8_t REG_BAUD   = 0x5;
static const uint8_t REG_IER    = 0x6;

static uint32_t currentBaud = 115200;
static uint8_t  rxTagState  = 0;

// Flow-control & Interrupt demo states
static bool ctsVal     = false; // 0 = active-low CTS enabled by default
static bool rxHold     = false; // true = pause auto-reading RXDATA to keep rx_done=1 & rts_n=1
static bool rtsRespect = false; // true = hold TX2 queue while rts_n == 1
static int  lastRts    = -1;

static volatile bool     irqFlag  = false;
static volatile uint32_t irqCount = 0;
static bool              irqMode  = false; // false = polling SPI, true = Interrupt-driven RX
static int               lastIrq  = -1;

void IRAM_ATTR onFpgaIrq() {
  irqFlag = true;
  irqCount++;
}

// Small FIFO queue for UART2 TX2 bytes (prevents single-buffer overrun on FPGA RX & supports flow control)
static uint8_t  uart2TxQ[256];
static uint16_t qHead = 0;
static uint16_t qTail = 0;
static uint32_t lastTx2Us = 0;

inline bool q_empty() { return qHead == qTail; }
inline uint16_t q_count() { return (uint16_t)((qHead - qTail) & 0xFF); }

void q_push(uint8_t b) {
  uint16_t next = (uint16_t)((qHead + 1) & 0xFF);
  if (next != qTail) {
    uart2TxQ[qHead] = b;
    qHead = next;
  }
}

uint8_t q_pop() {
  uint8_t b = uart2TxQ[qTail];
  qTail = (uint16_t)((qTail + 1) & 0xFF);
  return b;
}

uint8_t spi2apb_xfer(uint8_t cmd, uint32_t wdata, uint32_t &rdata) {
  uint8_t tx[7] = {
    cmd,
    0x00,
    (uint8_t)((wdata >> 24) & 0xFF),
    (uint8_t)((wdata >> 16) & 0xFF),
    (uint8_t)((wdata >> 8)  & 0xFF),
    (uint8_t)(wdata & 0xFF),
    0x00
  };
  uint8_t rx[7] = {0};

  SPI.beginTransaction(spiCfg);
  digitalWrite(PIN_CS, LOW);
  delayMicroseconds(2);
  for (int i = 0; i < 7; i++) {
    rx[i] = SPI.transfer(tx[i]);
  }
  delayMicroseconds(2);
  digitalWrite(PIN_CS, HIGH);
  SPI.endTransaction();
  delayMicroseconds(5);

  rdata = ((uint32_t)rx[2] << 24) |
          ((uint32_t)rx[3] << 16) |
          ((uint32_t)rx[4] << 8)  |
          ((uint32_t)rx[5]);
  return rx[6];
}

uint8_t reg_read(uint8_t idx, uint32_t &val) {
  return spi2apb_xfer(idx & 0x0F, 0, val);
}

uint8_t reg_write(uint8_t idx, uint32_t val) {
  uint32_t dummy = 0;
  return spi2apb_xfer(0x80 | (idx & 0x0F), val, dummy);
}

void send_tagged_byte(uint8_t tag, uint8_t b) {
  uint8_t pkt[2] = { tag, b };
  Serial.write(pkt, 2);
}

void send_msg(const char *str) {
  for (size_t i = 0; str[i] != '\0'; i++) {
    send_tagged_byte(TAG_MSG, (uint8_t)str[i]);
  }
  send_tagged_byte(TAG_MSG, '\n');
}

void send_pins_msg() {
  int rtsNow = digitalRead(PIN_RTS_IN) ? 1 : 0;
  int irqNow = digitalRead(PIN_IRQ_IN) ? 1 : 0;
  uint32_t cntNow = irqCount;
  char buf[160];
  snprintf(buf, sizeof(buf),
           "[FLOW PINS] cts_n=%d | rts_n=%d | irq=%d | irq_cnt=%lu | irqmode=%s | rxhold=%d | flow=%s | tx2_queued=%u",
           ctsVal ? 1 : 0, rtsNow, irqNow, (unsigned long)cntNow,
           irqMode ? "ON" : "OFF", rxHold ? 1 : 0,
           rtsRespect ? "ON" : "OFF", (unsigned)q_count());
  send_msg(buf);
}

void send_status_msg() {
  uint32_t tx = 0, cfg = 0, stat = 0, baud = 0, ier = 0;
  reg_read(REG_TXDATA, tx);
  reg_read(REG_CFG,    cfg);
  reg_read(REG_STAT,   stat);
  reg_read(REG_BAUD,   baud);
  reg_read(REG_IER,    ier);
  int rtsNow = digitalRead(PIN_RTS_IN) ? 1 : 0;
  int irqNow = digitalRead(PIN_IRQ_IN) ? 1 : 0;
  char buf[224];
  snprintf(buf, sizeof(buf),
           "[FPGA STAT] TX=0x%02X CFG=0x%02X STAT=0x%02X(tx_done=%u,rx_done=%u,par=%u,rx_dis=%u,frm=%u,ovr=%u) BAUD=0x%04X IER=0x%02X | cts_n=%d rts_n=%d irq=%d (%lu baud)",
           (unsigned)(tx & 0xFF),
           (unsigned)(cfg & 0x7F),
           (unsigned)(stat & 0xFF),
           (unsigned)((stat >> 0) & 1),
           (unsigned)((stat >> 1) & 1),
           (unsigned)((stat >> 2) & 1),
           (unsigned)((stat >> 5) & 1),
           (unsigned)((stat >> 6) & 1),
           (unsigned)((stat >> 7) & 1),
           (unsigned)(baud & 0xFFFF),
           (unsigned)(ier & 0x07),
           ctsVal ? 1 : 0,
           rtsNow,
           irqNow,
           (unsigned long)currentBaud);
  send_msg(buf);
}

void fpga_uart_send_byte(uint8_t b) {
  // If CTS_N is deasserted (1) and FPGA is already waiting in WAIT_CTS (tx_done==0),
  // wait only briefly so we report clearly instead of hanging indefinitely.
  uint32_t t0 = millis();
  uint32_t stat = 0;
  uint32_t limit = ctsVal ? 10 : 100;
  while (millis() - t0 < limit) {
    reg_read(REG_STAT, stat);
    if (stat & 0x01) break;
    delayMicroseconds(50);
  }
  if ((stat & 0x01) == 0) {
    send_msg(ctsVal
             ? "[FLOW] FPGA dang cho WAIT_CTS (cts_n=1, tx_done=0). Hay go 'cts 0' de nhay TX!"
             : "[ERR] Timeout STAT.tx_done=1 (Kiem tra GPIO 21 <-> GPIO[2] UART_CTS_N!)");
    return;
  }
  reg_write(REG_TXDATA, b);
  reg_write(REG_CTRL, 0x00000001); // start_tx = 1
}

void handle_ctrl_cmd(uint8_t cmd) {
  if (cmd == 'S') {
    send_status_msg();
  } else if (cmd == 'P') {
    send_pins_msg();
  } else if (cmd == 'R') {
    reg_write(REG_CTRL, 0x00000100); // soft_rst = 1
    delay(2);
    reg_write(REG_CFG, 0x00000003);  // 8N1
    currentBaud = 115200;
    Serial2.updateBaudRate(currentBaud);
    ctsVal = false;
    digitalWrite(PIN_CTS_OUT, LOW);
    rxHold = false;
    rtsRespect = false;
    irqMode = false;
    noInterrupts();
    irqFlag = false;
    irqCount = 0;
    interrupts();
    qHead = qTail = 0;
    send_msg("[ESP32] Da soft-reset FPGA & dat 115200 8N1 (cts_n=0, rxhold=0, flow=OFF, IER=0x0, irqmode=OFF).");
    send_status_msg();
  } else if (cmd == 'c' || cmd == 'C') {
    ctsVal = (cmd == 'C');
    digitalWrite(PIN_CTS_OUT, ctsVal ? HIGH : LOW);
    send_msg(ctsVal
             ? "[FLOW] Da keo cts_n = 1 (Tam dung FPGA UART_TX o WAIT_CTS)."
             : "[FLOW] Da ha cts_n = 0 (Cho phep FPGA UART_TX phat binh thuong).");
  } else if (cmd == 'h' || cmd == 'H') {
    rxHold = (cmd == 'H');
    send_msg(rxHold
             ? "[FLOW] rxhold = 1 (Tam dung doc RXDATA -> rx_done=1 & rts_n=1 se giu nguyen khi co byte moi)."
             : "[FLOW] rxhold = 0 (Tu dong doc RXDATA va xoa rts_n).");
  } else if (cmd == 'f' || cmd == 'F') {
    rtsRespect = (cmd == 'F');
    send_msg(rtsRespect
             ? "[FLOW] flow = ON (ESP32 TX2 dung phat khi rts_n == 1 de chong Overrun)."
             : "[FLOW] flow = OFF (ESP32 TX2 phat thang khong doi rts_n).");
  } else if (cmd == 'd' || cmd == 'D') {
    uint32_t cfg = 0;
    reg_read(REG_CFG, cfg);
    uint32_t nextCfg = (cmd == 'D') ? (cfg | (1u << 6)) : (cfg & ~(1u << 6));
    uint8_t st = reg_write(REG_CFG, nextCfg);
    char buf[96];
    snprintf(buf, sizeof(buf), "[FLOW] Set CFG.rx_dis=%d (CFG=0x%02X, spi_st=0x%02X)",
             (cmd == 'D') ? 1 : 0, (unsigned)(nextCfg & 0x7F), st);
    send_msg(buf);
  } else if (cmd >= 'k' && cmd <= 'r') {
    uint8_t val = (uint8_t)(cmd - 'k');
    uint8_t st = reg_write(REG_IER, val);
    char buf[96];
    snprintf(buf, sizeof(buf), "[IRQ] Set IER=0x%X (tx_done=%u, rx_done=%u, err=%u, spi_st=0x%02X)",
             (unsigned)val, (unsigned)(val & 1), (unsigned)((val >> 1) & 1),
             (unsigned)((val >> 2) & 1), st);
    send_msg(buf);
  } else if (cmd == 'i' || cmd == 'I') {
    irqMode = (cmd == 'I');
    if (irqMode && digitalRead(PIN_IRQ_IN) == HIGH) {
      irqFlag = true;
    }
    send_msg(irqMode
             ? "[IRQ] irqmode = ON (ESP32 CHI doc STAT/RXDATA khi co ngat phan cung IRQ)."
             : "[IRQ] irqmode = OFF (ESP32 poll STAT qua SPI binh thuong).");
  } else if (cmd == 'x') {
    noInterrupts();
    irqCount = 0;
    irqFlag = false;
    interrupts();
    send_msg("[IRQ] Da xoa bo dem irq_cnt = 0.");
  } else {
    uint32_t rate = 0;
    uint32_t breg = 0x900D;
    switch (cmd) {
      case '1': rate = 9600;   breg = 0xC0A2; break;
      case '2': rate = 19200;  breg = 0x6051; break;
      case '3': rate = 38400;  breg = 0xB028; break;
      case '4': rate = 57600;  breg = 0x201B; break;
      case '5': rate = 115200; breg = 0x900D; break;
      case '6': rate = 230400; breg = 0xD006; break;
      case '7': rate = 460800; breg = 0x6003; break;
      case '8': rate = 921600;  breg = 0xB001; break;
      case '9': rate = 1562500; breg = 0x0001; break;
      default:
        send_msg("[ERR] Ma lenh khong hop le.");
        return;
    }
    // Doi TX/RX ranh de tranh loi APB E4 (PSLVERR) khi ghi thanh ghi BAUD
    Serial2.flush();
    uint32_t t0 = millis();
    uint32_t stat = 0;
    while (millis() - t0 < 50) {
      reg_read(REG_STAT, stat);
      if ((stat & 0x01) && !(stat & 0x08)) break; // tx_done==1 && rx_busy==0
      delayMicroseconds(50);
    }
    uint8_t st = reg_write(REG_BAUD, breg);
    currentBaud = rate;
    Serial2.updateBaudRate(currentBaud);
    delay(2);
    while (Serial2.available() > 0) {
      Serial2.read();
    }
    char buf[96];
    snprintf(buf, sizeof(buf), "[ESP32] Doi baud=%lu (BAUD=0x%04X, spi_st=0x%02X)",
             (unsigned long)currentBaud, (unsigned)breg, st);
    send_msg(buf);
  }
}

void setup() {
  pinMode(PIN_CTS_OUT, OUTPUT);
  digitalWrite(PIN_CTS_OUT, LOW); // cts_n = 0 mac dinh
  pinMode(PIN_RTS_IN, INPUT);
  pinMode(PIN_IRQ_IN, INPUT);
  attachInterrupt(digitalPinToInterrupt(PIN_IRQ_IN), onFpgaIrq, RISING);

  Serial.begin(115200);
  Serial2.setRxBufferSize(1024);
  Serial2.begin(currentBaud, SERIAL_8N1, PIN_RX2, PIN_TX2);

  pinMode(PIN_CS, OUTPUT);
  digitalWrite(PIN_CS, HIGH);
  SPI.begin(PIN_SCK, PIN_MISO, PIN_MOSI, PIN_CS);
  delay(300);

  reg_write(REG_CTRL, 0x00000100); // soft_rst
  delay(2);
  reg_write(REG_CFG, 0x00000003);  // 8N1
  lastRts = digitalRead(PIN_RTS_IN) ? 1 : 0;
  lastIrq = digitalRead(PIN_IRQ_IN) ? 1 : 0;

  send_msg("[ESP32] Dual-Terminal + CTS/RTS + IRQ Ready (115200 8N1)!");
  send_status_msg();
}

void loop() {
  // 0. Theo doi bien thien canh chan vat ly UART_RTS_N (GPIO 22) & UART_IRQ (GPIO 25)
  int rtsNow = digitalRead(PIN_RTS_IN) ? 1 : 0;
  if (rtsNow != lastRts) {
    char buf[64];
    snprintf(buf, sizeof(buf), "[FLOW] rts_n thay doi: %d -> %d", lastRts, rtsNow);
    lastRts = rtsNow;
    send_msg(buf);
  }

  int irqNow = digitalRead(PIN_IRQ_IN) ? 1 : 0;
  if (irqNow != lastIrq) {
    char buf[80];
    snprintf(buf, sizeof(buf), "[IRQ] irq_pin thay doi: %d -> %d (irq_cnt=%lu)",
             lastIrq, irqNow, (unsigned long)irqCount);
    lastIrq = irqNow;
    send_msg(buf);
  }

  // 1. Nhan khung 2-byte tu PC Bridge -> day ra SPI hoac UART2 queue hoac lenh ctrl
  while (Serial.available() > 0) {
    uint8_t b = (uint8_t)Serial.read();
    if (rxTagState == 0) {
      if (b == TAG_SPI_CH || b == TAG_UART_CH || b == TAG_CMD) {
        rxTagState = b;
      }
    } else {
      uint8_t tag = rxTagState;
      rxTagState = 0;
      if (tag == TAG_SPI_CH) {
        fpga_uart_send_byte(b);
      } else if (tag == TAG_UART_CH) {
        // Always enqueue UART2 TX2 bytes so we pace them safely for FPGA single-buffer RX
        q_push(b);
      } else if (tag == TAG_CMD) {
        handle_ctrl_cmd(b);
      }
    }
  }

  // 2. Doc RXDATA qua SPI (polling khi irqmode=OFF, hoac chi doc khi co IRQ neu irqmode=ON)
  uint32_t curStat = 0;
  if (!rxHold) {
    bool shouldPoll = !irqMode || irqFlag || (digitalRead(PIN_IRQ_IN) == HIGH);
    if (shouldPoll) {
      irqFlag = false;
      reg_read(REG_STAT, curStat);
      if (curStat & 0x02) {
        uint32_t rd = 0;
        reg_read(REG_RXDATA, rd);
        send_tagged_byte(TAG_SPI_CH, (uint8_t)(rd & 0xFF));
        curStat &= ~0x02u;
      }
    }
  }

  // 3. Xa hang doi UART2 TX2 tung byte mot, dam bao khong gay Overrun cho bo dem don cua FPGA
  if (!q_empty()) {
    uint32_t bitPaceUs = (currentBaud >= 115200) ? 1000 : (uint32_t)(15000000UL / currentBaud);
    bool rtsOk = !rtsRespect || (digitalRead(PIN_RTS_IN) == LOW);
    bool rxReady = rxHold || (irqMode ? (digitalRead(PIN_RTS_IN) == LOW) : ((curStat & 0x02) == 0));
    if (rtsOk && rxReady && (uint32_t)(micros() - lastTx2Us) >= bitPaceUs) {
      Serial2.write(q_pop());
      Serial2.flush();
      lastTx2Us = micros();
    }
  }

  // 4. Thu du lieu tu FPGA UART_TX (qua RX2 = GPIO 16) -> day ve Terminal 2
  while (Serial2.available() > 0) {
    uint8_t b = (uint8_t)Serial2.read();
    send_tagged_byte(TAG_UART_CH, b);
  }
}
