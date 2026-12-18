# Hướng dẫn Demo 2 Terminal song song + CTS/RTS + Interrupt: Altera DE2-115 + 1 ESP32

Trong mô hình này, bạn **chỉ dùng duy nhất 1 bo mạch ESP32** (không cần mạch USB-UART rời) nhưng vẫn mở được **2 cửa sổ Terminal song song trên Laptop** và **kiểm chứng đầy đủ cả điều khiển luồng phần cứng `CTS_N`/`RTS_N` lẫn ngắt phần cứng `IRQ`** đi qua phần cứng FPGA thật:
* **Terminal 1 — SPI Master (`/tmp/ttySPI`)**: Giao tiếp với FPGA qua bus **SPI 4 dây** (`spi2apb`).
* **Terminal 2 — UART Peer (`/tmp/ttyUART`)**: Giao tiếp với FPGA qua đường **UART vật lý thật** (`Serial2` GPIO 16 / GPIO 17 của ESP32).
* **Cửa sổ Bridge (`start_dual_bridge.sh`)**: Vừa tách 2 luồng PTY, vừa cho phép điều khiển **`CTS_N`** (`GPIO 21`), theo dõi **`RTS_N`** (`GPIO 22`), bắt ngắt phần cứng **`UART_IRQ`** (`GPIO 25`), bật/tắt `rxhold`, `flow on`, `ier`, `irqmode`.

---

## 1. Sơ đồ truyền 2 Terminal song song + CTS/RTS qua DE2-115

```mermaid
flowchart LR
    subgraph PC["Laptop (3 cửa sổ)"]
        T1["Terminal 1: SPI Master<br/>(open_terminal_1_spi.sh)<br/>👉 Gõ chữ ở đây"]
        T2["Terminal 2: UART Peer<br/>(open_terminal_2_uart.sh)<br/>👉 Gõ chữ ở đây"]
        BR["Bridge Nền<br/>(start_dual_bridge.sh)<br/>Lệnh: stat, pins, cts 0/1, rxhold 0/1,<br/>flow on/off, rxdis 0/1, ier, irqmode, baud"]
        T1 <--> BR
        T2 <--> BR
    end

    subgraph ESP["ESP32 (3.3V)"]
        SPI_M["VSPI Master<br/>(GPIO 5, 18, 23, 19)"]
        U2["UART2 Peer (Serial2)<br/>RX2=GPIO16, TX2=GPIO17"]
        FC["Flow & IRQ GPIO<br/>CTS_OUT=GPIO21, RTS_IN=GPIO22<br/>IRQ_IN=GPIO25"]
    end

    subgraph DE2["Kit Altera DE2-115 (25 MHz tu CLOCK_50/2)"]
        SPI_S["spi2apb<br/>(SPI Slave)"]
        UART_IP["apb_uart<br/>(UART Core)"]
        LED["LEDG[3:0]<br/>tx_done, rx_done, par, irq"]
        SPI_S <-->|APB4| UART_IP
        UART_IP --> LED
    end

    BR <-->|"1 cáp USB duy nhất<br/>(/dev/ttyUSB0)"| ESP
    SPI_M <-->|"SPI 4 dây<br/>JP5 GPIO[4..7]"| SPI_S
    U2 <-->|"UART TX/RX<br/>JP5 GPIO[0..1]"| UART_IP
    FC <-->|"CTS_N / RTS_N / IRQ<br/>JP5 GPIO[2,3,8]"| UART_IP
```

---

## 2. Kiểm tra an toàn & Jumper trên DE2-115 trước khi cắm dây

1. **Jumper `JP6` trên DE2-115**: Phải cắm ở mức **`3.3V`** (cấp áp 3.3V cho Bank 4 của toàn bộ chân `GPIO[0..7]` trên header `JP5`).
2. **Công tắc `RUN/PROG` (SW19)**: Gạt về vị trí **`RUN`**.
3. **Cảnh báo chân nguồn trên header `JP5` (40-pin)**:
   * **Pin 11** trên `JP5` là **`+5V`** — **TUYỆT ĐỐI KHÔNG CẮM NHẦM** vào ESP32.
   * **Pin 12** và **Pin 30** trên `JP5` là **`GND`**.

