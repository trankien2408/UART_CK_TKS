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
