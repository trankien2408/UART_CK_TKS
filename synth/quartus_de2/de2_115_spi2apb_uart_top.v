`timescale 1ns/1ps

// =============================================================================
// Module: de2_115_spi2apb_uart
// Description:
//   Altera DE2-115 (Cyclone IV E EP4CE115F29C7) board top-level wrapper.
//   Divides 50 MHz CLOCK_50 to 25 MHz to match APB-UART Spec 1.1/1.2 timing
//   (default BAUD = 0x900D -> 115200 baud, SPI f_SCLK <= 2.5 MHz).
// =============================================================================

module de2_115_spi2apb_uart (
    input  wire       CLOCK_50,
    input  wire       KEY0,        // Active-low reset button (PIN_M23)
    input  wire       UART_RX,     // GPIO[1] (PIN_AC15)
    input  wire       UART_CTS_N,  // GPIO[2] (PIN_AB21) - tie GND if unused
    output wire       UART_TX,     // GPIO[0] (PIN_AB22)
    output wire       UART_RTS_N,  // GPIO[3] (PIN_Y17)
    input  wire       SPI_CS_N,    // GPIO[4] (PIN_AC21)
    input  wire       SPI_SCLK,    // GPIO[5] (PIN_Y16)
    input  wire       SPI_MOSI,    // GPIO[6] (PIN_AD21)
    output wire       SPI_MISO,    // GPIO[7] (PIN_AE16)
    output wire       UART_IRQ,    // GPIO[8] (PIN_AD15) - JP5 Pin 9
    output wire [3:0] LEDG         // [0]=tx_done, [1]=rx_done, [2]=parity_err, [3]=irq
);

    // Divide 50 MHz board clock by 2 -> 25 MHz system clock
    reg clk_25m;
    always @(posedge CLOCK_50 or negedge KEY0) begin
        if (!KEY0)
            clk_25m <= 1'b0;
        else
            clk_25m <= ~clk_25m;
    end

    wire [7:0] ui_in = {
        3'b000,      // ui_in[7:5]: DFT reserved
        SPI_MOSI,    // ui_in[4]
        SPI_SCLK,    // ui_in[3]
        SPI_CS_N,    // ui_in[2]
        UART_CTS_N,  // ui_in[1]
        UART_RX      // ui_in[0]
    };

    wire [7:0] uo_out;
    wire [7:0] uio_out;
    wire [7:0] uio_oe;

    top_spi2apb_uart u_top (
        .ui_in   (ui_in),
        .uo_out  (uo_out),
        .uio_in  (8'h00),
        .uio_out (uio_out),
        .uio_oe  (uio_oe),
        .ena     (1'b1),
        .clk     (clk_25m),
        .rst_n   (KEY0)
    );

    assign UART_TX    = uo_out[0];
    assign UART_RTS_N = uo_out[1];
    assign SPI_MISO   = uo_out[2];
    assign UART_IRQ   = uo_out[6];
    assign LEDG       = uo_out[6:3];

endmodule
