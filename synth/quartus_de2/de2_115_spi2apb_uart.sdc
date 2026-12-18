# DE2-115 50 MHz input clock and 25 MHz generated clock for top_spi2apb_uart
create_clock -name CLOCK_50 -period 20.000 [get_ports {CLOCK_50}]
create_generated_clock -name clk_25m -source [get_ports {CLOCK_50}] -divide_by 2 [get_registers {clk_25m}]
derive_clock_uncertainty

# Async external inputs and outputs (synchronized internally via 2-FF)
set_false_path -from [get_ports {KEY0 UART_RX UART_CTS_N SPI_CS_N SPI_SCLK SPI_MOSI}]
set_false_path -to [get_ports {UART_TX UART_RTS_N SPI_MISO LEDG[*]}]
