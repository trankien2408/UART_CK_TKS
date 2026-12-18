set_multi_cpu_usage -local_cpu 8
set_db hdl_track_filename_row_col true
set_db lp_power_unit mW
set_db lp_insert_clock_gating true

set_db init_lib_search_path {/PDK/sky130_fd_sc_hd/lib /PDK/sky130_fd_sc_hd/lef /PDK/sky130_fd_sc_hd/techlef}
set_db init_hdl_search_path {../rtl}

read_libs /PDK/sky130_fd_sc_hd/lib/sky130_fd_sc_hd__ss_100C_1v60.lib

# Avoid scan FFs, level-shifters/iso/lpflow, delay cells, EBUF, non-ICG latches
foreach pat {*sdf* *lpflow* *dly* *ebuf* *probec* *dlxb* *dlxt* *dlrt* *dlrb* *macro*} {
    set cells [get_db lib_cells $pat]
    if {[llength $cells] > 0} {
        puts "INFO: Avoiding [llength $cells] cells matching $pat"
        set_db $cells .avoid true
    }
}

read_hdl -v2001 {baud_rate_gen.v uart_tx.v uart_rx.v apb_uart.v spi2apb.v top_spi2apb_uart.v}
elaborate top_spi2apb_uart
check_design -unresolved > reports/check_design.rpt

set_db [current_design] .lp_clock_gating_min_flops 6
set_db [current_design] .lp_clock_gating_style latch
set_db [current_design] .lp_clock_gating_max_flops 64
set_db design_power_effort high

read_sdc ../constraints/top_25mhz.sdc
set_db remove_assigns true
set_db syn_generic_effort high
set_db syn_map_effort     high
set_db syn_opt_effort     high

syn_generic
syn_map
syn_opt

report_qor          > reports/qor.rpt
report_area         > reports/area.rpt
report_gates        > reports/gates.rpt
report_power        > reports/power.rpt
report_clock_gating > reports/clock_gating.rpt

write_netlist > outputs/syn.v
write_sdc     > outputs/syn.sdc
write_do_lec -golden_design rtl -revised_design outputs/syn.v \
    -logfile ../lec/reports/lec_synth.log > ../lec/lec_synth.do

puts "=== GENUS HD C2 DONE ==="
exit
