set DESIGN "top_spi2apb_uart"
set_multi_cpu_usage -local_cpu 8
set_db design_process_node 130
set_db init_power_nets  {VPWR}
set_db init_ground_nets {VGND}

read_mmmc mmmc.tcl
read_physical -lef {/PDK/sky130_fd_sc_hd/techlef/sky130_fd_sc_hd__nom.tlef /PDK/sky130_fd_sc_hd/lef/sky130_fd_sc_hd.lef}
read_netlist ../synthesis/outputs/syn.v -top ${DESIGN}
init_design

foreach pat {*sdf* *lpflow* *dly* *ebuf* *probec* *dlxb* *dlxt* *dlrt* *dlrb* *macro*} {
    set c [get_db base_cells $pat]
    if {[llength $c] > 0} { set_db $c .dont_use true }
}

# Compact HD Floorplan: 80% init density + 3.0 um ring margin -> target ~10-12k um^2
set_io_flow_flag 0
create_floorplan -core_margins_by die -site unithd -die_size 161.00 111.52 5.0 5.0 5.0 5.0

set in_pins  [get_db [get_db ports -if {.direction == in}]  .name]
set out_pins [get_db [get_db ports -if {.direction == out}] .name]
set_db assign_pins_edit_in_batch true
edit_pin -fix_overlap 1 -side left  -layer met2 -spread_type side -pin $in_pins
edit_pin -fix_overlap 1 -side right -layer met2 -spread_type side -pin $out_pins
set_db assign_pins_edit_in_batch false

# Global PG Connections (VPWR/VPB, VGND/VNB)
delete_global_net_connections
connect_global_net VPWR -type pg_pin -pin_base_name VPWR -inst_base_name *
connect_global_net VPWR -type pg_pin -pin_base_name VPB  -inst_base_name *
connect_global_net VGND -type pg_pin -pin_base_name VGND -inst_base_name *
connect_global_net VGND -type pg_pin -pin_base_name VNB  -inst_base_name *
connect_global_net VPWR -type tie_hi -inst_base_name *
connect_global_net VGND -type tie_lo -inst_base_name *

# Well-tap cells for Sky130 HD (14 um rule)
add_well_taps -cell sky130_fd_sc_hd__tapvpwrvgnd_1 -cell_interval 28 -in_row_offset 14 -checker_board -prefix WELLTAP

# Compact Power Rings & Stripes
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

# Placement & Pre-CTS Opt (Low-power / Area-conscious)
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

# LP-CTS using native HD clkbuf / clkinv / dlclkp
create_clock_tree_spec -out_file outputs/ccopt.spec
source outputs/ccopt.spec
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

# NanoRoute Detailed Routing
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

# Fillers & Final DRC-clean ECO
add_fillers -base_cells {sky130_fd_sc_hd__fill_8 sky130_fd_sc_hd__fill_4 sky130_fd_sc_hd__fill_2 sky130_fd_sc_hd__fill_1} -prefix FILLER -mark_fixed
route_eco -fix_drc

reset_parasitics
extract_rc

# Signoff Reports
time_design -post_route       -report_dir reports/setup
time_design -post_route -hold -report_dir reports/hold
report_timing -max_paths 10 -late  > reports/timing_setup.rpt
report_timing -max_paths 10 -early > reports/timing_hold.rpt
report_summary -no_html -out_file reports/summary.rpt
check_drc             -out_file reports/drc.rpt
check_connectivity    -out_file reports/conn.rpt
check_process_antenna -out_file reports/ant.rpt

# Power Report at TT 1.80V 25C (25 MHz -> T=40.0 ns)
reset_power_activity
set_default_switching_activity -input_activity 0.2 -period 40.0
propagate_activity
set_analysis_view -setup {view_ss_rcworst view_tt} -hold {view_ff_rcbest}
report_power -view view_tt -out_file reports/power_tt.rpt

# Save DB, Netlist, SDC, DEF & GDSII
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
