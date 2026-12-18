# Sơ Đồ Cấu Trúc Thư Mục Dự Án `/home/kien/Documents/uart/UART`

Tài liệu này mô tả tổng quan **sơ đồ phân cấp các thư mục con**, **ý nghĩa/vai trò** của từng thư mục trong vòng đời phát triển IP **`top_spi2apb_uart` (`apb_uart` + `spi2apb`)** từ RTL → Mô phỏng → Demo FPGA → Physical Design ASIC, cùng danh sách chi tiết nội dung bên trong từng thư mục.

---

## Thông tin nhóm thực hiện

- **Nhóm:** Nhóm 7
- **Thành viên:** Trần Trung Kiên, Nguyên Nhật Minh, Cao Thanh Bình
- **Mentor:** Nguyễn Việt Hưng
- **Khóa:** EDABK Digital Design 2026

## 1. Sơ Đồ Tổng Quan Các Thư Mục

```mermaid
flowchart TB
    ROOT["/home/kien/Documents/uart/UART<br/>(Thư mục gốc dự án)"]

    ROOT --> RTL["rtl/<br/>Mã nguồn thiết kế phần cứng Verilog"]
    ROOT --> TB["tb/<br/>Testbench kiểm chứng chức năng & GLS"]
    ROOT --> SIM["sim/<br/>Môi trường biên dịch & chạy mô phỏng"]
    ROOT --> SYNTH["synth/<br/>Tổng hợp & nạp FPGA (Quartus DE2-115 / Vivado)"]
    ROOT --> ESP["esp32_spi_master/<br/>Firmware ESP32 & Dual-Terminal Bridge"]
    ROOT --> PD["PD/<br/>Physical Design ASIC (Sky130 HD, Margin 5 um)"]
    ROOT --> DOCS["Tài liệu gốc<br/>README.md · DEMO_DE2_ESP32_README.md"]

    RTL --> SIM
    TB --> SIM
    RTL --> SYNTH
    SYNTH --> ESP
    RTL --> PD
```

### Cây thư mục đầy đủ

```text
UART/
├── README.md                        # Tài liệu kỹ thuật thiết kế IP Core APB-UART (APB4 Spec 1.1)
├── DEMO_DE2_ESP32_README.md         # Hướng dẫn cắm dây & demo 2 Terminal trên DE2-115 + ESP32
├── DIRECTORY_STRUCTURE_README.md    # Tài liệu giải thích sơ đồ cấu trúc thư mục này
│
├── rtl/                             # [1] Mã nguồn RTL chính của toàn hệ thống (6 file Verilog)
│   ├── top_spi2apb_uart.v
│   ├── spi2apb.v
│   ├── apb_uart.v
│   ├── baud_rate_gen.v
│   ├── uart_tx.v
│   └── uart_rx.v
│
├── tb/                              # [2] Bộ Testbench kiểm thử RTL & Gate-Level
│   ├── tb_spi2apb_uart.v
│   ├── tb_testplan_full.v
│   └── tb_lec_rtl_vs_gate.v
│
├── sim/                             # [3] Cấu hình danh sách file & script chạy mô phỏng (Icarus)
│   ├── rtl.f
│   ├── run_testplan.sh
│   ├── sim_matrix
│   └── sim_testplan_full
│
├── synth/                           # [4] Tổng hợp & triển khai trên FPGA (DE2-115 & Vivado)
│   ├── quartus_de2/                 #     Project Quartus cho kit Altera DE2-115 (25 MHz)
│   ├── quartus/                     #     Project Quartus cũ cho lõi apb_uart
│   ├── synth_vivado.tcl             #     Script tổng hợp trên Vivado
│   └── drc.rpt / timing.rpt / utilization.rpt
│
├── esp32_spi_master/                # [5] Phần mềm giao tiếp thực tế PC ↔ ESP32 ↔ FPGA
│   ├── esp32_spi_master.ino
│   ├── dual_terminal_bridge.py
│   ├── build_and_flash_esp32.sh
│   ├── start_dual_bridge.sh
│   ├── open_terminal_1_spi.sh
│   ├── open_terminal_2_uart.sh
│   └── build/                       #     File nhị phân (.bin/.elf) đã biên dịch cho ESP32
│
└── PD/                              # [6] Physical Design ASIC (Sky130 HD, Tiny Tapeout 1x1, Margin 5 um)
    ├── README.md                    #     Báo cáo kiến trúc thư mục PD & thông số PPA (pnr_tt1x1_m5)
    ├── constraints/                 #     File SDC ràng buộc timing 25 MHz
    ├── synthesis/                   #     Kết quả tổng hợp Genus (syn.v, reports, fv)
    ├── pnr_tt1x1_m5/                #     Full PnR Innovus (outputs GDSII/DEF/V, dbs, reports, logs)
    └── sim_gls_m5/                  #     Post-Layout GLS (Xcelium) & file VCD đo Power thực tế
```

