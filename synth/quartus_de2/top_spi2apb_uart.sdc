# DE2-115 Clock Constraint (50 MHz CLOCK_50, 20.0 ns period)
create_clock -name clk -period 20.000 [get_ports {clk}]
derive_clock_uncertainty

# External async inputs and outputs (2-FF synced internally)
set_false_path -from [get_ports {rst_n ui_in[*] uio_in[*] ena}]
set_false_path -to [get_ports {uo_out[*] uio_out[*] uio_oe[*]}]
