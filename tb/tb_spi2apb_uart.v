`timescale 1ns/1ps

module tb_spi2apb_uart;

    // -------------------------------------------------------------------------
    // Clock & DUT Signals (pclk = 25 MHz -> 40 ns)
    // -------------------------------------------------------------------------
    reg        clk;
    reg        rst_n;
    reg        ena;
    reg  [7:0] uio_in;
    wire [7:0] uio_out;
    wire [7:0] uio_oe;

    reg        rx;
    reg        cts_n;
    reg        spi_cs_n;
    reg        spi_sclk;
    reg        spi_mosi;

    wire [7:0] ui_in = {3'b000, spi_mosi, spi_sclk, spi_cs_n, cts_n, rx};
    wire [7:0] uo_out;

    wire tx         = uo_out[0];
    wire rts_n      = uo_out[1];
    wire spi_miso   = uo_out[2];
    wire tx_done    = uo_out[3];
    wire rx_done    = uo_out[4];
    wire parity_err = uo_out[5];
    wire irq        = uo_out[6];

    top_spi2apb_uart dut (
        .ui_in   (ui_in),
        .uo_out  (uo_out),
        .uio_in  (uio_in),
        .uio_out (uio_out),
        .uio_oe  (uio_oe),
        .ena     (ena),
        .clk     (clk),
        .rst_n   (rst_n)
    );

    initial clk = 1'b0;
    always #20 clk = ~clk;

    // -------------------------------------------------------------------------
    // Counters & Helper State
    // -------------------------------------------------------------------------
    integer pass_cnt = 0;
    integer fail_cnt = 0;
    integer half_sclk_ns = 200; // 2.5 MHz default (pclk/10)

    task check_cond;
        input        cond;
        input [8*80-1:0] msg;
        begin
            if (!cond) begin
                $display("  [FAIL] %0s (t=%0t)", msg, $time);
                fail_cnt = fail_cnt + 1;
            end
        end
    endtask

    task finish_tc;
        input [8*16-1:0] tc_id;
        input integer    err_before;
        begin
            if (fail_cnt == err_before) begin
                $display("=== [PASS] %0s ===", tc_id);
                pass_cnt = pass_cnt + 1;
            end else begin
                $display("=== [FAIL] %0s ===", tc_id);
            end
        end
    endtask

    task apply_reset;
        begin
            rst_n    = 1'b0;
            ena      = 1'b1;
            uio_in   = 8'h00;
            rx       = 1'b1;
            cts_n    = 1'b0;
            spi_cs_n = 1'b1;
            spi_sclk = 1'b0;
            spi_mosi = 1'b0;
            repeat (5) @(posedge clk);
            rst_n = 1'b1;
            repeat (4) @(posedge clk);
        end
    endtask

    // Full 56-bit SPI Mode 0 transfer (returns B0, B1, rdata[31:0], status=B6)
    task spi_xfer;
        input  [7:0]  cmd;
        input  [31:0] wdata;
        output [31:0] rdata;
        output [7:0]  status;
        output [7:0]  b0_miso;
        output [7:0]  b1_miso;
        reg    [55:0] mosi_frame;
        reg    [55:0] miso_frame;
        integer i;
        begin
            mosi_frame = {cmd, 8'h00, wdata, 8'h00};
            miso_frame = 56'd0;
            spi_sclk   = 1'b0;
            spi_mosi   = mosi_frame[55];
            spi_cs_n   = 1'b0;
            #120; // Allow 2-FF CS sync + setup (>2 pclk cycles)

            for (i = 55; i >= 0; i = i - 1) begin
                spi_mosi = mosi_frame[i];
                #(half_sclk_ns);
                spi_sclk = 1'b1;
                miso_frame[i] = spi_miso;
                #(half_sclk_ns);
                spi_sclk = 1'b0;
            end

            #120;
            spi_cs_n = 1'b1;
            spi_mosi = 1'b0;
            #160; // Allow CS deassert to propagate through 2-FF sync

            b0_miso = miso_frame[55:48];
            b1_miso = miso_frame[47:40];
            rdata   = miso_frame[39:8];
            status  = miso_frame[7:0];
        end
    endtask

    // Partial SPI Mode 0 transfer (for abort tests; keeps CS high at end)
    task spi_xfer_nbits;
        input  integer nbits;
        input  [55:0]  mosi_frame;
        input  integer extra_pclk_before_cs_high;
        output [55:0]  miso_frame;
        integer i;
        begin
            miso_frame = 56'd0;
            spi_sclk   = 1'b0;
            spi_mosi   = mosi_frame[55];
            spi_cs_n   = 1'b0;
            #120;

            for (i = 0; i < nbits; i = i + 1) begin
                spi_mosi = mosi_frame[55 - i];
                #(half_sclk_ns);
                spi_sclk = 1'b1;
                miso_frame[55 - i] = spi_miso;
                #(half_sclk_ns);
                spi_sclk = 1'b0;
            end

            repeat (extra_pclk_before_cs_high) @(posedge clk);
            #10;
            spi_cs_n = 1'b1;
            spi_mosi = 1'b0;
            #160;
        end
    endtask

    // Drive an 8N1 byte onto UART rx at 115200 baud (bit time = 8680 ns)
    task uart_send_8n1_115200;
        input [7:0] data_byte;
        integer b;
        begin
            rx = 1'b0; // start
            #8680;
            for (b = 0; b < 8; b = b + 1) begin
                rx = data_byte[b];
                #8680;
            end
            rx = 1'b1; // stop
            #8680;
        end
    endtask

    // -------------------------------------------------------------------------
    // Local Variables for Tests
    // -------------------------------------------------------------------------
    integer eb, k, p;
    reg [31:0] rd, tmp;
    reg [7:0]  st, b0, b1;
    reg [55:0] miso_part;
    reg        seen_rx_clr;

    // -------------------------------------------------------------------------
    // Run All 14 SPI Wrapper Testcases (SPI-001 .. SPI-014)
    // -------------------------------------------------------------------------
    initial begin
        // Watchdog
        fork
            begin
                #20_000_000;
                $display("FATAL: Watchdog timeout!");
                $finish;
            end
        join_none

        // Check uio_out and uio_oe tied 0
        apply_reset();
        check_cond(uio_out === 8'h00 && uio_oe === 8'h00 && uo_out[7] === 1'b0,
                   "Wrapper unused outputs/oe should be 0");

        // ---------------------------------------------------------------------
        // SPI-001: SPI ghi BAUD co ban (85 00 00 00 90 0D 00) & readback
        // ---------------------------------------------------------------------
        eb = fail_cnt;
        apply_reset();
        spi_xfer(8'h85, 32'h0000_900D, rd, st, b0, b1);
        check_cond(st == 8'h00, "SPI-001 write BAUD status == 0");
        spi_xfer(8'h05, 32'h0000_0000, rd, st, b0, b1);
        check_cond(st == 8'h00 && rd == 32'h0000_900D, "SPI-001 readback BAUD == 0x900D");
        finish_tc("SPI-001", eb);

        // ---------------------------------------------------------------------
        // SPI-002: SPI doc STAT sau reset (04 00 00 00 00 00 00)
        // ---------------------------------------------------------------------
        eb = fail_cnt;
        apply_reset();
        spi_xfer(8'h04, 32'h0000_0000, rd, st, b0, b1);
        check_cond(b0 == 8'h00 && b1 == 8'h00 && rd == 32'h0000_0001 && st == 8'h00,
                   "SPI-002 STAT after reset == 00 00 00 00 00 01 00");
        finish_tc("SPI-002", eb);

        // ---------------------------------------------------------------------
        // SPI-003: MSB truoc va byte cao truoc (BAUD = 0x201B)
        // ---------------------------------------------------------------------
        eb = fail_cnt;
        apply_reset();
        spi_xfer(8'h85, 32'h0000_201B, rd, st, b0, b1);
        check_cond(st == 8'h00, "SPI-003 write BAUD=0x201B status == 0");
        spi_xfer(8'h05, 32'h0000_0000, rd, st, b0, b1);
        check_cond(st == 8'h00 && rd == 32'h0000_201B, "SPI-003 readback == 0x0000201B");
        finish_tc("SPI-003", eb);

        // ---------------------------------------------------------------------
        // SPI-004: Truy cap 7 thanh ghi (RW va RO -> pslverr)
        // ---------------------------------------------------------------------
        eb = fail_cnt;
        apply_reset();
        // Write TXDATA(0), CFG(2), BAUD(5), IER(6)
        spi_xfer(8'h80, 32'h0000_00A5, rd, st, b0, b1); check_cond(st == 8'h00, "SPI-004 wr TXDATA");
        spi_xfer(8'h82, 32'h0000_001B, rd, st, b0, b1); check_cond(st == 8'h00, "SPI-004 wr CFG");
        spi_xfer(8'h85, 32'h0000_1234, rd, st, b0, b1); check_cond(st == 8'h00, "SPI-004 wr BAUD");
        spi_xfer(8'h86, 32'h0000_0007, rd, st, b0, b1); check_cond(st == 8'h00, "SPI-004 wr IER");
        // Read all 7 registers
        spi_xfer(8'h00, 32'd0, rd, st, b0, b1); check_cond(st == 0 && rd == 32'h00A5, "SPI-004 rd TXDATA");
        spi_xfer(8'h01, 32'd0, rd, st, b0, b1); check_cond(st == 0 && rd == 32'h0000, "SPI-004 rd RXDATA");
        spi_xfer(8'h02, 32'd0, rd, st, b0, b1); check_cond(st == 0 && rd == 32'h001B, "SPI-004 rd CFG");
        spi_xfer(8'h03, 32'd0, rd, st, b0, b1); check_cond(st == 0 && rd == 32'h0000, "SPI-004 rd CTRL");
        spi_xfer(8'h04, 32'd0, rd, st, b0, b1); check_cond(st == 0 && rd == 32'h0001, "SPI-004 rd STAT");
        spi_xfer(8'h05, 32'd0, rd, st, b0, b1); check_cond(st == 0 && rd == 32'h1234, "SPI-004 rd BAUD");
        spi_xfer(8'h06, 32'd0, rd, st, b0, b1); check_cond(st == 0 && rd == 32'h0007, "SPI-004 rd IER");
        // Write RO RXDATA(1) and STAT(4) -> pslverr=1 in B6[0]
        spi_xfer(8'h81, 32'hFFFF_FFFF, rd, st, b0, b1); check_cond(st == 8'h01, "SPI-004 wr RO RXDATA pslverr");
        spi_xfer(8'h84, 32'hFFFF_FFFF, rd, st, b0, b1); check_cond(st == 8'h01, "SPI-004 wr RO STAT pslverr");
        finish_tc("SPI-004", eb);

        // ---------------------------------------------------------------------
        // SPI-005: Command reserved cmd[6:4] != 000 -> B6.cmd_err=1, no APB
        // ---------------------------------------------------------------------
        eb = fail_cnt;
        apply_reset();
        spi_xfer(8'h82, 32'h0000_0003, rd, st, b0, b1); // CFG = 8N1
        spi_xfer(8'h80, 32'h0000_0055, rd, st, b0, b1); // TXDATA = 0x55
        // Attempt write to CTRL with start_tx & soft_rst payload, but cmd[6:4]=001 (0x93)
        spi_xfer(8'h93, 32'h0000_0101, rd, st, b0, b1);
        check_cond(st == 8'h02, "SPI-005 wr reserved !=0 -> cmd_err=1, pslverr=0");
        check_cond(tx_done == 1'b1, "SPI-005 TX must remain idle (no start_tx)");
        // Attempt read with cmd[6:4]=101 (0x52 -> CFG), also read RXDATA reserved (0x51)
        spi_xfer(8'h52, 32'h0000_0000, rd, st, b0, b1);
        check_cond(st == 8'h02 && rd == 32'd0, "SPI-005 rd reserved !=0 -> cmd_err=1, rdata=0");
        // Verify CFG was NOT reset by soft_rst payload
        spi_xfer(8'h02, 32'h0000_0000, rd, st, b0, b1);
        check_cond(st == 8'h00 && rd == 32'h0000_0003, "SPI-005 CFG untouched");
        finish_tc("SPI-005", eb);

        // ---------------------------------------------------------------------
        // SPI-006: Index ngoai bang 7..15 (cmd[6:4]==000) -> E1 pslverr=1, cmd_err=0
        // ---------------------------------------------------------------------
        eb = fail_cnt;
        apply_reset();
        for (k = 7; k <= 15; k = k + 1) begin
            spi_xfer(8'h00 + k[7:0], 32'h0, rd, st, b0, b1);
            check_cond(st == 8'h01 && rd == 32'd0, "SPI-006 rd out-of-range pslverr=1");
            spi_xfer(8'h80 + k[7:0], 32'hDEAD_BEEF, rd, st, b0, b1);
            check_cond(st == 8'h01, "SPI-006 wr out-of-range pslverr=1");
        end
        finish_tc("SPI-006", eb);

        // ---------------------------------------------------------------------
        // SPI-007: Read snapshot sau byte command (RXDATA=0xA5)
        // ---------------------------------------------------------------------
        eb = fail_cnt;
        apply_reset();
        spi_xfer(8'h82, 32'h0000_0003, rd, st, b0, b1); // 8N1
        uart_send_8n1_115200(8'hA5);
        #2000;
        check_cond(rx_done == 1'b1, "SPI-007 rx_done==1 before SPI read");

        // Manually perform 56-bit read of RXDATA (0x01), checking rts_n/rx_done in B1
        seen_rx_clr = 1'b0;
        spi_sclk = 1'b0; spi_mosi = 1'b0; spi_cs_n = 1'b0; #120;
        miso_part = 56'd0;
        for (k = 0; k < 56; k = k + 1) begin
            spi_mosi = (k < 8) ? (8'h01 >> (7 - k)) : 1'b0;
            #(half_sclk_ns);
            spi_sclk = 1'b1;
            miso_part[55 - k] = spi_miso;
            if (k == 15 && rx_done == 1'b0 && rts_n == 1'b0) seen_rx_clr = 1'b1;
            #(half_sclk_ns);
            spi_sclk = 1'b0;
        end
        #120; spi_cs_n = 1'b1; #160;
        check_cond(seen_rx_clr == 1'b1, "SPI-007 rx_done & rts_n cleared during B1");
        check_cond(miso_part[39:8] == 32'h0000_00A5 && miso_part[7:0] == 8'h00,
                   "SPI-007 RXDATA snapshot == 0xA5 despite live clear");
        finish_tc("SPI-007", eb);

        // ---------------------------------------------------------------------
        // SPI-008: Write chi co tac dung sau du 48 bit
        // ---------------------------------------------------------------------
        eb = fail_cnt;
        apply_reset();
        spi_xfer(8'h82, 32'h0000_0003, rd, st, b0, b1); // CFG = 8N1
        spi_xfer(8'h80, 32'h0000_005A, rd, st, b0, b1); // TXDATA = 0x5A
        // Start write to CTRL.start_tx (0x83, data=1) bit by bit
        spi_sclk = 1'b0; spi_cs_n = 1'b0; #120;
        for (k = 0; k < 56; k = k + 1) begin
            if (k < 8)       spi_mosi = (8'h83 >> (7 - k)) & 1'b1;
            else if (k == 47) spi_mosi = 1'b1;
            else              spi_mosi = 1'b0;
            #(half_sclk_ns);
            spi_sclk = 1'b1;
            if (k == 46) begin
                #280; // wait 7 pclk cycles after 47th bit -> still before 48th bit
                check_cond(tx_done == 1'b1, "SPI-008 tx_done must still be 1 before 48 bits");
            end
            if (k == 47) begin
                #280; // wait 7 pclk cycles for 2-FF sync + edge + 2-cycle APB + tx_done reg
                check_cond(tx_done == 1'b0, "SPI-008 tx_done must go 0 right after 48 bits");
            end
            #(half_sclk_ns);
            spi_sclk = 1'b0;
        end
        #120; spi_cs_n = 1'b1;
        #120_000; // let TX finish
        check_cond(tx_done == 1'b1, "SPI-008 TX finished cleanly");
        finish_tc("SPI-008", eb);

        // ---------------------------------------------------------------------
        // SPI-009: Abort write truoc 48 bit (8, 16, 32, 47 bits)
        // ---------------------------------------------------------------------
        eb = fail_cnt;
        apply_reset();
        spi_xfer(8'h80, 32'h0000_0011, rd, st, b0, b1); // TXDATA = 0x11
        spi_xfer_nbits(8,  {8'h80, 8'h00, 32'h0000_00AA, 8'h00}, 2, miso_part);
        spi_xfer_nbits(16, {8'h80, 8'h00, 32'h0000_00BB, 8'h00}, 2, miso_part);
        spi_xfer_nbits(32, {8'h80, 8'h00, 32'h0000_00CC, 8'h00}, 2, miso_part);
        spi_xfer_nbits(47, {8'h80, 8'h00, 32'h0000_00DD, 8'h00}, 2, miso_part);
        // Read TXDATA -> must still be 0x11, and frame must be clean
        spi_xfer(8'h00, 32'd0, rd, st, b0, b1);
        check_cond(st == 8'h00 && rd == 32'h0000_0011, "SPI-009 TXDATA unchanged after <48b aborts");
        finish_tc("SPI-009", eb);

        // ---------------------------------------------------------------------
        // SPI-010: Abort sau khi write da commit (du 48 bit, CS=1 truoc 56 bit)
        // ---------------------------------------------------------------------
        eb = fail_cnt;
        apply_reset();
        // 48 bits write TXDATA=0x77, wait 6 pclk cycles for APB commit, raise CS before B6
        spi_xfer_nbits(48, {8'h80, 8'h00, 32'h0000_0077, 8'h00}, 6, miso_part);
        spi_xfer(8'h00, 32'd0, rd, st, b0, b1);
        check_cond(st == 8'h00 && rd == 32'h0000_0077, "SPI-010 committed write preserved after B6 abort");
        finish_tc("SPI-010", eb);

        // ---------------------------------------------------------------------
        // SPI-011: Abort read khong hoan tac read-clear RXDATA
        // ---------------------------------------------------------------------
        eb = fail_cnt;
        apply_reset();
        spi_xfer(8'h82, 32'h0000_0003, rd, st, b0, b1); // 8N1
        spi_xfer(8'h86, 32'h0000_0002, rd, st, b0, b1); // IER.rx_done_ie = 1
        uart_send_8n1_115200(8'hC3);
        #2000;
        check_cond(rx_done == 1'b1 && irq == 1'b1, "SPI-011 rx_done & irq high before read");
        // Send read RXDATA (B0+B1 = 16 bits) then raise CS before B2
        spi_xfer_nbits(16, {8'h01, 8'h00, 32'h0, 8'h00}, 6, miso_part);
        spi_xfer(8'h04, 32'd0, rd, st, b0, b1); // read STAT
        check_cond(st == 8'h00 && rd == 32'h0000_0001 && rx_done == 1'b0 && irq == 1'b0,
                   "SPI-011 read-clear persisted despite abort before B2");
        finish_tc("SPI-011", eb);

        // ---------------------------------------------------------------------
        // SPI-012: MISO = 0 khi CS = 1 (ke ca sau khi bit cuoi doc la 1)
        // ---------------------------------------------------------------------
        eb = fail_cnt;
        apply_reset();
        check_cond(spi_miso === 1'b0, "SPI-012 MISO=0 when idle CS=1");
        // Write RXDATA (RO) -> B6 bit 55 (pslverr) = 1
        spi_xfer(8'h81, 32'h0000_0001, rd, st, b0, b1);
        check_cond(st == 8'h01, "SPI-012 status B6=0x01");
        check_cond(spi_miso === 1'b0, "SPI-012 MISO returns 0 when CS=1 after trailing 1");
        finish_tc("SPI-012", eb);

        // ---------------------------------------------------------------------
        // SPI-013: Nhieu khung lien tiep co CS phan cach
        // ---------------------------------------------------------------------
        eb = fail_cnt;
        apply_reset();
        spi_xfer(8'h80, 32'h0000_0012, rd, st, b0, b1); check_cond(st == 0, "SPI-013 f1");
        spi_xfer(8'h82, 32'h0000_0003, rd, st, b0, b1); check_cond(st == 0, "SPI-013 f2");
        spi_xfer(8'h85, 32'h0000_900D, rd, st, b0, b1); check_cond(st == 0, "SPI-013 f3");
        spi_xfer(8'h86, 32'h0000_0005, rd, st, b0, b1); check_cond(st == 0, "SPI-013 f4");
        spi_xfer(8'h00, 32'd0, rd, st, b0, b1); check_cond(st == 0 && rd == 32'h0012, "SPI-013 r1");
        spi_xfer(8'h02, 32'd0, rd, st, b0, b1); check_cond(st == 0 && rd == 32'h0003, "SPI-013 r2");
        spi_xfer(8'h05, 32'd0, rd, st, b0, b1); check_cond(st == 0 && rd == 32'h900D, "SPI-013 r3");
        spi_xfer(8'h06, 32'd0, rd, st, b0, b1); check_cond(st == 0 && rd == 32'h0005, "SPI-013 r4");
        finish_tc("SPI-013", eb);

        // ---------------------------------------------------------------------
        // SPI-014: Tan so SPI (2.5 MHz, 1.25 MHz, 500 kHz) & pha bat dong bo
        // ---------------------------------------------------------------------
        eb = fail_cnt;
        apply_reset();
        for (p = 0; p < 4; p = p + 1) begin
            // Shift phase relative to pclk by p*10ns
            #(p * 10);
            half_sclk_ns = 200; // 2.5 MHz (pclk/10)
            spi_xfer(8'h80, 32'h0000_0033 + p, rd, st, b0, b1);
            spi_xfer(8'h00, 32'd0, rd, st, b0, b1);
            check_cond(st == 0 && rd == (32'h0033 + p), "SPI-014 2.5MHz phase sweep");

            half_sclk_ns = 400; // 1.25 MHz
            spi_xfer(8'h85, 32'h0000_8010 + p, rd, st, b0, b1);
            spi_xfer(8'h05, 32'd0, rd, st, b0, b1);
            check_cond(st == 0 && rd == (32'h8010 + p), "SPI-014 1.25MHz phase sweep");

            half_sclk_ns = 1000; // 500 kHz
            spi_xfer(8'h86, 32'h0000_0003, rd, st, b0, b1);
            spi_xfer(8'h06, 32'd0, rd, st, b0, b1);
            check_cond(st == 0 && rd == 32'h0003, "SPI-014 500kHz phase sweep");
        end
        half_sclk_ns = 200;
        finish_tc("SPI-014", eb);

        // Summary
        $display("============================================================");
        $display("SPI2APB WRAPPER SUMMARY: PASSED=%0d / 14 | ERRORS=%0d", pass_cnt, fail_cnt);
        $display("============================================================");
        if (fail_cnt != 0) $fatal(1, "SPI2APB wrapper verification failed!");
        $finish;
    end

endmodule