---

## 2. Giải Thích Ý Nghĩa & Nội Dung Từng Thư Mục Con

### 1. `rtl/` — Mã nguồn thiết kế phần cứng (Register-Transfer Level)
- **Ý nghĩa:** Là thư mục lõi chứa toàn bộ mã nguồn Verilog mô tả kiến trúc phần cứng của IP UART và cầu nối SPI-to-APB4 (dùng chung cho cả Simulation, FPGA Synthesis và ASIC Physical Design).
- **Nội dung bên trong:**
  - `top_spi2apb_uart.v`: Module top-level (giao diện chân chuẩn Tiny Tapeout `ui_in`, `uo_out`, `uio_*`, `clk`, `rst_n`), tích hợp bộ đồng bộ hóa reset 2-FF, khối `spi2apb` và khối `apb_uart`.
  - `spi2apb.v`: Cầu nối chuyển đổi giao thức từ **SPI Slave** (`sclk`, `cs_n`, `mosi`, `miso`) sang **AMBA APB4 Master** để đọc/ghi 7 thanh ghi của UART.
  - `apb_uart.v`: Bộ điều khiển trung tâm chuẩn **AMBA APB4 Slave**, giải mã địa chỉ, quản lý 7 thanh ghi (`TXDATA`, `RXDATA`, `CFG`, `CTRL`, `STAT`, `BAUD`, `IER`), kiểm lỗi giao thức `pslverr` (E1–E5), reset mềm và tổng hợp ngắt `irq`.
  - `baud_rate_gen.v`: Bộ sinh xung lấy mẫu `16×` baudrate dạng phân số (bộ chia nguyên 13-bit + bộ tích lũy 4-bit), hỗ trợ lên tới `921 600 baud` ở xung hệ thống `25 MHz`.
  - `uart_tx.v`: Khối phát UART tuần tự hỗ trợ 5–8 bit dữ liệu, Parity (None/Odd/Even), 1–2 Stop bit và điều khiển luồng phát `cts_n`.
  - `uart_rx.v`: Khối thu UART lấy mẫu quá mức `16×`, phát hiện Start bit, kiểm lỗi Parity/Framing/Overrun và xuất tín hiệu điều khiển luồng `rts_n`.

### 2. `tb/` — Bộ Testbench kiểm chứng chức năng
- **Ý nghĩa:** Chứa các kịch bản kiểm thử (Verilog Testbench) nhằm xác minh đúng logic của thiết kế RTL và đối chiếu sau tổng hợp trước khi đưa xuống FPGA hoặc layout ASIC.
- **Nội dung bên trong:**
  - `tb_spi2apb_uart.v`: Testbench hệ thống mức chip `top_spi2apb_uart`, chạy 14 kịch bản **`SPI-001` .. `SPI-014`** kiểm tra cầu SPI-to-APB4, cấu hình UART, truyền nhận dữ liệu, điều khiển luồng và ngắt `irq`. (File này cũng được dùng để xuất VCD cho bước đo công suất ASIC).
  - `tb_testplan_full.v`: Testbench kiểm thử toàn diện trực tiếp lõi `apb_uart` theo Testplan & Ma trận đặc tả UART (tổng hợp hàng trăm case cấu hình khung, baudrate, ngắt, reset mềm, lỗi APB4).
  - `tb_lec_rtl_vs_gate.v`: Testbench mô phỏng so sánh đối chiếu tương đương giữa RTL và Gate-Level Netlist sau tổng hợp.

