#!/usr/bin/env bash
set -euo pipefail
source /home/viethung_k67/Desktop/uart/env_cadence.sh

echo "[$(date)] Step 1: Innovus PnR tt1x1_m5 (5um margin)"
cd /home/viethung_k67/Desktop/uart/hd_opt_c2/pnr_tt1x1_m5
innovus -stylus -no_gui -batch -files run_pnr_tt1x1_m5.tcl -log logs/pnr_tt1x1_m5.log
grep -q "=== INNOVUS HD C2 COMPLETED ===" logs/pnr_tt1x1_m5.log

echo "[$(date)] Step 2: Xcelium GLS + VCD"
cd /home/viethung_k67/Desktop/uart/hd_opt_c2/sim
xrun -64bit -sv -clean -timescale 1ns/1ps -access +rwc -define FUNCTIONAL -define UNIT_DELAY=#0 \
  -nospecify -notimingchecks -top tb_spi2apb_uart -top vcd_dump -l xrun_gls_tt1x1_m5.log \
  /PDK/sky130_fd_sc_hd/verilog/primitives.v /PDK/sky130_fd_sc_hd/verilog/sky130_fd_sc_hd.v \
  ../pnr_tt1x1_m5/outputs/top_spi2apb_uart_layout.v ../../tb/tb_spi2apb_uart.v vcd_dump_tt1x1_m5.sv
grep -E "PASSED|ERRORS" xrun_gls_tt1x1_m5.log

echo "[$(date)] Step 3: Innovus VCD Power & Signal Connectivity"
cd /home/viethung_k67/Desktop/uart/hd_opt_c2/pnr_tt1x1_m5
innovus -stylus -no_gui -batch -files vcd_power_and_conn.tcl -log logs/vcd_power.log
echo "=== ALL_TT1X1_M5_DONE ==="