---

## 3. Bảng cắm dây giữa ESP32 và DE2-115 (`JP5`) — Đầy đủ 10 dây (gồm CTS_N, RTS_N & IRQ)

| Nhóm | Chân trên ESP32 | Chân trên DE2-115 (`JP5`) | Pin FPGA | Tín hiệu RTL | Chức năng / Chiều truyền |
| :--- | :--- | :--- | :---: | :--- | :--- |
| **SPI** | **`GPIO 5`** (CS) | **`GPIO[4]`** (JP5 Pin 5) | `PIN_AC21` | `SPI_CS_N` | ESP32 $\rightarrow$ FPGA (Chip Select) |
| **SPI** | **`GPIO 18`** (SCK) | **`GPIO[5]`** (JP5 Pin 6) | `PIN_Y16` | `SPI_SCLK` | ESP32 $\rightarrow$ FPGA (Clock Mode 0) |
| **SPI** | **`GPIO 23`** (MOSI) | **`GPIO[6]`** (JP5 Pin 7) | `PIN_AD21` | `SPI_MOSI` | ESP32 $\rightarrow$ FPGA (Dữ liệu SPI vào) |
| **SPI** | **`GPIO 19`** (MISO) | **`GPIO[7]`** (JP5 Pin 8) | `PIN_AE16` | `SPI_MISO` | FPGA $\rightarrow$ ESP32 (Dữ liệu SPI ra) |
| **UART** | **`GPIO 16`** (`RX2`) | **`GPIO[0]`** (JP5 Pin 1) | `PIN_AB22` | `UART_TX` | **FPGA phát $\rightarrow$ ESP32 RX2 nhận** |
| **UART** | **`GPIO 17`** (`TX2`) | **`GPIO[1]`** (JP5 Pin 2) | `PIN_AC15` | `UART_RX` | **ESP32 TX2 phát $\rightarrow$ FPGA nhận** |
| **Flow** | **`GPIO 21`** (`OUT`) | **`GPIO[2]`** (JP5 Pin 3) | `PIN_AB21` | `UART_CTS_N` | **ESP32 $\rightarrow$ FPGA (`0`: cho TX phát, `1`: giữ `WAIT_CTS`)** |
| **Flow** | **`GPIO 22`** (`IN`) | **`GPIO[3]`** (JP5 Pin 4) | `PIN_Y17` | `UART_RTS_N` | **FPGA $\rightarrow$ ESP32 (`1`: báo RX đầy hoặc `rx_dis=1`)** |
| **IRQ** | **`GPIO 25`** (`IN`) | **`GPIO[8]`** (JP5 Pin 9) | `PIN_AD15` | `UART_IRQ` | **FPGA $\rightarrow$ ESP32 (Ngắt mức cao khi có sự kiện trong `IER`)** |
| **Mass** | **`GND`** | **`GND`** (JP5 Pin 12) | — | `GND` | **Chung mass giữa ESP32 và DE2-115** |

> *(Chú ý: Chân **Pin 11** ngay cạnh **Pin 9** trên `JP5` là **`+5V`** — cẩn thận không cắm nhầm dây `GPIO 25` vào Pin 11!)*

### Đèn LED & Nút nhấn trên DE2-115:
* **`KEY[0]`** (`PIN_M23`): Nút Reset (không nhấn = chạy; nhấn giữ = reset cứng mạch FPGA).
* **`LEDG[0]`** (`PIN_E21`): **`tx_done`** — Sáng khi kênh phát rảnh (tắt khi đang phát hoặc đang đứng chờ ở `WAIT_CTS` do `cts_n = 1`).
* **`LEDG[1]`** (`PIN_E22`): **`rx_done`** — Sáng khi FPGA vừa nhận xong byte (tắt ngay khi SPI đọc `RXDATA`).
* **`LEDG[2]`** (`PIN_E25`): **`parity_err`** | **`LEDG[3]`** (`PIN_E24`): **`irq`**.

---

## 4. Các lệnh nạp và mở 2 Terminal song song

Đứng tại thư mục `/home/kien/Documents/uart`:

