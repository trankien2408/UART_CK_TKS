# Physical Design (PD) — `top_spi2apb_uart` (`pnr_tt1x1_m5`: Tiny Tapeout `1×1`, Margin `5.0 µm`)

Thư mục này tổng hợp đầy đủ toàn bộ file đầu vào, script chạy, database, GDSII và báo cáo signoff của phiên bản Physical Design **`pnr_tt1x1_m5`** — triển khai theo khuôn **Tiny Tapeout `1×1` (`161.00 × 111.52 µm = 17,954.720 µm²`)** với **Core-to-Die Margin = `5.0 µm`** ở cả 4 cạnh, sử dụng thư viện chuẩn **`sky130_fd_sc_hd`** tại tần số ràng buộc **`25 MHz` (`T = 40.0 ns`)**.

---

## 1. Cấu Trúc Thư Mục Trong `UART/PD/`

| Thư mục / File | Mô tả nội dung |
| :--- | :--- |
| **`constraints/`** | Ràng buộc thời gian [top_25mhz.sdc](file:///home/kien/Documents/uart/UART/PD/constraints/top_25mhz.sdc) (`clk = 25 MHz`, setup uncertainty `0.35 ns`, hold uncertainty `0.15 ns`, I/O delay `0.25–6.0 ns`, false path `rst_n`). |
| **`synthesis/`** | Kết quả tổng hợp logic bằng **Cadence Genus 21.19** (`ss_100C_1v60`): script [run_genus_hd.tcl](file:///home/kien/Documents/uart/UART/PD/synthesis/run_genus_hd.tcl), netlist [syn.v](file:///home/kien/Documents/uart/UART/PD/synthesis/outputs/syn.v), [syn.sdc](file:///home/kien/Documents/uart/UART/PD/synthesis/outputs/syn.sdc), log chạy, dữ liệu FV và các báo cáo trong `synthesis/reports/` (`area.rpt`, `clock_gating.rpt`, `gates.rpt`, `power.rpt`, `qor.rpt`, `check_design.rpt`). |
| **`pnr_tt1x1_m5/`** | Toàn bộ dữ liệu **Place & Route (Cadence Innovus 21.19)** cho bản khuôn `1×1` margin `5.0 µm`: |
| ├── `run_pnr_tt1x1_m5.tcl`, `mmmc.tcl`, `vcd_power_and_conn.tcl`, `run_tt1x1_m5_all.sh` | Các script cấu hình MMMC (3 góc `SS/TT/FF`, 5 RC corners), chạy PnR, LP-CTS, NanoRoute, xuất GDSII và đo công suất theo VCD. |
| ├── `outputs/` | Sản phẩm layout signoff: [top_spi2apb_uart_hd_c2_tt1x1_m5.gds](file:///home/kien/Documents/uart/UART/PD/pnr_tt1x1_m5/outputs/top_spi2apb_uart_hd_c2_tt1x1_m5.gds), [top_spi2apb_uart_layout.v](file:///home/kien/Documents/uart/UART/PD/pnr_tt1x1_m5/outputs/top_spi2apb_uart_layout.v), `top_spi2apb_uart_layout.def`, `top_spi2apb_uart_layout.sdc`, `ccopt.spec`. |
| ├── `dbs/` | Database Innovus đã lưu (`top_spi2apb_uart_hd_c2_tt1x1_m5`). |
| ├── `reports/` & `timingReports/` | Toàn bộ báo cáo PPA & Signoff: `summary.rpt`, `drc.rpt`, `ant.rpt`, `conn.rpt`, `conn_signal.rpt`, `timing_setup.rpt`, `timing_hold.rpt`, `setup/*.gz`, `hold/*.gz`, `power_vcd_ss.rpt`, `power_vcd_tt.rpt`, `power_vcd_ff.rpt`, `power_tt.rpt`. |
| └── `logs/` | Log chi tiết của quá trình PnR (`pnr_tt1x1_m5.log`, `.logv`, `.cmd`) và phân tích VCD Power (`vcd_power.log`). |
| **`sim_gls_m5/`** | Dữ liệu mô phỏng Gate-Level sau Layout bằng **Cadence Xcelium 24.09**: [xrun_gls_tt1x1_m5.log](file:///home/kien/Documents/uart/UART/PD/sim_gls_m5/xrun_gls_tt1x1_m5.log), `xrun_gls_tt1x1_m5.history`, `vcd_dump_tt1x1_m5.sv` và file chuyển mạch thực tế `hd_c2_tt1x1_m5.vcd` (`~25.3 MB`). |

---

## 2. Cấu Hình Thiết Kế & Triển Khai (`pnr_tt1x1_m5`)

- **Top Module:** `top_spi2apb_uart` (`spi2apb` + `apb_uart` + `baud_rate_gen` + `uart_tx` + `uart_rx`)
- **PDK & Cell Site:** `sky130_fd_sc_hd` (`site unithd`: `0.46 µm × 2.72 µm`)
- **Floorplan:** `create_floorplan -core_margins_by die -site unithd -die_size 161.00 111.52 5.0 5.0 5.0 5.0`
- **Clock & Clock Gating:** `clk = 25 MHz` (`T = 40.0 ns`), tích hợp **`11` cell ICG (`sdlclkp`)** từ Genus Synthesis (gate **`105 / 154` Flip-Flops = `68.18%`**), tối ưu LP-CTS (`clkbuf_{1,2,4}`, `clkinv_{1,2,4}`) và post-CTS / post-route Setup + Hold optimization.
- **Phân tầng kim loại (PDN & Routing):**
  - **PDN (`VPWR`/`VGND`):** Core Ring & Vertical Stripes trên `met4`, Horizontal Stripes trên `met5` (cộng `met1` std-cell rails).
  - **Signal & CTS:** Định tuyến trong `li1`, `met1`, `met2` (giới hạn `design_top_routing_layer 3`, `met3` để trống cách ly).

---

## 3. Kết Quả Synthesis & Physical Design PPA (`pnr_tt1x1_m5`)

### 3.1. Tổng hợp Logic (Genus `21.19`, góc `SS 1.60V, 100°C`)
| Thông số Synthesis | Giá trị |
| :--- | :---: |
| **Leaf Instance Count** | `795` (`165` sequential gồm `154` FFs + `11` ICGs; `630` combinational) |
| **Total Cell Area** | `7,897.574 µm²` |
| **Gated Flip-Flops** | `105 / 154` (`68.18%`, `11` ICGs) |
| **Setup Critical Slack (`clk` / `cg_enable`)** | `+28.8704 ns` (`+28,870.4 ps`) / `+29.7809 ns` (`0` vi phạm) |
| **Genus Power (`SS 1.60V, 100°C`)** | `0.142603 mW` (`0.143 mW`: Internal `77.13%`, Switching `19.78%`, Leakage `3.09%`) |

### 3.2. Diện tích, Mật độ & Wirelength Post-Layout (`pnr_tt1x1_m5/reports/summary.rpt`)
| Thông số | Giá trị đo thực tế |
| :--- | :---: |
| **Die Area (Chip Area)** | **`17,954.720 µm²`** (`161.00 µm × 111.52 µm`) |
| **Core Area** | **`15,287.162 µm²`** (`37` cell rows `unithd`) |
| **Standard Cell Area (non-filler)** | **`8,344.253 µm²`** |
| **Total Std Cell Area (kể cả filler/tap/tie)** | `15,184.563 µm²` (`2,572` instances) |
| **Pure Gate Density (non-filler)** | **`54.583%`** *(kể cả physical cells: `99.329%`)* |
| **Chip Density (non-filler / tổng)** | `46.474%` / `84.571%` |
| **Total Signal Wirelength** | **`18,477.2250 µm`** (trung bình `19.4702 µm/net`) |
| — `li1` / `met1` / `met2` | `308.4900 µm` / `9,457.0550 µm` / `8,711.6800 µm` |
| — `met3` / `met4` / `met5` (Signal) | `0.0000 µm` / `0.0000 µm` / `0.0000 µm` |
| **Power Net Area (`met1` / `met4` / `met5`)** | `1,397.9136 µm²` (`9.14%`) / `822.2720 µm²` (`5.38%`) / `735.7440 µm²` (`4.81%`) |

### 3.3. Post-Route STA & Tần số Tối đa ($F_{\max}$) (`reports/setup/`, `reports/hold/`)
| Chế độ STA (`T = 40.000 ns`) | All WNS (ns) | `reg2reg` (ns) | `reg2cgate` (ns) | `default` I/O (ns) | TNS (ns) | Violating Paths / Total |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **Setup (`view_ss_rcworst`, `1.60V, 100°C`)** | **`+28.788`** | `+29.486` | `+28.788` | `+30.860` | **`0.000`** | **`0` / `322`** |
| **Hold (`view_ff_cbest`, `1.95V, -40°C`)** | **`+0.068`** | `+0.105` | `+0.510` | `+0.068` | **`0.000`** | **`0` / `322`** |

- **$T_{\text{crit}}$ & Max Frequency ($F_{\max}$) tại góc xấu nhất `SS (1.60V, 100°C)`:**
  $$T_{\text{crit}} = 40.000 - 28.788 = \mathbf{11.212\text{ ns}} \implies F_{\max} = \frac{1000}{11.212} \approx \mathbf{89.19\text{ MHz}}$$
- **Critical Setup Path:** `u_apb_uart_baud_div_int_reg[2]/CLK` $\rightarrow$ `u_apb_uart_u_baud_RC_CG_HIER_INST6/RC_CGIC_INST/GATE` (`reg2cgate`, Slack `+28.788 ns`).
- **Critical Hold Path:** `ui_in[4]` $\rightarrow$ `u_spi2apb_mosi_sync_reg[0]/D` (Slack `+0.068 ns`).
- **DRV Signoff:** `max_cap = 0 (0)`, `max_tran = 0 (0)`, `max_length = 0 (0)`.

### 3.4. Công suất Post-Layout @ `25 MHz` (VCD Thực tế & Vectorless)
> **VCD Annotation (`logs/vcd_power.log`):** file `sim_gls_m5/hd_c2_tt1x1_m5.vcd` — **`919 / 919 = 100%`** unique nets matched (`19/19` Primary Inputs, `199/199` Flop outputs).

| Corner / Phương pháp | Voltage / Temp | Internal (mW) | Switching (mW) | Leakage (mW) | **Total Power (mW)** |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **VCD — `SS` (`view_ss_rcworst`)** | `1.60V` / `100°C` | `0.062923` (`72.89%`) | `0.018496` (`21.43%`) | `0.004903` (`5.68%`) | **`0.0863`** (`0.086323`) |
| **VCD — `TT` (`view_tt`)** | `1.80V` / `25°C` | `0.082251` (`77.46%`) | `0.023926` (`22.53%`) | `0.000004` (`0.003%`) | **`0.1062`** (`0.106181`) |
| **VCD — `FF` (`view_ff_rcbest`)** | `1.95V` / `-40°C` | `0.097165` (`77.22%`) | `0.028654` (`22.77%`) | `0.000006` (`0.005%`) | **`0.1258`** (`0.125825`) |
| **Vectorless (`α=0.2`, `view_tt`)** | `1.80V` / `25°C` | `0.160787` (`70.90%`) | `0.065994` (`29.10%`) | `0.000003` (`0.0015%`) | `0.2268` (`0.226784`) |

### 3.5. Kiểm Chứng Vật Lý & Gate-Level Simulation
| Hạng mục kiểm chứng | Công cụ | Kết quả thực tế | Báo cáo / Log |
| :--- | :--- | :---: | :--- |
| **Geometry DRC** | Innovus `check_drc` | **`0` violations** (`No DRC violations were found`) | [drc.rpt](file:///home/kien/Documents/uart/UART/PD/pnr_tt1x1_m5/reports/drc.rpt) |
| **Process Antenna** | Innovus `check_process_antenna` | **`0` violations** (`No Violations Found`) | [ant.rpt](file:///home/kien/Documents/uart/UART/PD/pnr_tt1x1_m5/reports/ant.rpt) |
| **Signal Connectivity** | Innovus `check_connectivity` (non-PG nets) | **`0` errors** (`Found no problems or warnings`) | [conn_signal.rpt](file:///home/kien/Documents/uart/UART/PD/pnr_tt1x1_m5/reports/conn_signal.rpt) |
| **Post-Layout GLS** | Xcelium `24.09-s013` (`top_spi2apb_uart_layout.v`) | **`PASSED = 14 / 14 \| ERRORS = 0`** (`3,206,200 ns`) | [xrun_gls_tt1x1_m5.log](file:///home/kien/Documents/uart/UART/PD/sim_gls_m5/xrun_gls_tt1x1_m5.log) |
