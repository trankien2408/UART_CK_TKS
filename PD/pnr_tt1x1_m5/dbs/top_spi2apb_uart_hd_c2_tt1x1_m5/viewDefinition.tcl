if {![namespace exists ::IMEX]} { namespace eval ::IMEX {} }
set ::IMEX::dataVar [file dirname [file normalize [info script]]]
set ::IMEX::libVar ${::IMEX::dataVar}/libs

create_library_set -name lib_ss\
   -timing\
    [list ${::IMEX::libVar}/mmmc/sky130_fd_sc_hd__ss_100C_1v60.lib]
create_library_set -name lib_tt\
   -timing\
    [list ${::IMEX::libVar}/mmmc/sky130_fd_sc_hd__tt_025C_1v80.lib]
create_library_set -name lib_ff\
   -timing\
    [list ${::IMEX::libVar}/mmmc/sky130_fd_sc_hd__ff_n40C_1v95.lib]
create_timing_condition -name tc_ss\
   -library_sets [list lib_ss]
create_timing_condition -name tc_tt\
   -library_sets [list lib_tt]
create_timing_condition -name tc_ff\
   -library_sets [list lib_ff]
create_rc_corner -name rc_typ\
   -pre_route_res 1\
   -post_route_res 1\
   -pre_route_cap 1\
   -post_route_cap 1\
   -post_route_cross_cap 1\
   -pre_route_clock_res 0\
   -pre_route_clock_cap 0\
   -temperature 25\
   -qrc_tech ${::IMEX::libVar}/mmmc/rc_typ/sky130qrc.tch
create_rc_corner -name rc_rcworst\
   -pre_route_res 1.15\
   -post_route_res 1.15\
   -pre_route_cap 1.15\
   -post_route_cap 1.15\
   -post_route_cross_cap 1.15\
   -pre_route_clock_res 0\
   -pre_route_clock_cap 0\
   -temperature 100\
   -qrc_tech ${::IMEX::libVar}/mmmc/rc_typ/sky130qrc.tch
create_rc_corner -name rc_rcbest\
   -pre_route_res 0.85\
   -post_route_res 0.85\
   -pre_route_cap 0.85\
   -post_route_cap 0.85\
   -post_route_cross_cap 0.85\
   -pre_route_clock_res 0\
   -pre_route_clock_cap 0\
   -temperature -40\
   -qrc_tech ${::IMEX::libVar}/mmmc/rc_typ/sky130qrc.tch
create_rc_corner -name rc_cworst\
   -pre_route_res 0.85\
   -post_route_res 0.85\
   -pre_route_cap 1.2\
   -post_route_cap 1.2\
   -post_route_cross_cap 1.2\
   -pre_route_clock_res 0\
   -pre_route_clock_cap 0\
   -temperature 100\
   -qrc_tech ${::IMEX::libVar}/mmmc/rc_typ/sky130qrc.tch
create_rc_corner -name rc_cbest\
   -pre_route_res 1.15\
   -post_route_res 1.15\
   -pre_route_cap 0.85\
   -post_route_cap 0.85\
   -post_route_cross_cap 0.85\
   -pre_route_clock_res 0\
   -pre_route_clock_cap 0\
   -temperature -40\
   -qrc_tech ${::IMEX::libVar}/mmmc/rc_typ/sky130qrc.tch
create_delay_corner -name dc_tt_typ\
   -timing_condition {tc_tt}\
   -rc_corner rc_typ
create_delay_corner -name dc_ff_rcbest\
   -timing_condition {tc_ff}\
   -rc_corner rc_rcbest
create_delay_corner -name dc_ss_rcworst\
   -timing_condition {tc_ss}\
   -rc_corner rc_rcworst
create_delay_corner -name dc_ff_cbest\
   -timing_condition {tc_ff}\
   -rc_corner rc_cbest
create_delay_corner -name dc_ss_cworst\
   -timing_condition {tc_ss}\
   -rc_corner rc_cworst
create_constraint_mode -name cm_func\
   -sdc_files\
    [list ${::IMEX::dataVar}/mmmc/modes/cm_func/cm_func.sdc]
create_analysis_view -name view_ss_cworst -constraint_mode cm_func -delay_corner dc_ss_cworst -latency_file ${::IMEX::dataVar}/mmmc/views/view_ss_cworst/latency.sdc
create_analysis_view -name view_ss_rcworst -constraint_mode cm_func -delay_corner dc_ss_rcworst -latency_file ${::IMEX::dataVar}/mmmc/views/view_ss_rcworst/latency.sdc
create_analysis_view -name view_ff_cbest -constraint_mode cm_func -delay_corner dc_ff_cbest -latency_file ${::IMEX::dataVar}/mmmc/views/view_ff_cbest/latency.sdc
create_analysis_view -name view_tt -constraint_mode cm_func -delay_corner dc_tt_typ -latency_file ${::IMEX::dataVar}/mmmc/views/view_tt/latency.sdc
create_analysis_view -name view_ff_rcbest -constraint_mode cm_func -delay_corner dc_ff_rcbest -latency_file ${::IMEX::dataVar}/mmmc/views/view_ff_rcbest/latency.sdc
set_analysis_view -setup [list view_ss_rcworst view_tt] -hold [list view_ff_rcbest]