### Bước 1: Nạp FPGA DE2-115 (chỉ cần nạp nếu chưa nạp bản `25 MHz` mới nhất)
```bash
bash UART/synth/quartus_de2/program_de2.sh
```
* **Kỳ vọng:** Báo `Nap thanh cong!` và đèn **`LEDG[0]`** trên DE2-115 bật sáng.

### Bước 2: Cắm cáp USB ESP32 vào PC, nạp firmware Dual-Terminal + CTS/RTS
```bash
ls -l /dev/ttyUSB*
bash UART/esp32_spi_master/build_and_flash_esp32.sh /dev/ttyUSB0
```

### Bước 3: Khởi động cầu nối Bridge (Cửa sổ gốc — giữ chạy nền)
```bash
bash UART/esp32_spi_master/start_dual_bridge.sh /dev/ttyUSB0
```
* **Kỳ vọng:** In `[FPGA STAT] ... | cts_n=0 rts_n=0` và mở 2 cổng `/tmp/ttySPI`, `/tmp/ttyUART`.

### Bước 4: Mở 2 cửa sổ Terminal mới song song để Demo chat 2 chiều
* **Cửa sổ Terminal 1 (SPI Master — `/tmp/ttySPI`):**
```bash
bash UART/esp32_spi_master/open_terminal_1_spi.sh
```

* **Cửa sổ Terminal 2 (UART Peer — `/tmp/ttyUART`):**
```bash
bash UART/esp32_spi_master/open_terminal_2_uart.sh
```
*(Thoát `picocom` ở Terminal 1 hoặc 2: nhấn **`Ctrl + A`** rồi nhấn **`X`**).*

---

## 5. Kịch bản Demo trực tiếp (Chat 2 chiều + CTS_N + RTS_N + Interrupt IRQ)

### 5.1. Demo chat 2 chiều thông thường
1. Gõ `Hello from SPI` ở **Terminal 1** $\rightarrow$ hiện ngay ở **Terminal 2**.
2. Gõ `Reply via UART` ở **Terminal 2** $\rightarrow$ hiện ngay ở **Terminal 1**.

### 5.2. Demo điều khiển luồng phát `UART_CTS_N` (trạng thái `WAIT_CTS` của `uart_tx`)
1. Tại cửa sổ **Bridge**, gõ `cts 1` + **Enter** $\rightarrow$ ESP32 kéo `GPIO 21 = 1` (`UART_CTS_N = 1`).
2. Sang **Terminal 1**, gõ ký tự `A`:
   * Quan sát đèn **`LEDG[0]` (`tx_done`) tắt đi** (FPGA đang giữ ký tự `'A'` ở `WAIT_CTS`), và **Terminal 2 KHÔNG nhận được chữ `A`**.
   * Gõ `stat` ở Bridge $\rightarrow$ thấy `tx_done=0, cts_n=1`.
3. Tại cửa sổ **Bridge**, gõ `cts 0` + **Enter** $\rightarrow$ ESP32 kéo `GPIO 21 = 0`:
   * Ngay lập tức chữ **`A` bật hiện ra trên Terminal 2** và đèn **`LEDG[0]` sáng trở lại**.

### 5.3. Demo điều khiển luồng nhận `UART_RTS_N` và chống Overrun
1. Tại cửa sổ **Bridge**, gõ `rxhold 1` + **Enter** (tạm dừng ESP32 tự đọc `RXDATA` qua SPI) và gõ `flow on` + **Enter** (bật chế độ ESP32 TX2 tuân thủ `rts_n`).
2. Sang **Terminal 2**, gõ ký tự `B`:
   * Đèn **`LEDG[1]` (`rx_done`) bật sáng giữ nguyên** trên DE2-115.
   * Trên cửa sổ **Bridge** lập tức tự in ra: `[FLOW] rts_n thay doi: 0 -> 1`.
3. Vẫn đang giữ `rxhold 1`, gõ tiếp chữ `C` rồi `D` ở **Terminal 2**:
   * Vì `flow on` đang bật và thấy `rts_n == 1`, ESP32 giữ `C`, `D` trong hàng đợi (`pins` sẽ báo `tx2_queued=2`), **không ghi đè gây Overrun**.
