read_db dbs/top_spi2apb_uart_hd_c2_tt1x1_m5
set sig_nets [get_db [get_db nets -if {! .is_power && ! .is_ground}] .name]
check_connectivity -nets $sig_nets -out_file reports/conn_signal.rpt
reset_power_activity
read_activity_file -format vcd -scope tb_spi2apb_uart/dut ../sim/hd_c2_tt1x1_m5.vcd
propagate_activity
set_analysis_view -setup {view_ss_rcworst view_tt} -hold {view_ff_rcbest}
report_power -view view_tt         -out_file reports/power_vcd_tt.rpt
report_power -view view_ss_rcworst -out_file reports/power_vcd_ss.rpt
report_power -view view_ff_rcbest  -out_file reports/power_vcd_ff.rpt
exit
