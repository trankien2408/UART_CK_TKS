set_clock_latency -source -early -max -rise  -0.467058 [get_ports {clk}] -clock clk 
set_clock_latency -source -early -max -fall  -0.389958 [get_ports {clk}] -clock clk 
set_clock_latency -source -late -max -rise  -0.467058 [get_ports {clk}] -clock clk 
set_clock_latency -source -late -max -fall  -0.389958 [get_ports {clk}] -clock clk 
