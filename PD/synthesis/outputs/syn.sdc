# ####################################################################

#  Created by Genus(TM) Synthesis Solution 21.19-s055_1 on Thu Dec 17 13:38:24 +07 2026

# ####################################################################

set sdc_version 2.0

set_units -capacitance 1000fF
set_units -time 1000ps

# Set the current design
current_design top_spi2apb_uart

create_clock -name "clk" -period 40.0 -waveform {0.0 20.0} [get_ports clk]
set_clock_transition 0.25 [get_clocks clk]
set_load -pin_load 0.02 [get_ports {uo_out[7]}]
set_load -pin_load 0.02 [get_ports {uo_out[6]}]
set_load -pin_load 0.02 [get_ports {uo_out[5]}]
set_load -pin_load 0.02 [get_ports {uo_out[4]}]
set_load -pin_load 0.02 [get_ports {uo_out[3]}]
set_load -pin_load 0.02 [get_ports {uo_out[2]}]
set_load -pin_load 0.02 [get_ports {uo_out[1]}]
set_load -pin_load 0.02 [get_ports {uo_out[0]}]
set_load -pin_load 0.02 [get_ports {uio_out[7]}]
set_load -pin_load 0.02 [get_ports {uio_out[6]}]
set_load -pin_load 0.02 [get_ports {uio_out[5]}]
set_load -pin_load 0.02 [get_ports {uio_out[4]}]
set_load -pin_load 0.02 [get_ports {uio_out[3]}]
set_load -pin_load 0.02 [get_ports {uio_out[2]}]
set_load -pin_load 0.02 [get_ports {uio_out[1]}]
set_load -pin_load 0.02 [get_ports {uio_out[0]}]
set_load -pin_load 0.02 [get_ports {uio_oe[7]}]
set_load -pin_load 0.02 [get_ports {uio_oe[6]}]
set_load -pin_load 0.02 [get_ports {uio_oe[5]}]
set_load -pin_load 0.02 [get_ports {uio_oe[4]}]
set_load -pin_load 0.02 [get_ports {uio_oe[3]}]
set_load -pin_load 0.02 [get_ports {uio_oe[2]}]
set_load -pin_load 0.02 [get_ports {uio_oe[1]}]
set_load -pin_load 0.02 [get_ports {uio_oe[0]}]
set_false_path -from [get_ports rst_n]
group_path -weight 1.000000 -name cg_enable_group_clk -through [list \
  [get_pins u_apb_uart_u_baud_RC_CG_HIER_INST6/enable]  \
  [get_pins u_apb_uart_u_baud_RC_CG_HIER_INST6/RC_CGIC_INST/GATE]  \
  [get_pins u_apb_uart_u_rx_RC_CG_HIER_INST7/enable]  \
  [get_pins u_apb_uart_u_rx_RC_CG_HIER_INST7/RC_CGIC_INST/GATE]  \
  [get_pins u_apb_uart_u_rx_RC_CG_HIER_INST8/enable]  \
  [get_pins u_apb_uart_u_rx_RC_CG_HIER_INST8/RC_CGIC_INST/GATE]  \
  [get_pins u_apb_uart_u_rx_RC_CG_HIER_INST9/enable]  \
  [get_pins u_apb_uart_u_rx_RC_CG_HIER_INST9/RC_CGIC_INST/GATE]  \
  [get_pins u_apb_uart_u_tx_RC_CG_HIER_INST10/enable]  \
  [get_pins u_apb_uart_u_tx_RC_CG_HIER_INST10/RC_CGIC_INST/GATE]  \
  [get_pins RC_CG_HIER_INST0/enable]  \
  [get_pins RC_CG_HIER_INST0/RC_CGIC_INST/GATE]  \
  [get_pins RC_CG_HIER_INST1/enable]  \
  [get_pins RC_CG_HIER_INST1/RC_CGIC_INST/GATE]  \
  [get_pins RC_CG_HIER_INST2/enable]  \
  [get_pins RC_CG_HIER_INST2/RC_CGIC_INST/GATE]  \
  [get_pins RC_CG_HIER_INST3/enable]  \
  [get_pins RC_CG_HIER_INST3/RC_CGIC_INST/GATE]  \
  [get_pins RC_CG_HIER_INST4/enable]  \
  [get_pins RC_CG_HIER_INST4/RC_CGIC_INST/GATE]  \
  [get_pins RC_CG_HIER_INST5/enable]  \
  [get_pins RC_CG_HIER_INST5/RC_CGIC_INST/GATE]  \
  [get_pins RC_CG_HIER_INST0/enable]  \
  [get_pins RC_CG_HIER_INST0/RC_CGIC_INST/GATE]  \
  [get_pins RC_CG_HIER_INST1/enable]  \
  [get_pins RC_CG_HIER_INST1/RC_CGIC_INST/GATE]  \
  [get_pins RC_CG_HIER_INST2/enable]  \
  [get_pins RC_CG_HIER_INST2/RC_CGIC_INST/GATE]  \
  [get_pins RC_CG_HIER_INST3/enable]  \
  [get_pins RC_CG_HIER_INST3/RC_CGIC_INST/GATE]  \
  [get_pins RC_CG_HIER_INST4/enable]  \
  [get_pins RC_CG_HIER_INST4/RC_CGIC_INST/GATE]  \
  [get_pins RC_CG_HIER_INST5/enable]  \
  [get_pins RC_CG_HIER_INST5/RC_CGIC_INST/GATE]  \
  [get_pins u_apb_uart_u_baud_RC_CG_HIER_INST6/enable]  \
  [get_pins u_apb_uart_u_baud_RC_CG_HIER_INST6/RC_CGIC_INST/GATE]  \
  [get_pins u_apb_uart_u_rx_RC_CG_HIER_INST7/enable]  \
  [get_pins u_apb_uart_u_rx_RC_CG_HIER_INST7/RC_CGIC_INST/GATE]  \
  [get_pins u_apb_uart_u_rx_RC_CG_HIER_INST8/enable]  \
  [get_pins u_apb_uart_u_rx_RC_CG_HIER_INST8/RC_CGIC_INST/GATE]  \
  [get_pins u_apb_uart_u_rx_RC_CG_HIER_INST9/enable]  \
  [get_pins u_apb_uart_u_rx_RC_CG_HIER_INST9/RC_CGIC_INST/GATE]  \
  [get_pins u_apb_uart_u_tx_RC_CG_HIER_INST10/enable]  \
  [get_pins u_apb_uart_u_tx_RC_CG_HIER_INST10/RC_CGIC_INST/GATE]  \
  [get_pins RC_CG_HIER_INST0/enable]  \
  [get_pins RC_CG_HIER_INST0/RC_CGIC_INST/GATE]  \
  [get_pins RC_CG_HIER_INST1/enable]  \
  [get_pins RC_CG_HIER_INST1/RC_CGIC_INST/GATE]  \
  [get_pins RC_CG_HIER_INST2/enable]  \
  [get_pins RC_CG_HIER_INST2/RC_CGIC_INST/GATE]  \
  [get_pins RC_CG_HIER_INST3/enable]  \
  [get_pins RC_CG_HIER_INST3/RC_CGIC_INST/GATE]  \
  [get_pins RC_CG_HIER_INST4/enable]  \
  [get_pins RC_CG_HIER_INST4/RC_CGIC_INST/GATE]  \
  [get_pins RC_CG_HIER_INST5/enable]  \
  [get_pins RC_CG_HIER_INST5/RC_CGIC_INST/GATE]  \
  [get_pins u_apb_uart_u_baud_RC_CG_HIER_INST6/enable]  \
  [get_pins u_apb_uart_u_baud_RC_CG_HIER_INST6/RC_CGIC_INST/GATE]  \
  [get_pins u_apb_uart_u_rx_RC_CG_HIER_INST7/enable]  \
  [get_pins u_apb_uart_u_rx_RC_CG_HIER_INST7/RC_CGIC_INST/GATE]  \
  [get_pins u_apb_uart_u_rx_RC_CG_HIER_INST8/enable]  \
  [get_pins u_apb_uart_u_rx_RC_CG_HIER_INST8/RC_CGIC_INST/GATE]  \
  [get_pins u_apb_uart_u_rx_RC_CG_HIER_INST9/enable]  \
  [get_pins u_apb_uart_u_rx_RC_CG_HIER_INST9/RC_CGIC_INST/GATE]  \
  [get_pins u_apb_uart_u_tx_RC_CG_HIER_INST10/enable]  \
  [get_pins u_apb_uart_u_tx_RC_CG_HIER_INST10/RC_CGIC_INST/GATE] ]
