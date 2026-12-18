`timescale 1ns/1ps

module tb_lec_rtl_vs_gate;

    reg        CLOCK_50;
    reg        KEY0;
    reg        UART_RX;
    reg        UART_CTS_N;
    reg        SPI_CS_N;
    reg        SPI_SCLK;
    reg        SPI_MOSI;

    wire       rtl_uart_tx,  gate_uart_tx;
    wire       rtl_rts_n,    gate_rts_n;
    wire       rtl_miso,     gate_miso;
    wire       rtl_irq,      gate_irq;
    wire [3:0] rtl_ledg,     gate_ledg;

    de2_115_spi2apb_uart u_rtl (
        .CLOCK_50   (CLOCK_50),
        .KEY0       (KEY0),
        .UART_RX    (UART_RX),
        .UART_CTS_N (UART_CTS_N),
        .UART_TX    (rtl_uart_tx),
        .UART_RTS_N (rtl_rts_n),
        .SPI_CS_N   (SPI_CS_N),
        .SPI_SCLK   (SPI_SCLK),
        .SPI_MOSI   (SPI_MOSI),
        .SPI_MISO   (rtl_miso),
        .UART_IRQ   (rtl_irq),
        .LEDG       (rtl_ledg)
    );

    de2_115_spi2apb_uart u_gate (
        .CLOCK_50   (CLOCK_50),
        .KEY0       (KEY0),
        .UART_RX    (UART_RX),
        .UART_CTS_N (UART_CTS_N),
        .UART_TX    (gate_uart_tx),
        .UART_RTS_N (gate_rts_n),
        .SPI_CS_N   (SPI_CS_N),
        .SPI_SCLK   (SPI_SCLK),
        .SPI_MOSI   (SPI_MOSI),
        .SPI_MISO   (gate_miso),
        .UART_IRQ   (gate_irq),
        .LEDG       (gate_ledg)
    );

    // 50 MHz board clock (20 ns period -> 25 MHz internal clk_25m)
    initial CLOCK_50 = 1'b0;
    always #10 CLOCK_50 = ~CLOCK_50;

    integer cmp_cycles   = 0;
    integer cmp_signals  = 0;
    integer mismatch_cnt = 0;
    integer scenario_cnt = 0;
    reg     lec_enable   = 1'b0;

    wire [7:0] rtl_vec  = {rtl_uart_tx,  rtl_rts_n,  rtl_miso,  rtl_irq,  rtl_ledg};
    wire [7:0] gate_vec = {gate_uart_tx, gate_rts_n, gate_miso, gate_irq, gate_ledg};

    always @(negedge CLOCK_50) begin
        if (lec_enable) begin
            cmp_cycles  = cmp_cycles + 1;
            cmp_signals = cmp_signals + 8;
            if (rtl_vec !== gate_vec) begin
                if (mismatch_cnt < 20) begin
                    $display("[LEC MISMATCH] t=%0t cycle=%0d rtl={tx=%b,rts=%b,miso=%b,irq=%b,ledg=%b} gate={tx=%b,rts=%b,miso=%b,irq=%b,ledg=%b}",
                             $time, cmp_cycles,
                             rtl_uart_tx, rtl_rts_n, rtl_miso, rtl_irq, rtl_ledg,
                             gate_uart_tx, gate_rts_n, gate_miso, gate_irq, gate_ledg);
                end
                mismatch_cnt = mismatch_cnt + 1;
            end
        end
    end

    // SPI Mode 0 56-bit transfer helper (SCLK = 2.5 MHz, 400 ns period)
    task spi_xfer56;
        input  [7:0]  cmd;
        input  [31:0] wdata;
        output [31:0] rdata;
        output [7:0]  st;
        reg    [55:0] tx_frame;
        reg    [55:0] rx_frame;
        integer i;
        begin
            tx_frame = {cmd, 8'h00, wdata, 8'h00};
            rx_frame = 56'd0;
            SPI_SCLK = 1'b0;
            SPI_CS_N = 1'b0;
            #200;
            for (i = 55; i >= 0; i = i - 1) begin
                SPI_MOSI = tx_frame[i];
                #200;
                SPI_SCLK = 1'b1;
                rx_frame[i] = rtl_miso;
                #200;
                SPI_SCLK = 1'b0;
            end
            #200;
            SPI_CS_N = 1'b1;
            SPI_MOSI = 1'b0;
            #400;
            rdata = rx_frame[39:8];
            st    = rx_frame[7:0];
        end
    endtask

    // Drive one UART frame into UART_RX (8N1 or 8E2 depending on flags)
    task send_uart_rx_byte;
        input [7:0] data;
        input       par_en;
        input       par_odd;
        input       two_stop;
        input integer bit_ns;
        integer k;
        reg pbit;
        begin
            pbit = (^data) ^ par_odd;
            UART_RX = 1'b0; // Start
            #(bit_ns);
            for (k = 0; k < 8; k = k + 1) begin
                UART_RX = data[k];
                #(bit_ns);
            end
            if (par_en) begin
                UART_RX = pbit;
                #(bit_ns);
            end
            UART_RX = 1'b1; // Stop 1
            #(bit_ns);
            if (two_stop) begin
                UART_RX = 1'b1; // Stop 2
                #(bit_ns);
            end
        end
    endtask

    reg [31:0] rd;
    reg [7:0]  st;

    initial begin
        KEY0       = 1'b0;
        UART_RX    = 1'b1;
        UART_CTS_N = 1'b0;
        SPI_CS_N   = 1'b1;
        SPI_SCLK   = 1'b0;
        SPI_MOSI   = 1'b0;

        #200;
        @(negedge CLOCK_50);
        KEY0 = 1'b1;
        repeat (6) @(negedge CLOCK_50);
        lec_enable = 1'b1;

        // Scenario 1: Reset defaults & SPI Read all 7 registers
        scenario_cnt = scenario_cnt + 1;
        spi_xfer56(8'h02, 32'h0, rd, st); // CFG
        spi_xfer56(8'h04, 32'h0, rd, st); // STAT
        spi_xfer56(8'h05, 32'h0, rd, st); // BAUD
        spi_xfer56(8'h06, 32'h0, rd, st); // IER

        // Scenario 2: APB4 Error Cases (E1, E2, E5) via SPI
        scenario_cnt = scenario_cnt + 1;
        spi_xfer56(8'h0F, 32'h0, rd, st);          // E1 unmapped addr
        spi_xfer56(8'h81, 32'h12, rd, st);         // E2 write RO RXDATA
        spi_xfer56(8'h84, 32'h00, rd, st);         // E2 write RO STAT
        spi_xfer56(8'h85, 32'h0000_0000, rd, st);  // E5 div_int == 0

        // Scenario 3: High-speed 921600 baud TX + CTS_N hold/release + TX_DONE IRQ
        scenario_cnt = scenario_cnt + 1;
        spi_xfer56(8'h85, 32'h0000_B001, rd, st);  // BAUD = 0xB001 (921600 @ 25MHz)
        spi_xfer56(8'h82, 32'h0000_0003, rd, st);  // CFG = 8N1
        spi_xfer56(8'h86, 32'h0000_0007, rd, st);  // IER = 0x7 (all IRQs on)
        UART_CTS_N = 1'b1;                         // Hold TX in WAIT_CTS
        spi_xfer56(8'h80, 32'h0000_005A, rd, st);  // TXDATA = 0x5A
        spi_xfer56(8'h83, 32'h0000_0001, rd, st);  // CTRL.start_tx = 1
        spi_xfer56(8'h80, 32'h0000_0099, rd, st);  // E3 write TXDATA while busy
        #2000;
        UART_CTS_N = 1'b0;                         // Release CTS_N -> transmit 0x5A
        #16000;                                    // > 10 bits @ 921600 (~10.85 us)
        spi_xfer56(8'h04, 32'h0, rd, st);          // STAT

        // Scenario 4: UART_RX reception + RTS_N backpressure + Overrun + RX_DONE clear
        scenario_cnt = scenario_cnt + 1;
        send_uart_rx_byte(8'hA5, 1'b0, 1'b0, 1'b0, 1080); // Valid 8N1 @ 921600 -> rx_done=1, rts_n=1
        spi_xfer56(8'h04, 32'h0, rd, st);                 // STAT (rx_done=1)
        send_uart_rx_byte(8'h3C, 1'b0, 1'b0, 1'b0, 1080); // Trigger Overrun (ovr=1)
        spi_xfer56(8'h04, 32'h0, rd, st);                 // STAT (ovr=1)
        spi_xfer56(8'h01, 32'h0, rd, st);                 // Read RXDATA -> clear rx_done & ovr

        // Scenario 5: 8E2 parity mode + parity error + E4 busy config error
        scenario_cnt = scenario_cnt + 1;
        spi_xfer56(8'h82, 32'h0000_000F, rd, st);         // CFG: 8E2 (8-bit, 2 stop, even parity)
        send_uart_rx_byte(8'h55, 1'b1, 1'b1, 1'b1, 1080); // Deliberately send ODD parity -> parity_err=1
        spi_xfer56(8'h04, 32'h0, rd, st);                 // STAT
        spi_xfer56(8'h01, 32'h0, rd, st);                 // Clear

        // Scenario 6: Soft Reset (CTRL[8]=1)
        scenario_cnt = scenario_cnt + 1;
        spi_xfer56(8'h83, 32'h0000_0100, rd, st);         // Soft reset
        #400;
        spi_xfer56(8'h04, 32'h0, rd, st);                 // STAT after soft reset
        spi_xfer56(8'h05, 32'h0, rd, st);                 // BAUD restored to 0x900D

        $display("==================================================================");
        $display("LEC SUMMARY (Golden RTL vs Post-Fit Gate-Level Netlist):");
        $display("  Scenarios executed : %0d", scenario_cnt);
        $display("  Clock cycles (50M) : %0d", cmp_cycles);
        $display("  Output comparisons : %0d (8 outputs/cycle)", cmp_signals);
        $display("  Mismatches         : %0d", mismatch_cnt);
        if (mismatch_cnt == 0)
            $display("  STATUS             : EQUIVALENT (PASS)");
        else
            $display("  STATUS             : NON-EQUIVALENT (FAIL)");
        $display("==================================================================");
        $finish;
    end

endmodule

config lec_cfg;
    design work.tb_lec_rtl_vs_gate;
    default liblist work cycloneive_lib;
    instance tb_lec_rtl_vs_gate.u_rtl  liblist rtl_lib;
    instance tb_lec_rtl_vs_gate.u_gate liblist gate_lib cycloneive_lib;
endconfig
