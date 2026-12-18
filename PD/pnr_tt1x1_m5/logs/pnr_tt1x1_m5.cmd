#######################################################
#                                                     
#  Innovus Command Logging File                     
#  Created on Fri Dec 18 14:05:21 2026                
#                                                     
#######################################################

#@(#)CDS: Innovus v21.19-s058_1 (64bit) 04/04/2024 09:59 (Linux 3.10.0-693.el7.x86_64)
#@(#)CDS: NanoRoute 21.19-s058_1 NR231113-0413/21_19-UB (database version 18.20.605) {superthreading v2.17}
#@(#)CDS: AAE 21.19-s004 (64bit) 04/04/2024 (Linux 3.10.0-693.el7.x86_64)
#@(#)CDS: CTE 21.19-s010_1 () Mar 27 2024 01:55:37 ( )
#@(#)CDS: SYNTECH 21.19-s002_1 () Sep  6 2023 22:17:00 ( )
#@(#)CDS: CPE v21.19-s026
#@(#)CDS: IQuantus/TQuantus 21.1.1-s966 (64bit) Wed Mar 8 10:22:20 PST 2023 (Linux 3.10.0-693.el7.x86_64)

#@ source run_pnr_tt1x1_m5.tcl
#@ Begin verbose source (pre): source run_pnr_tt1x1_m5.tcl
set DESIGN "top_spi2apb_uart"
set_multi_cpu_usage -local_cpu 8
set_db design_process_node 130
set_db init_power_nets  {VPWR}
set_db init_ground_nets {VGND}
read_mmmc mmmc.tcl
#@ Begin verbose source mmmc.tcl (pre)
create_library_set -name lib_ss -timing {/PDK/sky130_fd_sc_hd/lib/sky130_fd_sc_hd__ss_100C_1v60.lib}
create_library_set -name lib_tt -timing {/PDK/sky130_fd_sc_hd/lib/sky130_fd_sc_hd__tt_025C_1v80.lib}
create_library_set -name lib_ff -timing {/PDK/sky130_fd_sc_hd/lib/sky130_fd_sc_hd__ff_n40C_1v95.lib}
create_timing_condition -name tc_ss -library_sets {lib_ss}
create_timing_condition -name tc_tt -library_sets {lib_tt}
create_timing_condition -name tc_ff -library_sets {lib_ff}
set QRC_FILE "/PDK/sky130qrc.tch"
create_rc_corner -name rc_rcworst -T 100 -qrc_tech $QRC_FILE \
    -pre_route_res 1.15 -post_route_res 1.15 \
    -pre_route_cap 1.15 -post_route_cap 1.15 \
    -post_route_cross_cap 1.15 -pre_route_clock_res 0 -pre_route_clock_cap 0
create_rc_corner -name rc_cworst -T 100 -qrc_tech $QRC_FILE \
    -pre_route_res 0.85 -post_route_res 0.85 \
    -pre_route_cap 1.20 -post_route_cap 1.20 \
    -post_route_cross_cap 1.20 -pre_route_clock_res 0 -pre_route_clock_cap 0
create_rc_corner -name rc_typ -T 25 -qrc_tech $QRC_FILE \
    -pre_route_res 1.00 -post_route_res 1.00 \
    -pre_route_cap 1.00 -post_route_cap 1.00 \
    -post_route_cross_cap 1.00 -pre_route_clock_res 0 -pre_route_clock_cap 0
create_rc_corner -name rc_cbest -T -40 -qrc_tech $QRC_FILE \
    -pre_route_res 1.15 -post_route_res 1.15 \
    -pre_route_cap 0.85 -post_route_cap 0.85 \
    -post_route_cross_cap 0.85 -pre_route_clock_res 0 -pre_route_clock_cap 0
create_rc_corner -name rc_rcbest -T -40 -qrc_tech $QRC_FILE \
    -pre_route_res 0.85 -post_route_res 0.85 \
    -pre_route_cap 0.85 -post_route_cap 0.85 \
    -post_route_cross_cap 0.85 -pre_route_clock_res 0 -pre_route_clock_cap 0
create_delay_corner -name dc_ss_rcworst -timing_condition {tc_ss} -rc_corner rc_rcworst
create_delay_corner -name dc_ss_cworst  -timing_condition {tc_ss} -rc_corner rc_cworst
create_delay_corner -name dc_tt_typ     -timing_condition {tc_tt} -rc_corner rc_typ
create_delay_corner -name dc_ff_cbest   -timing_condition {tc_ff} -rc_corner rc_cbest
create_delay_corner -name dc_ff_rcbest  -timing_condition {tc_ff} -rc_corner rc_rcbest
create_constraint_mode -name cm_func -sdc_files {../synthesis/outputs/syn.sdc}
create_analysis_view -name view_ss_rcworst -constraint_mode cm_func -delay_corner dc_ss_rcworst
create_analysis_view -name view_ss_cworst  -constraint_mode cm_func -delay_corner dc_ss_cworst
create_analysis_view -name view_tt         -constraint_mode cm_func -delay_corner dc_tt_typ
create_analysis_view -name view_ff_cbest   -constraint_mode cm_func -delay_corner dc_ff_cbest
create_analysis_view -name view_ff_rcbest  -constraint_mode cm_func -delay_corner dc_ff_rcbest
set_analysis_view \
    -setup {view_ss_rcworst view_ss_cworst} \
    -hold  {view_ff_rcbest  view_ff_cbest}
