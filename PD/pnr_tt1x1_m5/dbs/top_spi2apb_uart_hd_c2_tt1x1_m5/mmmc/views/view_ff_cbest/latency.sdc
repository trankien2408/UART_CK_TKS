set_clock_latency -source -early -min -rise  -0.17515 [get_ports {clk}] -clock clk 
set_clock_latency -source -early -min -fall  -0.1435 [get_ports {clk}] -clock clk 
set_clock_latency -source -late -min -rise  -0.17515 [get_ports {clk}] -clock clk 
set_clock_latency -source -late -min -fall  -0.1435 [get_ports {clk}] -clock clk 
