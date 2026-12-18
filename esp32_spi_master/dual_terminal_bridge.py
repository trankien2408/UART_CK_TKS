#!/usr/bin/env python3
"""
Dual-Terminal PTY Bridge cho ESP32 (SPI Master + UART2 Peer + CTS/RTS) <-> DE2-115.
Ho tro bo dem theo dong (nhan Enter moi gui di) va chuan hoa xuong dong (\r\n)
de khong bi de chu khi nhan du lieu o ca 2 Terminal.
"""

import os
import pty
import select
import signal
import sys
import tty
import serial

TAG_SPI_CH  = 0x11
TAG_UART_CH = 0x12
TAG_CMD     = 0x13
TAG_MSG     = 0x14

LINK_SPI  = "/tmp/ttySPI"
LINK_UART = "/tmp/ttyUART"


def make_pty(link_path):
    master_fd, slave_fd = pty.openpty()
    tty.setraw(master_fd)
    tty.setraw(slave_fd)
    slave_name = os.ttyname(slave_fd)
    if os.path.islink(link_path) or os.path.exists(link_path):
        os.unlink(link_path)
    os.symlink(slave_name, link_path)
    return master_fd, slave_fd, slave_name


def cleanup(links, fds):
    for p in links:
        try:
            if os.path.islink(p) or os.path.exists(p):
                os.unlink(p)
        except OSError:
            pass
    for fd in fds:
        try:
            os.close(fd)
        except OSError:
            pass


def notify_terminals_baud(m_spi, m_uart, rate, hex_reg):
    notice = (
        f"\x1b]0;APB-UART Terminal | FPGA Baud: {rate} ({hex_reg})\x07"
        f"\r\n[BAUD] FPGA <-> ESP32 baudrate is : {rate} (BAUD={hex_reg})\r\n"
    ).encode("utf-8")
    for fd in (m_spi, m_uart):
        try:
            os.write(fd, notice)
        except OSError:
            pass


def print_help():
    print(
        "\nLenh dieu khien tai cua so Bridge:\n"
        "  stat              - Doc cac thanh ghi apb_uart & trang thai CTS/RTS/IRQ\n"
        "  pins              - Xem nhanh muc chan cts_n, rts_n, irq, irq_cnt, irqmode\n"
        "  cts 0 | cts 1     - Ha/keo chan UART_CTS_N (0=cho TX phat, 1=dung TX o WAIT_CTS)\n"
        "  rxhold 0 | 1      - Giu/nha bo dem RXDATA de quan sat rx_done=1 & rts_n=1\n"
        "  flow on | off     - Bat/tat che do ESP32 TX2 dung phat khi thay rts_n=1\n"
        "  rxdis 0 | 1       - Tat/bat CFG.rx_dis qua SPI (kiem chung rts_n = rx_dis|rx_done)\n"
        "  ier <0..7|alias>  - Bat/tat ngat IER[2:0] (off=0, tx=1, rx=2, err=4, all=7)\n"
        "  irqmode on | off  - Bat/tat che do ESP32 chi doc RX khi co ngat phan cung IRQ\n"
        "  irqclr            - Xoa bo dem irq_cnt ve 0\n"
        "  rst               - Soft reset FPGA & dat lai 115200 8N1\n"
        "  baud <rate>       - Doi baud dong bo (9600|19200|38400|57600|115200|230400|460800|921600|1562500)\n"
        "  help              - Hien huong dan\n"
        "  quit              - Thoat bridge (hoac nhan Ctrl+C)\n"
    )


class TerminalLineBuffer:
    """Buffers user input per terminal until Enter (\r or \n), handles local echo."""

    def __init__(self, pty_fd, tag, ser):
        self.fd = pty_fd
        self.tag = tag
        self.ser = ser
        self.buf = bytearray()
        self.last_was_cr = False

    def feed_from_pty(self, data: bytes):
        for b in data:
            if b == 0x0D:  # CR (Enter)
                self.last_was_cr = True
                self._flush_line()
            elif b == 0x0A:  # LF
                if self.last_was_cr:
                    self.last_was_cr = False
                    continue
                self._flush_line()
            elif b in (0x08, 0x7F):  # Backspace / DEL
                self.last_was_cr = False
                if self.buf:
                    self.buf.pop()
                    os.write(self.fd, b"\b \b")
            else:
                self.last_was_cr = False
                if 0x20 <= b <= 0x7E:
                    self.buf.append(b)
                    os.write(self.fd, bytes([b]))

    def _flush_line(self):
        os.write(self.fd, b"\r\n")
        payload = bytes(self.buf) + b"\r\n"
        self.buf.clear()
        pkt = bytearray()
        for ch in payload:
            pkt.append(self.tag)
            pkt.append(ch)
        self.ser.write(pkt)


class NewlineNormalizer:
    """Ensures any incoming \r, \n, or \r\n renders cleanly as \r\n without overwriting."""

    def __init__(self, pty_fd):
        self.fd = pty_fd
        self.last_was_cr = False

    def write_byte(self, b: int):
        if b == 0x0D:
            self.last_was_cr = True
            os.write(self.fd, b"\r\n")
        elif b == 0x0A:
            if self.last_was_cr:
                self.last_was_cr = False
            else:
                os.write(self.fd, b"\r\n")
        else:
            self.last_was_cr = False
            os.write(self.fd, bytes([b]))