#@ End verbose source mmmc.tcl
read_physical -lef {/PDK/sky130_fd_sc_hd/techlef/sky130_fd_sc_hd__nom.tlef /PDK/sky130_fd_sc_hd/lef/sky130_fd_sc_hd.lef}
read_netlist ../synthesis/outputs/syn.v -top ${DESIGN}
init_design
foreach pat {*sdf* *lpflow* *dly* *ebuf* *probec* *dlxb* *dlxt* *dlrt* *dlrb* *macro*} {
    set c [get_db base_cells $pat]
    if {[llength $c] > 0} { set_db $c .dont_use true }
}
set_io_flow_flag 0
create_floorplan -core_margins_by die -site unithd -die_size 161.00 111.52 5.0 5.0 5.0 5.0
set in_pins  [get_db [get_db ports -if {.direction == in}]  .name]
set out_pins [get_db [get_db ports -if {.direction == out}] .name]
set_db assign_pins_edit_in_batch true
edit_pin -fix_overlap 1 -side left  -layer met2 -spread_type side -pin $in_pins
edit_pin -fix_overlap 1 -side right -layer met2 -spread_type side -pin $out_pins
set_db assign_pins_edit_in_batch false
delete_global_net_connections
connect_global_net VPWR -type pg_pin -pin_base_name VPWR -inst_base_name *
connect_global_net VPWR -type pg_pin -pin_base_name VPB  -inst_base_name *
connect_global_net VGND -type pg_pin -pin_base_name VGND -inst_base_name *
connect_global_net VGND -type pg_pin -pin_base_name VNB  -inst_base_name *
connect_global_net VPWR -type tie_hi -inst_base_name *
connect_global_net VGND -type tie_lo -inst_base_name *
add_well_taps -cell sky130_fd_sc_hd__tapvpwrvgnd_1 -cell_interval 28 -in_row_offset 14 -checker_board -prefix WELLTAP
set_db add_rings_target default
set_db add_rings_skip_shared_inner_ring none
set_db add_rings_avoid_short 1
set_db add_rings_orthogonal_only true
set_db add_rings_stacked_via_top_layer met5
set_db add_rings_stacked_via_bottom_layer met1
add_rings -nets {VPWR VGND} -type core_rings -follow core \
    -layer {top met4 bottom met4 left met4 right met4} \
    -width 0.8 -spacing 0.4 -offset 0.4
set_db add_stripes_stacked_via_top_layer met5
set_db add_stripes_stacked_via_bottom_layer met1
set_db add_stripes_orthogonal_only true
add_stripes -nets {VPWR VGND} -layer met4 -direction vertical \
    -width 0.8 -spacing 0.4 -set_to_set_distance 30.0 \
    -start_from left -start_offset 15.0 \
    -pad_core_ring_top_layer_limit met5 -pad_core_ring_bottom_layer_limit met1 \
    -snap_wire_center_to_grid grid
add_stripes -nets {VPWR VGND} -layer met5 -direction horizontal \
    -width 1.6 -spacing 1.6 -set_to_set_distance 34.0 \
    -start_from bottom -start_offset 17.0 \
    -pad_core_ring_top_layer_limit met5 -pad_core_ring_bottom_layer_limit met1 \
    -snap_wire_center_to_grid grid
set_db route_special_via_connect_to_shape {stripe ring}
route_special -connect {core_pin floating_stripe} \
    -layer_change_range {met1 met5} \
    -core_pin_target {first_after_row_end} \
    -crossover_via_layer_range {met1 met5} \
    -target_via_layer_range {met1 met5} \
    -nets {VPWR VGND} -allow_jogging 1 -allow_layer_change 1