4. Tại cửa sổ **Bridge**, gõ `rxhold 0` + **Enter**:
   * ESP32 đọc `'B'` qua SPI (hiện `'B'` sang **Terminal 1**), FPGA lập tức hạ **`rts_n: 1 -> 0`**, ESP32 tự động đẩy nốt `'C'`, `'D'` sang FPGA $\rightarrow$ **Terminal 1 nhận đủ cả `BCD` không mất ký tự nào (`ovr=0`)** và đèn `LEDG[1]` tắt sạch!

### 5.4. Demo `CFG.rx_dis` điều khiển `UART_RTS_N`
* Gõ `rxdis 1` tại **Bridge** $\rightarrow$ ngay lập tức thấy `[FLOW] rts_n thay doi: 0 -> 1` (dù `rx_done = 0`, đúng phương trình `rts_n = rx_dis || rx_done` trong `uart_rx.v`).
* Gõ `rxdis 0` tại **Bridge** $\rightarrow$ thấy `[FLOW] rts_n thay doi: 1 -> 0`.

### 5.5. Demo Ngắt phần cứng `UART_IRQ` (`IER` + `GPIO 25` + `LEDG[3]`)

Trong RTL ([apb_uart.v](file:///home/kien/Documents/uart/UART/rtl/apb_uart.v#L205-L218)), tín hiệu ngắt **`irq`** là ngắt **tích cực mức cao (Level-Triggered, Active-High)** được đưa song song ra đèn **`LEDG[3]` (`PIN_E24`)** và chân **`JP5 Pin 9` (`GPIO[8]`, `PIN_AD15`)** $\rightarrow$ **`ESP32 GPIO 25`** (gắn `attachInterrupt(..., RISING)`):

$$\text{irq} = (\text{IER}[0] \land \text{tx\_done}) \;\lor\; (\text{IER}[1] \land \text{rx\_done}) \;\lor\; (\text{IER}[2] \land (\text{parity\_err} \lor \text{frame\_err} \lor \text{overrun}))$$

#### Bảng lệnh điều khiển IRQ nhanh tại cửa sổ Bridge
| Lệnh tại Bridge | Tác dụng |
| :--- | :--- |
| `ier off` *(hoặc `ier 0`)* | Tắt toàn bộ nguồn ngắt (`IER = 0x0`) |
| `ier tx` *(hoặc `ier 1`)* | Bật ngắt hoàn tất phát (`IER[0] = 1`) |
| `ier rx` *(hoặc `ier 2`)* | Bật ngắt nhận được byte mới (`IER[1] = 1`) |
| `ier err` *(hoặc `ier 4`)* | Bật ngắt lỗi Parity / Framing / Overrun (`IER[2] = 1`) |
| `ier all` *(hoặc `ier 7`)* | Bật cả 3 nguồn ngắt (`IER = 0x7`) |
| `irqmode on` / `irqmode off` | `on`: ESP32 **tắt polling**, chỉ đọc `RXDATA` khi có ngắt `GPIO 25` |
| `irqclr` | Đưa bộ đếm ngắt `irq_cnt` về `0` |
| `pins` / `stat` | Kiểm tra nhanh `IER=0x..`, `irq=0/1`, `irq_cnt=...`, `irqmode=ON/OFF` |

---

#### 5.5.1. Kịch bản 1 — `IER[1]`: Ngắt khi nhận xong dữ liệu (`rx_done`)
* **Mục đích:** Chứng minh `irq` bật lên mức `1` khi có byte mới chưa đọc, và tự xóa về `0` khi đọc `RXDATA`.
1. Tại **Bridge**: gõ lần lượt:
   ```text
   rst
   ier rx
   rxhold 1
   ```
   *(Lúc này `IER=0x02`, `LEDG[3]` tắt, `irq=0`).*
2. Sang **Terminal 2** (`UART Peer`), gõ **`A`** + **Enter** *(hoặc bất kỳ chuỗi ngắn nào)*:
   * **Trên DE2-115:** **`LEDG[1]` (`rx_done`)** và **`LEDG[3]` (`irq`)** cùng bật sáng; **`rts_n` lên `1`**.
   * **Trên Bridge:** tự động hiện `[FLOW] rts_n thay doi: 0 -> 1` và `[IRQ] irq_pin thay doi: 0 -> 1 (irq_cnt=1)`.
   * Gõ `stat` ở Bridge $\rightarrow$ thấy `STAT.rx_done=1`, `IER=0x02`, `irq=1`.
3. Tại **Bridge**: gõ `rxhold 0` + **Enter**:
   * ESP32 đọc `RXDATA` qua SPI $\rightarrow$ chữ **`A` hiện sang Terminal 1**.
   * FPGA xóa `rx_done=0` $\rightarrow$ **`LEDG[1]` & `LEDG[3]` tắt ngay**, Bridge báo `[IRQ] irq_pin thay doi: 1 -> 0`.

---

#### 5.5.2. Kịch bản 2 — Chế độ Interrupt-driven RX thật (`irqmode on`)
* **Mục đích:** Chứng minh ESP32 không cần polling SPI liên tục mà vẫn nhận đủ dữ liệu 100% nhờ ngắt phần cứng từ chân `UART_IRQ`.
1. Tại **Bridge**: gõ lần lượt:
   ```text
   irqclr
   ier rx
   irqmode on
   ```
   *(Lúc này ESP32 **ngừng poll `STAT` qua SPI**, chỉ đánh thức đọc `RXDATA` khi có cạnh lên ở `GPIO 25`).*
2. Sang **Terminal 2**, gõ **`IRQ_RX_OK`** + **Enter**:
   * **Terminal 1** nhận đủ nguyên vẹn **`IRQ_RX_OK`** (11 byte gồm `\r\n`).
   * **Bridge** báo từng lần ngắt `irq_pin: 0 -> 1` rồi `1 -> 0` khi ESP32 phục vụ ISR đọc `RXDATA`.
3. Tại **Bridge**: gõ `pins` $\rightarrow$ thấy `irqmode=ON` và **`irq_cnt=11`** (đúng 1 ngắt phần cứng cho mỗi byte nhận!).
4. Gõ `irqmode off` để đưa Bridge về chế độ polling mặc định.

---

#### 5.5.3. Kịch bản 3 — `IER[0]`: Ngắt khi kênh phát rảnh / phát xong (`tx_done`)
* **Mục đích:** Chứng minh `irq` hạ xuống `0` trong lúc `uart_tx` đang bận hoặc chờ `WAIT_CTS`, và bật cạnh lên `1` ngay khi truyền xong.
1. Tại **Bridge**: gõ `ier tx` + **Enter**:
   * Vì bộ phát đang rảnh (`tx_done=1`), **`LEDG[3]` bật sáng ngay**, Bridge báo `irq_pin: 0 -> 1`.
2. Tại **Bridge**: gõ `cts 1` + **Enter** *(giữ kênh phát ở trạng thái `WAIT_CTS`)*.
3. Sang **Terminal 1**, gõ **`B`** + **Enter**:
   * **`LEDG[0]` (`tx_done`) và `LEDG[3]` (`irq`) cùng tắt**, Bridge báo `[IRQ] irq_pin thay doi: 1 -> 0`.
   * **Terminal 2** chưa thấy chữ `B`.
4. Tại **Bridge**: gõ `cts 0` + **Enter**:
   * FPGA phát xong `'B'` sang **Terminal 2** $\rightarrow$ `tx_done` quay lại `1`, **`LEDG[0]` & `LEDG[3]` cùng sáng trở lại**, Bridge báo `[IRQ] irq_pin thay doi: 0 -> 1`!

---

#### 5.5.4. Kịch bản 4 — `IER[2]`: Ngắt báo lỗi Overrun (`overrun`)
* **Mục đích:** Tạo tràn bộ đệm nhận đơn của FPGA để kích hoạt ngắt lỗi `IER[2]`, sau đó xóa lỗi bằng thao tác đọc `RXDATA`.
1. Tại **Bridge**: gõ lần lượt:
   ```text
   ier err
   rxhold 1
   flow off
   ```
   *(Lúc này `IER=0x04`, `rxhold=1` giữ byte đầu không đọc, `flow=OFF` cho phép gửi đè).*
2. Sang **Terminal 2**, gõ **`AB`** + **Enter** *(gửi liên tiếp >= 2 byte)*:
   * Byte `'A'` làm `rx_done=1`; byte `'B'` tiếp theo gây lỗi **`STAT.ovr=1`**.
   * **`LEDG[3]` (`irq`) bật sáng**, Bridge báo `[IRQ] irq_pin thay doi: 0 -> 1`.
   * Gõ `stat` ở Bridge $\rightarrow$ thấy `STAT.ovr=1`, `rx_done=1`, `IER=0x04`, `irq=1`.
3. Tại **Bridge**: gõ `rxhold 0` rồi gõ `stat`:
   * ESP32 đọc `RXDATA` $\rightarrow$ FPGA xóa cả `rx_done=0` lẫn `ovr=0`, **`LEDG[3]` tắt**, Bridge báo `irq_pin: 1 -> 0` và `STAT=0x01(ovr=0)`.

#### 5.5.5. Dọn dẹp sau khi demo xong
* Gõ **`rst`** tại **Bridge** để đưa FPGA & ESP32 về cấu hình sạch ban đầu (`115200 8N1`, `IER=0x0`, `cts_n=0`, `rxhold=0`, `flow=OFF`, `irqmode=OFF`).

### 5.6. Demo đổi tốc độ Baud cao (tối đa `921600` baud theo Spec 1.2)
Tại **Bridge**, gõ `baud <tốc_độ>` để đổi đồng bộ cả FPGA (`BAUD 0x14`) lẫn ESP32 (`Serial2`):
* Chuẩn thường: `9600`, `19200`, `38400`, `57600`, `115200` (mặc định `BAUD=0x900D`).
* Tốc độ cao (với `clk = 25 MHz`):
  * `baud 230400` (`BAUD = 0xD006`, sai số `-0.45%`)
  * `baud 460800` (`BAUD = 0x6003`, sai số `+0.47%`)
  * `baud 921600` (`BAUD = 0xB001`, sai số `+0.47%` — mức tối đa trong Spec 1.2)
* Sau khi gõ `baud 921600`, gõ `stat` để xác nhận `BAUD=0xB001` và chat 2 chiều bình thường trên Terminal 1 & 2.

---

## 6. Xử lý nhanh khi gặp lỗi

| Hiện tượng | Nguyên nhân | Cách khắc phục |
| :--- | :--- | :--- |
| Bridge không in `[FPGA STAT]` lúc mở | Dây SPI lỏng/nhầm hoặc chưa nạp `.sof` | Kiểm tra 4 dây SPI (`GPIO 5/18/23/19` $\leftrightarrow$ `GPIO[4..7]`) + `GND`, gõ `stat` ở Bridge |
| Gõ ở Terminal 1 báo `[FLOW] FPGA dang cho WAIT_CTS` | Chưa cắm `GPIO 21` vào `GPIO[2]`, hoặc bạn vừa gõ `cts 1` | Kiểm tra dây `GPIO 21 -> JP5 Pin 3 (GPIO[2])` và gõ `cts 0` trên Bridge |
| Bật `rxhold 1` nhưng `rts_n` trên `pins` vẫn bằng `0` | Nhầm dây `GPIO 22` vào chân khác trên `JP5` | Kiểm tra dây `GPIO 22 <- JP5 Pin 4 (GPIO[3])` |
| `LEDG[3]` sáng khi test `ier` nhưng `pins` báo `irq=0` | Chưa cắm hoặc cắm lỏng dây `UART_IRQ` | Kiểm tra dây `JP5 Pin 9 (GPIO[8]) -> ESP32 GPIO 25` (tránh cắm nhầm sang `Pin 11 = +5V`) |
| Terminal 1 và 2 không thấy chữ của nhau | Nhầm `GPIO 16`/`17` hoặc jumper `JP6` chưa ở `3.3V` | Kiểm tra `GPIO 16 -> Pin 1`, `GPIO 17 -> Pin 2`, `JP6 = 3.3V` |