set_clock_gating_check -setup 0.0 
set_input_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {ui_in[7]}]
set_input_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {ui_in[6]}]
set_input_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {ui_in[5]}]
set_input_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {ui_in[4]}]
set_input_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {ui_in[3]}]
set_input_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {ui_in[2]}]
set_input_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {ui_in[1]}]
set_input_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {ui_in[0]}]
set_input_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uio_in[7]}]
set_input_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uio_in[6]}]
set_input_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uio_in[5]}]
set_input_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uio_in[4]}]
set_input_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uio_in[3]}]
set_input_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uio_in[2]}]
set_input_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uio_in[1]}]
set_input_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uio_in[0]}]
set_input_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports ena]
set_input_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports rst_n]
set_input_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {ui_in[7]}]
set_input_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {ui_in[6]}]
set_input_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {ui_in[5]}]
set_input_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {ui_in[4]}]
set_input_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {ui_in[3]}]
set_input_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {ui_in[2]}]
set_input_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {ui_in[1]}]
set_input_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {ui_in[0]}]
set_input_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uio_in[7]}]
set_input_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uio_in[6]}]
set_input_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uio_in[5]}]
set_input_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uio_in[4]}]
set_input_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uio_in[3]}]
set_input_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uio_in[2]}]
set_input_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uio_in[1]}]
set_input_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uio_in[0]}]
set_input_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports ena]
set_input_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports rst_n]
set_output_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uo_out[7]}]
set_output_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uo_out[6]}]
set_output_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uo_out[5]}]
set_output_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uo_out[4]}]
set_output_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uo_out[3]}]
set_output_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uo_out[2]}]
set_output_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uo_out[1]}]
set_output_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uo_out[0]}]
set_output_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uio_out[7]}]
set_output_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uio_out[6]}]
set_output_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uio_out[5]}]
set_output_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uio_out[4]}]
set_output_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uio_out[3]}]
set_output_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uio_out[2]}]
set_output_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uio_out[1]}]
set_output_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uio_out[0]}]
set_output_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uio_oe[7]}]
set_output_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uio_oe[6]}]
set_output_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uio_oe[5]}]
set_output_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uio_oe[4]}]
set_output_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uio_oe[3]}]
set_output_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uio_oe[2]}]
set_output_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uio_oe[1]}]
set_output_delay -clock [get_clocks clk] -add_delay -max 6.0 [get_ports {uio_oe[0]}]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uo_out[7]}]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uo_out[6]}]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uo_out[5]}]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uo_out[4]}]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uo_out[3]}]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uo_out[2]}]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uo_out[1]}]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uo_out[0]}]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uio_out[7]}]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uio_out[6]}]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uio_out[5]}]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uio_out[4]}]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uio_out[3]}]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uio_out[2]}]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uio_out[1]}]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uio_out[0]}]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uio_oe[7]}]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uio_oe[6]}]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uio_oe[5]}]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uio_oe[4]}]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uio_oe[3]}]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uio_oe[2]}]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uio_oe[1]}]
set_output_delay -clock [get_clocks clk] -add_delay -min 0.25 [get_ports {uio_oe[0]}]
set_max_fanout 16.000 [current_design]
set_max_transition 0.6 [current_design]
set_max_capacitance 0.2 [current_design]
set_input_transition 0.15 [get_ports {ui_in[7]}]
set_input_transition 0.15 [get_ports {ui_in[6]}]
set_input_transition 0.15 [get_ports {ui_in[5]}]
set_input_transition 0.15 [get_ports {ui_in[4]}]
set_input_transition 0.15 [get_ports {ui_in[3]}]
set_input_transition 0.15 [get_ports {ui_in[2]}]
set_input_transition 0.15 [get_ports {ui_in[1]}]
set_input_transition 0.15 [get_ports {ui_in[0]}]
set_input_transition 0.15 [get_ports {uio_in[7]}]
set_input_transition 0.15 [get_ports {uio_in[6]}]
set_input_transition 0.15 [get_ports {uio_in[5]}]
set_input_transition 0.15 [get_ports {uio_in[4]}]
set_input_transition 0.15 [get_ports {uio_in[3]}]
set_input_transition 0.15 [get_ports {uio_in[2]}]
set_input_transition 0.15 [get_ports {uio_in[1]}]
set_input_transition 0.15 [get_ports {uio_in[0]}]
set_input_transition 0.15 [get_ports ena]
set_input_transition 0.15 [get_ports rst_n]
set_wire_load_mode "top"
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__clkdlybuf4s15_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__clkdlybuf4s15_2]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__clkdlybuf4s18_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__clkdlybuf4s18_2]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__clkdlybuf4s25_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__clkdlybuf4s25_2]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__clkdlybuf4s50_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__clkdlybuf4s50_2]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__dlrbn_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__dlrbn_2]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__dlrbp_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__dlrbp_2]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__dlrtn_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__dlrtn_2]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__dlrtn_4]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__dlrtp_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__dlrtp_2]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__dlrtp_4]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__dlxbn_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__dlxbn_2]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__dlxbp_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__dlxtn_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__dlxtn_2]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__dlxtn_4]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__dlxtp_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__dlygate4sd1_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__dlygate4sd2_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__dlygate4sd3_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__dlymetal6s2s_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__dlymetal6s4s_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__dlymetal6s6s_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__ebufn_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__ebufn_2]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__ebufn_4]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__ebufn_8]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_bleeder_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_clkbufkapwr_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_clkbufkapwr_16]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_clkbufkapwr_2]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_clkbufkapwr_4]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_clkbufkapwr_8]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_clkinvkapwr_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_clkinvkapwr_16]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_clkinvkapwr_2]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_clkinvkapwr_4]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_clkinvkapwr_8]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_decapkapwr_12]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_decapkapwr_3]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_decapkapwr_4]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_decapkapwr_6]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_decapkapwr_8]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_inputiso0n_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_inputiso0p_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_inputiso1n_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_inputiso1p_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_inputisolatch_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_isobufsrc_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_isobufsrc_16]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_isobufsrc_2]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_isobufsrc_4]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_isobufsrc_8]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_isobufsrckapwr_16]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_lsbuf_lh_hl_isowell_tap_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_lsbuf_lh_hl_isowell_tap_2]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_lsbuf_lh_hl_isowell_tap_4]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_lsbuf_lh_isowell_4]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_lsbuf_lh_isowell_tap_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_lsbuf_lh_isowell_tap_2]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__lpflow_lsbuf_lh_isowell_tap_4]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__macro_sparecell]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__probec_p_8]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__sdfbbn_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__sdfbbn_2]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__sdfbbp_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__sdfrbp_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__sdfrbp_2]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__sdfrtn_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__sdfrtp_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__sdfrtp_2]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__sdfrtp_4]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__sdfsbp_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__sdfsbp_2]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__sdfstp_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__sdfstp_2]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__sdfstp_4]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__sdfxbp_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__sdfxbp_2]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__sdfxtp_1]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__sdfxtp_2]
set_dont_use true [get_lib_cells sky130_fd_sc_hd__ss_100C_1v60/sky130_fd_sc_hd__sdfxtp_4]
set_clock_uncertainty -setup 0.35 [get_clocks clk]
set_clock_uncertainty -hold 0.15 [get_clocks clk]