set_db place_global_ignore_scan true
set_db place_global_reorder_scan false
set_db place_global_cong_effort medium
set_db design_top_routing_layer 3
set_db design_bottom_routing_layer 1
set_db opt_power_effort high
set_db opt_area_recovery true
place_opt_design
set_db add_tieoffs_cells {sky130_fd_sc_hd__conb_1}
set_db add_tieoffs_max_fanout 10
set_db add_tieoffs_max_distance 50
add_tieoffs -prefix TIE
create_clock_tree_spec -out_file outputs/ccopt.spec
#@ source outputs/ccopt.spec
#@ Begin verbose source outputs/ccopt.spec (pre)
if { [get_db clock_trees] != {} } {...}
namespace eval ::ccopt {}
namespace eval ::ccopt::ilm {}
set ::ccopt::ilm::ccoptSpecRestoreData {}
if { [catch {ccopt_check_and_flatten_ilms_no_restore}] } {...}
set ::ccopt::ilm::ccoptSpecRestoreData $::ccopt::ilm::ccoptRestoreILMState
set_db port:clk .cts_is_sdc_clock_root true
create_clock_tree -name clk -source clk -no_skew_group
set_db clock_tree:clk .cts_target_max_transition_time_sdc_early -index delay_corner:dc_ss_rcworst 0.250
set_db clock_tree:clk .cts_target_max_transition_time_sdc_late -index delay_corner:dc_ss_rcworst 0.250
set_db clock_tree:clk .cts_target_max_transition_time_sdc_early -index delay_corner:dc_ss_cworst 0.250
set_db clock_tree:clk .cts_target_max_transition_time_sdc_late -index delay_corner:dc_ss_cworst 0.250
set_db port:clk .cts_clock_period 40
set_db cts_timing_connectivity_info {}
create_skew_group -name clk/cm_func -sources clk -auto_sinks
set_db skew_group:clk/cm_func .cts_skew_group_include_source_latency true
set_db skew_group:clk/cm_func .cts_skew_group_created_from_clock clk
set_db skew_group:clk/cm_func .cts_skew_group_created_from_constraint_mode cm_func
set_db skew_group:clk/cm_func .cts_skew_group_created_from_delay_corners {dc_ss_rcworst dc_ss_cworst dc_ff_rcbest dc_ff_cbest}
check_clock_tree_convergence
if { [get_db ccopt_auto_design_state_for_ilms] == 0 } {...}
#@ End verbose source outputs/ccopt.spec
set_db cts_use_inverters auto
set_db cts_target_max_transition_time 0.45
set_db cts_target_skew 0.20
set_db cts_buffer_cells       {sky130_fd_sc_hd__clkbuf_1 sky130_fd_sc_hd__clkbuf_2 sky130_fd_sc_hd__clkbuf_4}
set_db cts_inverter_cells     {sky130_fd_sc_hd__clkinv_1 sky130_fd_sc_hd__clkinv_2 sky130_fd_sc_hd__clkinv_4}
set_db cts_clock_gating_cells {sky130_fd_sc_hd__dlclkp_1 sky130_fd_sc_hd__dlclkp_2 sky130_fd_sc_hd__dlclkp_4}
ccopt_design
set_db timing_analysis_type ocv
set_db timing_analysis_cppr both
set_db timing_analysis_async_checks async
opt_design -post_cts
opt_design -post_cts -hold
set_db route_design_with_timing_driven true
set_db route_design_with_si_driven true
set_db route_design_detail_fix_antenna true
set_db route_design_detail_end_iteration 20
route_design -global_detail
set_db extract_rc_engine post_route
set_db extract_rc_effort_level medium
set_db extract_rc_coupled true
extract_rc
opt_design -post_route
set_db opt_hold_target_slack 0.050
opt_design -post_route -hold
add_fillers -base_cells {sky130_fd_sc_hd__fill_8 sky130_fd_sc_hd__fill_4 sky130_fd_sc_hd__fill_2 sky130_fd_sc_hd__fill_1} -prefix FILLER -mark_fixed
route_eco -fix_drc
reset_parasitics
extract_rc
time_design -post_route       -report_dir reports/setup
time_design -post_route -hold -report_dir reports/hold
report_timing -max_paths 10 -late  > reports/timing_setup.rpt
report_timing -max_paths 10 -early > reports/timing_hold.rpt
report_summary -no_html -out_file reports/summary.rpt
check_drc             -out_file reports/drc.rpt
check_connectivity    -out_file reports/conn.rpt
check_process_antenna -out_file reports/ant.rpt
reset_power_activity
set_default_switching_activity -input_activity 0.2 -period 40.0
propagate_activity
set_analysis_view -setup {view_ss_rcworst view_tt} -hold {view_ff_rcbest}
report_power -view view_tt -out_file reports/power_tt.rpt
write_db dbs/${DESIGN}_hd_c2_tt1x1_m5
write_netlist outputs/${DESIGN}_layout.v
write_sdc     outputs/${DESIGN}_layout.sdc
write_def -routing outputs/${DESIGN}_layout.def
write_stream outputs/${DESIGN}_hd_c2_tt1x1_m5.gds \
    -lib_name DesignLib \
    -map_file ../../pdk/map/streamOut.map \
    -merge {/PDK/sky130_fd_sc_hd/gds/sky130_fd_sc_hd.gds} \
    -unit 1000 \
    -mode all
puts "=== INNOVUS HD C2 COMPLETED ==="
exit
