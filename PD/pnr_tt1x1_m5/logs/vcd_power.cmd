#######################################################
#                                                     
#  Innovus Command Logging File                     
#  Created on Fri Dec 18 14:11:44 2026                
#                                                     
#######################################################

#@(#)CDS: Innovus v21.19-s058_1 (64bit) 04/04/2024 09:59 (Linux 3.10.0-693.el7.x86_64)
#@(#)CDS: NanoRoute 21.19-s058_1 NR231113-0413/21_19-UB (database version 18.20.605) {superthreading v2.17}
#@(#)CDS: AAE 21.19-s004 (64bit) 04/04/2024 (Linux 3.10.0-693.el7.x86_64)
#@(#)CDS: CTE 21.19-s010_1 () Mar 27 2024 01:55:37 ( )
#@(#)CDS: SYNTECH 21.19-s002_1 () Sep  6 2023 22:17:00 ( )
#@(#)CDS: CPE v21.19-s026
#@(#)CDS: IQuantus/TQuantus 21.1.1-s966 (64bit) Wed Mar 8 10:22:20 PST 2023 (Linux 3.10.0-693.el7.x86_64)

#@ source vcd_power_and_conn.tcl
#@ Begin verbose source (pre): source vcd_power_and_conn.tcl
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