def main():
    port = sys.argv[1] if len(sys.argv) > 1 else "/dev/ttyUSB0"
    baud = int(sys.argv[2]) if len(sys.argv) > 2 else 115200

    try:
        ser = serial.Serial(port, baud, timeout=0)
    except serial.SerialException as exc:
        print(f"[ERR] Khong mo duoc cong {port}: {exc}", file=sys.stderr)
        sys.exit(1)

    m_spi, s_spi, n_spi = make_pty(LINK_SPI)
    m_uart, s_uart, n_uart = make_pty(LINK_UART)

    tx_spi = TerminalLineBuffer(m_spi, TAG_SPI_CH, ser)
    tx_uart = TerminalLineBuffer(m_uart, TAG_UART_CH, ser)
    rx_spi = NewlineNormalizer(m_spi)
    rx_uart = NewlineNormalizer(m_uart)

    def handle_sig(signum, frame):
        raise KeyboardInterrupt

    signal.signal(signal.SIGINT, handle_sig)
    signal.signal(signal.SIGTERM, handle_sig)

    print("==========================================================================")
    print(f" Dual-Terminal + CTS/RTS Bridge dang chay tren {port} @ {baud} baud")
    print(f"   Terminal 1 (SPI Master) -> {LINK_SPI} ({n_spi})")
    print(f"   Terminal 2 (UART Peer)  -> {LINK_UART} ({n_uart})")
    print(" Che do: Go xong nhan ENTER moi truyen du lieu sang Terminal con lai.")
    print(" Hay giu cua so nay chay, mo them 2 cua so moi de chay:")
    print("   bash UART/esp32_spi_master/open_terminal_1_spi.sh")
    print("   bash UART/esp32_spi_master/open_terminal_2_uart.sh")
    print("==========================================================================")
    print_help()

    ser.write(bytes([TAG_CMD, ord("S")]))

    rx_tag = None
    msg_buf = bytearray()
    stdin_fd = sys.stdin.fileno()
    ser_fd = ser.fileno()

    simple_cmds = {
        "stat": "S",
        "pins": "P",
        "rst": "R",
        "cts 0": "c",
        "cts 1": "C",
        "rxhold 0": "h",
        "rxhold 1": "H",
        "flow off": "f",
        "flow on": "F",
        "rxdis 0": "d",
        "rxdis 1": "D",
        "irqmode off": "i",
        "irqmode on": "I",
        "irqclr": "x",
    }

    ier_aliases = {
        "off": 0,
        "tx": 1,
        "rx": 2,
        "err": 4,
        "all": 7,
    }

    rate_map = {
        "9600": "1",
        "19200": "2",
        "38400": "3",
        "57600": "4",
        "115200": "5",
        "230400": "6",
        "460800": "7",
        "921600": "8",
        "1562500": "9",
    }

    baud_hex_map = {
        "9600": "0xC0A2",
        "19200": "0x6051",
        "38400": "0xB028",
        "57600": "0x201B",
        "115200": "0x900D",
        "230400": "0xD006",
        "460800": "0x6003",
        "921600": "0xB001",
        "1562500": "0x0001",
    }

    try:
        while True:
            rlist, _, _ = select.select([ser_fd, m_spi, m_uart, stdin_fd], [], [], 0.2)

            if ser_fd in rlist:
                data = os.read(ser_fd, 1024)
                for b in data:
                    if rx_tag is None:
                        if b in (TAG_SPI_CH, TAG_UART_CH, TAG_MSG):
                            rx_tag = b
                    else:
                        tag = rx_tag
                        rx_tag = None
                        if tag == TAG_SPI_CH:
                            rx_spi.write_byte(b)
                        elif tag == TAG_UART_CH:
                            rx_uart.write_byte(b)
                        elif tag == TAG_MSG:
                            if b == ord("\n"):
                                print(msg_buf.decode("utf-8", errors="replace"), flush=True)
                                msg_buf.clear()
                            elif b != ord("\r"):
                                msg_buf.append(b)

            if m_spi in rlist:
                try:
                    data = os.read(m_spi, 512)
                    if data:
                        tx_spi.feed_from_pty(data)
                except OSError:
                    pass

            if m_uart in rlist:
                try:
                    data = os.read(m_uart, 512)
                    if data:
                        tx_uart.feed_from_pty(data)
                except OSError:
                    pass

            if stdin_fd in rlist:
                line = sys.stdin.readline()
                if not line:
                    break
                cmd = " ".join(line.strip().split())
                if cmd in simple_cmds:
                    ser.write(bytes([TAG_CMD, ord(simple_cmds[cmd])]))
                    if cmd == "rst":
                        notify_terminals_baud(m_spi, m_uart, "115200", "0x900D")
                elif cmd.startswith("ier "):
                    arg = cmd.split()[1].lower() if len(cmd.split()) > 1 else ""
                    val = None
                    if arg in ier_aliases:
                        val = ier_aliases[arg]
                    else:
                        try:
                            n = int(arg, 0)
                            if 0 <= n <= 7:
                                val = n
                        except ValueError:
                            val = None
                    if val is not None:
                        ser.write(bytes([TAG_CMD, ord("k") + val]))
                    else:
                        print("[ERR] Ho tro: ier <0..7 | off | tx | rx | err | all>")
                elif cmd.startswith("baud "):
                    r = cmd.split()[1] if len(cmd.split()) > 1 else ""
                    if r in rate_map:
                        ser.write(bytes([TAG_CMD, ord(rate_map[r])]))
                        notify_terminals_baud(m_spi, m_uart, r, baud_hex_map[r])
                    else:
                        print("[ERR] Ho tro: 9600, 19200, 38400, 57600, 115200, 230400, 460800, 921600, 1562500")
                elif cmd == "help":
                    print_help()
                elif cmd in ("quit", "exit"):
                    break
                elif cmd:
                    print(f"[ERR] Khong ro lenh: {cmd} (go 'help')")

    except KeyboardInterrupt:
        print("\nDang dung Bridge...")
    finally:
        ser.close()
        cleanup([LINK_SPI, LINK_UART], [m_spi, s_spi, m_uart, s_uart])


if __name__ == "__main__":
    main()