### 3. `sim/` — Môi trường chạy mô phỏng RTL
- **Ý nghĩa:** Nơi tập hợp danh sách file RTL, script tự động biên dịch/chạy mô phỏng bằng Icarus Verilog (`iverilog` + `vvp`) và lưu file thực thi mô phỏng đã biên dịch.
- **Nội dung bên trong:**
  - `rtl.f`: File danh sách liệt kê đường dẫn các module RTL đầu vào khi biên dịch mô phỏng.
  - `run_testplan.sh`: Script Bash chạy lệnh `iverilog -g2012 -f rtl.f ../tb/tb_testplan_full.v -o sim_testplan_full` và thực thi `vvp sim_testplan_full` để kiểm tra toàn bộ testplan.
  - `sim_matrix`, `sim_testplan_full`: Hai file thực thi (`vvp` binary) được sinh ra sau khi biên dịch testbench.

### 4. `synth/` — Tổng hợp & Triển khai trên FPGA
- **Ý nghĩa:** Chứa toàn bộ project, cấu hình gán chân (pin assignment), ràng buộc clock và bitstream dùng để tổng hợp và nạp mạch UART thật lên kit FPGA **Altera DE2-115** (hoặc kiểm tra tổng hợp qua Vivado).
- **Nội dung bên trong:**
  - `quartus_de2/`: Project Quartus triển khai bản demo `top_spi2apb_uart` chạy ở **`25 MHz`** (chia từ `CLOCK_50`) trên kit Altera DE2-115:
    - `de2_115_spi2apb_uart_top.v`: Wrapper ánh xạ chân `GPIO`, `KEY[0]`, `LEDG[3:0]`, `CLOCK_50` của board DE2-115 vào `top_spi2apb_uart`.
    - `de2_115_spi2apb_uart.qpf` / `.qsf` / `.sdc` (cùng bộ `top_spi2apb_uart.*`): File cấu hình project, gán chân FPGA và ràng buộc timing `25 MHz`.
    - `output_files/`: Chứa bitstream `.sof` (`de2_115_spi2apb_uart.sof`) sẵn sàng nạp xuống board.
    - `program_de2.sh`: Script tự động gọi `quartus_pgm` nạp file `.sof` qua USB-Blaster JTAG xuống kit DE2-115.
    - `db/`, `incremental_db/`, `simulation/`: Thư mục dữ liệu biên dịch nội bộ của Quartus.
  - `quartus/`: Project Quartus cũ (`apb_uart.qpf`, `.qsf`, báo cáo `.rpt`) dùng khi tổng hợp riêng lõi `apb_uart`.
  - `synth_vivado.tcl`, `timing.rpt`, `utilization.rpt`, `drc.rpt`, `vivado.jou`, `vivado.log`, `.Xil/`: Script và báo cáo tổng hợp tham khảo trên công cụ Xilinx Vivado.

### 5. `esp32_spi_master/` — Firmware ESP32 & Cầu nối 2 Terminal Demo thực tế
- **Ý nghĩa:** Đóng vai trò thiết bị đối tác phần cứng thật kết nối với FPGA DE2-115 qua `10` dây trên header `JP5`, vừa đóng vai trò **SPI Master** (cấu hình & đọc/ghi thanh ghi UART qua `spi2apb`), vừa đóng vai trò **UART Peer** (`Serial2`) và giám sát **Flow Control (`CTS_N`/`RTS_N`) + Ngắt (`IRQ`)**.
- **Nội dung bên trong:**
  - `esp32_spi_master.ino`: Firmware Arduino/ESP32 ghép kênh qua 1 cổng USB duy nhất (`TAG_SPI_CH = 0x11`, `TAG_UART_CH = 0x12`, `TAG_CMD = 0x13`), hỗ trợ VSPI Master (`GPIO 5, 18, 23, 19`), UART2 (`GPIO 16, 17`), `CTS_N`/`RTS_N` (`GPIO 21, 22`) và bắt ngắt phần cứng `IRQ` (`GPIO 25`).
  - `dual_terminal_bridge.py`: Chương trình Python trên PC tách luồng giao tiếp với ESP32 thành 2 cổng ảo (`/tmp/ttySPI` và `/tmp/ttyUART`), đồng thời cung cấp giao diện dòng lệnh điều khiển trực tiếp (`stat`, `pins`, `cts 0/1`, `rxhold`, `flow`, `ier`, `irqmode`, `baud`).
  - `build_and_flash_esp32.sh`: Script biên dịch và nạp firmware `.ino` xuống ESP32.
  - `start_dual_bridge.sh`: Script khởi chạy cầu nối `dual_terminal_bridge.py`.
  - `open_terminal_1_spi.sh` & `open_terminal_2_uart.sh`: Hai script mở nhanh 2 cửa sổ `picocom` song song để chat/test truyền nhận 2 chiều qua FPGA.
  - `build/`: Thư mục chứa file nhị phân `.bin`, `.elf`, `.map` đã biên dịch của ESP32.

