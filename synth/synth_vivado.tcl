# Vivado Synthesis Script for APB UART IP Core
set_param general.maxThreads 4

read_verilog /home/kien/Documents/uart/UART/rtl/baud_rate_gen.v
read_verilog /home/kien/Documents/uart/UART/rtl/uart_tx.v
read_verilog /home/kien/Documents/uart/UART/rtl/uart_rx.v
read_verilog /home/kien/Documents/uart/UART/rtl/apb_uart.v

synth_design -top apb_uart -part xczu4ev-fbvb900-2-e

report_utilization -file utilization.rpt
report_timing_summary -file timing.rpt
report_drc -file drc.rpt

puts "=== SYNTHESIS COMPLETED SUCCESSFULLY ==="