### 6. `PD/` — Physical Design ASIC (`SkyWater 130nm HD`, Tiny Tapeout `1×1`, Margin `5.0 µm`)
- **Ý nghĩa:** Lưu trữ toàn bộ quy trình thiết kế vật lý ASIC từ ràng buộc SDC, tổng hợp chuẩn cell `sky130_fd_sc_hd`, Place & Route tới file mặt nạ **GDSII** cuối cùng và mô phỏng Gate-Level sau Layout kèm đo công suất VCD 3 góc PVT (`SS/TT/FF`).
- **Nội dung bên trong:**
  - `README.md`: Tài liệu tổng hợp cấu trúc và toàn bộ thông số PPA chi tiết của bản **`pnr_tt1x1_m5`** (`Die Area = 17,954.720 µm²`, `Core Area = 15,287.162 µm²`, `Std Cell Area = 8,344.253 µm²`, `F_max = 89.19 MHz`, `Power VCD SS/TT/FF = 0.0863 / 0.1062 / 0.1258 mW`, `0` DRC/Ant/Conn, GLS `14/14 PASS`).
  - `constraints/`: Chứa file ràng buộc thời gian `top_25mhz.sdc`.
  - `synthesis/`: Chứa script Genus (`run_genus_hd.tcl`), netlist `outputs/syn.v`, `outputs/syn.sdc`, dữ liệu kiểm chứng hình thức (`fv/`, `*_db`) và báo cáo tổng hợp (`reports/`).
  - `pnr_tt1x1_m5/`: Toàn bộ script Innovus (`run_pnr_tt1x1_m5.tcl`, `mmmc.tcl`, `vcd_power_and_conn.tcl`, `run_tt1x1_m5_all.sh`), database (`dbs/`), layout cuối (`outputs/top_spi2apb_uart_hd_c2_tt1x1_m5.gds`, `.v`, `.def`, `.sdc`), báo cáo PPA/STA/DRC (`reports/`, `timingReports/`) và log (`logs/`).
  - `sim_gls_m5/`: Log chạy Gate-Level Simulation sau layout bằng Cadence Xcelium (`xrun_gls_tt1x1_m5.log`: `14/14 PASS | ERRORS = 0`) và file sóng chuyển mạch `hd_c2_tt1x1_m5.vcd`.

---

## 3. Tài Liệu Liên Quan Trong Dự Án

| Tài liệu | Nội dung chính |
| :--- | :--- |
| [README.md](file:///home/kien/Documents/uart/UART/README.md) | Kiến trúc phần cứng chi tiết, sơ đồ khối, thanh ghi và cơ chế hoạt động của IP `apb_uart`. |
| [DEMO_DE2_ESP32_README.md](file:///home/kien/Documents/uart/UART/DEMO_DE2_ESP32_README.md) | Sơ đồ nối 10 dây DE2-115 (`JP5`) ↔ ESP32 và kịch bản demo 2 Terminal, `CTS_N/RTS_N`, `IRQ`. |
| [PD/README.md](file:///home/kien/Documents/uart/UART/PD/README.md) | Chi tiết luồng ASIC Physical Design (`pnr_tt1x1_m5`) và bảng số liệu PPA đầy đủ. |
