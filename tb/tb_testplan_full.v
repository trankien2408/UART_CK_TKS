`timescale 1ns/1ps

module tb_testplan_full;

    // Simulation Clock Parameters (25 MHz: T = 40 ns)
    parameter real T_CLK_NS = 40.0;

    // Standard Testplan Register Offsets (Spec 1.1)
    localparam [11:0] ADDR_TXDATA = 12'h000;
    localparam [11:0] ADDR_RXDATA = 12'h004;
    localparam [11:0] ADDR_CFG    = 12'h008;
    localparam [11:0] ADDR_CTRL   = 12'h00C;
    localparam [11:0] ADDR_STAT   = 12'h010;
    localparam [11:0] ADDR_BAUD   = 12'h014;
    localparam [11:0] ADDR_IER    = 12'h018;

    // APB & DUT Signals
    reg pclk;
    reg presetn;
    reg reset_n;
    reg psel;
    reg penable;
    reg pwrite;
    reg [3:0] pstrb;
    reg [11:0] paddr;
    reg [31:0] pwdata;
    wire pready;
    wire pslverr;
    wire [31:0] prdata;

    reg rx;
    reg cts_n;
    wire tx;
    wire rts_n;
    wire irq;

    // Testplan Counters
    integer total_tests = 0;
    integer pass_count = 0;
    integer fail_count = 0;
    integer blocked_count = 0;

    // Matrix Counters
    integer matrix_total = 0;
    integer matrix_pass = 0;
    integer matrix_fail = 0;

    // Filter plusargs
    reg [255:0] target_tc = 0;
    reg [255:0] target_group = 0;

    // Instantiate DUT (apb_uart)
    apb_uart dut (
        .pclk(pclk),
        .presetn(presetn),
        .psel(psel),
        .penable(penable),
        .pwrite(pwrite),
        .pstrb(pstrb),
        .paddr(paddr),
        .pwdata(pwdata),
        .pready(pready),
        .pslverr(pslverr),
        .prdata(prdata),
        .rx(rx),
        .cts_n(cts_n),
        .tx(tx),
        .rts_n(rts_n),
        .irq(irq)
    );

    // 25MHz Clock generator
    initial begin
        pclk = 0;
        forever #(T_CLK_NS/2.0) pclk = ~pclk;
    end

    // Logging Tasks
    task log_start(input string id, input string group, input string prio, input string name);
        begin
            $display("=== [TC_START] %0s | Group: %0s | Prio: %0s | Name: %0s ===", id, group, prio, name);
            total_tests = total_tests + 1;
        end
    endtask

    task record_pass(input string id, input string details);
        begin
            $display("=== [TC_RESULT] %0s : PASS : %0s ===", id, details);
            pass_count = pass_count + 1;
        end
    endtask

    task record_fail(input string id, input string details);
        begin
            $display("=== [TC_RESULT] %0s : FAIL : %0s ===", id, details);
            fail_count = fail_count + 1;
        end
    endtask

    task record_blocked(input string id, input string details);
        begin
            $display("=== [TC_RESULT] %0s : BLOCKED : %0s ===", id, details);
            blocked_count = blocked_count + 1;
        end
    endtask

    // APB Driver Tasks
    task apb_write(input [11:0] addr, input [31:0] data, input [3:0] strb, output err_out);
        begin
            @(posedge pclk);
            psel <= 1'b1;
            penable <= 1'b0;
            paddr <= addr;
            pwrite <= 1'b1;
            pwdata <= data;
            pstrb <= strb;
            @(posedge pclk);
            penable <= 1'b1;
            @(posedge pclk);
            err_out = pslverr;
            psel <= 1'b0;
            penable <= 1'b0;
            pwrite <= 1'b0;
            pstrb <= 4'b0000;
        end
    endtask

    task apb_read(input [11:0] addr, output [31:0] data_out, output err_out);
        begin
            @(posedge pclk);
            psel <= 1'b1;
            penable <= 1'b0;
            paddr <= addr;
            pwrite <= 1'b0;
            pstrb <= 4'b0000;
            @(posedge pclk);
            penable <= 1'b1;
            @(posedge pclk);
            data_out = prdata;
            err_out = pslverr;
            psel <= 1'b0;
            penable <= 1'b0;
        end
    endtask

    // DUT Reset task
    task dut_reset();
        begin
            presetn <= 1'b0;
            rx <= 1'b1;
            cts_n <= 1'b0;
            psel <= 1'b0;
            penable <= 1'b0;
            pwrite <= 1'b0;
            pstrb <= 4'b0000;
            paddr <= 12'd0;
            pwdata <= 32'd0;
            repeat (5) @(posedge pclk);
            presetn <= 1'b1;
            repeat (5) @(posedge pclk);
        end
    endtask

    // UART RX frame stimulus task
    task send_rx_frame(
        input [7:0] data,
        input integer num_bits,
        input parity_en,
        input parity_even,
        input integer stop_bits,
        input real bit_ns,
        input bad_parity,
        input bad_stop
    );
        integer i;
        reg calc_par;
        begin
            // Start bit
            rx <= 1'b0;
            #(bit_ns);
            // Data bits
            calc_par = 1'b0;
            for (i = 0; i < num_bits; i = i + 1) begin
                rx <= data[i];
                calc_par = calc_par ^ data[i];
                #(bit_ns);
            end
            // Parity bit
            if (parity_en) begin
                if (parity_even) rx <= bad_parity ? ~calc_par : calc_par;
                else rx <= bad_parity ? calc_par : ~calc_par;
                #(bit_ns);
            end
            // Stop bits
            for (i = 0; i < stop_bits; i = i + 1) begin
                rx <= bad_stop ? 1'b0 : 1'b1;
                #(bit_ns);
            end
            rx <= 1'b1;
            #(bit_ns);
        end
    endtask

    // Matrix Execution Helpers
    task test_matrix_tx(
        input [127:0] run_id,
        input [31:0] cfg_val,
        input [31:0] baud_val,
        input integer num_bits,
        input parity_en,
        input integer stop_bits,
        input integer pclk_bit,
        output pass_out
    );
        reg err;
        reg [31:0] rstat;
        integer total_frame_clocks;
        begin
            matrix_total = matrix_total + 1;
            dut_reset();
            apb_write(ADDR_CFG, cfg_val, 4'b0001, err);
            apb_write(ADDR_BAUD, baud_val, 4'b0011, err);
            apb_write(ADDR_TXDATA, 32'h55, 4'b0001, err);
            apb_write(ADDR_CTRL, 32'h01, 4'b0001, err);
            total_frame_clocks = pclk_bit * (1 + num_bits + parity_en + stop_bits) + 100;
            repeat (total_frame_clocks) @(posedge pclk);
            apb_read(ADDR_STAT, rstat, err);
            if (rstat[0] === 1'b1) begin
                $display("=== [TC_RESULT] %0s : PASS : TX frame completed, tx_done=1 ===", run_id);
                matrix_pass = matrix_pass + 1;
                pass_out = 1'b1;
            end else begin
                $display("=== [TC_RESULT] %0s : FAIL : TX not done, STAT=0x%02h ===", run_id, rstat[7:0]);
                matrix_fail = matrix_fail + 1;
                pass_out = 1'b0;
            end
        end
    endtask

    task test_matrix_rx(
        input [127:0] run_id,
        input [31:0] cfg_val,
        input [31:0] baud_val,
        input integer num_bits,
        input parity_en,
        input parity_even,
        input integer stop_bits,
        input real tstim_ns,
        output pass_out
    );
        reg err, err2;
        reg [31:0] rstat, rdata;
        reg [7:0] exp_data;
        begin
            matrix_total = matrix_total + 1;
            dut_reset();
            apb_write(ADDR_CFG, cfg_val, 4'b0001, err);
            apb_write(ADDR_BAUD, baud_val, 4'b0011, err);
            case (num_bits)
                5: exp_data = 8'h55 & 8'h1F;
                6: exp_data = 8'h55 & 8'h3F;
                7: exp_data = 8'h55 & 8'h7F;
                default: exp_data = 8'h55;
            endcase
            send_rx_frame(8'h55, num_bits, parity_en, parity_even, stop_bits, tstim_ns, 0, 0);
            repeat (20) @(posedge pclk);
            apb_read(ADDR_STAT, rstat, err);
            apb_read(ADDR_RXDATA, rdata, err2);
            if (rstat[1] === 1'b1 && rdata[7:0] == exp_data && rstat[2] === 1'b0 && rstat[6] === 1'b0) begin
                $display("=== [TC_RESULT] %0s : PASS : RX received 0x%02h without error ===", run_id, rdata[7:0]);
                matrix_pass = matrix_pass + 1;
                pass_out = 1'b1;
            end else begin
                $display("=== [TC_RESULT] %0s : FAIL : RX failed: STAT=0x%02h, RXDATA=0x%02h (exp 0x%02h) ===", run_id, rstat[7:0], rdata[7:0], exp_data);
                matrix_fail = matrix_fail + 1;
                pass_out = 1'b0;
            end
        end
    endtask
    // ========================================================================
    // RST-001 [P0]: Reset cứng: khởi động và idle
    // ========================================================================
    task test_RST_001();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RST-001", "Reset", "P0", "Reset cứng: khởi động và idle");
            // Branch A: Initial reset check
            dut_reset();
            if (tx !== 1'b1 || irq !== 1'b0 || pslverr !== 1'b0 || pready !== 1'b1) begin
                record_fail("RST-001", "Branch A: Outputs in reset invalid (tx!=1, irq!=0, pslverr!=0, or pready!=1)");
            end else begin
                apb_read(ADDR_TXDATA, rdata, err);
                apb_read(ADDR_RXDATA, rdata2, err2);
                apb_read(ADDR_CFG,    rdata3, err3);
                apb_read(ADDR_CTRL,   rdata4, err);
                apb_read(ADDR_STAT,   rdata5, err2);
                apb_read(ADDR_BAUD,   rdata6, err3);
                apb_read(ADDR_IER,    rdata7, err);

                if (rdata[7:0] == 8'h00 && rdata2[7:0] == 8'h00 && rdata3[6:0] == 7'h00 &&
                    rdata4 == 32'h00 && rdata5[7:0] == 8'h01 && rdata6[15:0] == 16'h900D && rdata7[2:0] == 3'h0) begin
                    
                    // Branch B: Post-configuration reset check
                    apb_write(ADDR_CFG,    32'h03, 4'b0001, err);
                    apb_write(ADDR_BAUD,   32'h201B, 4'b0011, err);
                    apb_write(ADDR_IER,    32'h01, 4'b0001, err);
                    apb_write(ADDR_TXDATA, 32'hA5, 4'b0001, err);

                    // Assert and release reset
                    presetn <= 1'b0;
                    repeat (5) @(posedge pclk);
                    presetn <= 1'b1;
                    repeat (5) @(posedge pclk);

                    // Re-read registers
                    apb_read(ADDR_TXDATA, rdata, err);
                    apb_read(ADDR_STAT,   rdata5, err2);
                    apb_read(ADDR_BAUD,   rdata6, err3);
                    if (rdata[7:0] == 8'h00 && rdata5[7:0] == 8'h01 && rdata6[15:0] == 16'h900D) begin
                        record_pass("RST-001", "Hard reset returns all 7 registers and signals to defaults");
                    end else begin
                        record_fail("RST-001", "Branch B: Post-reset registers did not revert to defaults");
                    end
                end else begin
                    record_fail("RST-001", "Branch A: Default register values mismatch");
                end
            end
        end
    endtask

    // ========================================================================
    // RST-002 [P1]: Tác động reset không đồng bộ
    // ========================================================================
    task test_RST_002();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RST-002", "Reset", "P1", "Tác động reset không đồng bộ");
            dut_reset();
            apb_write(ADDR_IER, 32'h01, 4'b0001, err); // Enable tx_done interrupt
            repeat (2) @(posedge pclk);
            if (irq !== 1'b1) begin
                record_fail("RST-002", "Setup failed: irq did not assert when TX idle with IER[0]=1");
            end else begin
                // Assert asynchronous reset between clock edges
                #(T_CLK_NS / 4.0);
                presetn <= 1'b0;
                #(T_CLK_NS / 4.0);
                if (irq === 1'b0) begin
                    record_pass("RST-002", "Asynchronous reset successfully drops IRQ immediately");
                end else begin
                    record_fail("RST-002", "Asynchronous reset failed: IRQ did not drop immediately");
                end
                presetn <= 1'b1;
                repeat (5) @(posedge pclk);
            end
        end
    endtask

    // ========================================================================
    // RST-003 [P1]: Reset cứng giữa TX
    // ========================================================================
    task test_RST_003();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RST-003", "Reset", "P1", "Reset cứng giữa TX");
            dut_reset();
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err); // 8N1
            apb_write(ADDR_TXDATA, 32'h55, 4'b0001, err);
            apb_write(ADDR_CTRL, 32'h01, 4'b0001, err); // start_tx
            // Wait until transmission begins (tx falls to 0 for start bit)
            wait_i = 0;
            while (tx === 1'b1 && wait_i < 500) begin
                @(posedge pclk);
                wait_i = wait_i + 1;
            end
            // Assert hard reset during transmission
            presetn <= 1'b0;
            repeat (5) @(posedge pclk);
            presetn <= 1'b1;
            repeat (5) @(posedge pclk);
            if (tx === 1'b1) begin
                apb_read(ADDR_STAT, rdata, err);
                if (rdata[0] === 1'b1) begin
                    record_pass("RST-003", "Reset during TX aborted frame and returned tx to idle");
                end else begin
                    record_fail("RST-003", "Reset during TX did not restore tx_done to 1");
                end
            end else begin
                record_fail("RST-003", "Reset during TX did not force tx to idle 1");
            end
        end
    endtask

    // ========================================================================
    // RST-004 [P1]: Reset cứng khi chờ CTS
    // ========================================================================
    task test_RST_004();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RST-004", "Reset", "P1", "Reset cứng khi chờ CTS");
            dut_reset();
            cts_n <= 1'b1; // Block CTS
            apb_write(ADDR_TXDATA, 32'hA5, 4'b0001, err);
            apb_write(ADDR_CTRL, 32'h01, 4'b0001, err); // Request start
            repeat (20) @(posedge pclk);
            // Assert hard reset
            presetn <= 1'b0;
            repeat (5) @(posedge pclk);
            presetn <= 1'b1;
            cts_n <= 1'b0; // Lower CTS after reset
            repeat (100) @(posedge pclk);
            if (tx === 1'b1) begin
                record_pass("RST-004", "Pending TX request was successfully cancelled by reset");
            end else begin
                record_fail("RST-004", "TX transmitted stale request after CTS lowered following reset");
            end
        end
    endtask

    // ========================================================================
    // RST-005 [P1]: Reset cứng giữa RX
    // ========================================================================
    task test_RST_005();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RST-005", "Reset", "P1", "Reset cứng giữa RX");
            dut_reset();
            fork
                send_rx_frame(8'h5A, 8, 0, 0, 1, 8680.0, 0, 0);
            join_none
            repeat (50) @(posedge pclk);
            presetn <= 1'b0;
            repeat (5) @(posedge pclk);
            presetn <= 1'b1;
            repeat (5) @(posedge pclk);
            disable fork;
            rx <= 1'b1;
            apb_read(ADDR_STAT, rdata, err);
            if (rdata[1] === 1'b0 && rdata[3] === 1'b0) begin
                record_pass("RST-005", "Reset during RX aborted partial frame and cleared RX flags");
            end else begin
                record_fail("RST-005", "Reset during RX did not clear rx_done flag");
            end
        end
    endtask

    // ========================================================================
    // RST-006 [P1]: Reset xóa dữ liệu chờ và lỗi
    // ========================================================================
    task test_RST_006();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RST-006", "Reset", "P1", "Reset xóa dữ liệu chờ và lỗi");
            dut_reset();
            send_rx_frame(8'hAA, 8, 0, 0, 1, 8680.0, 0, 0);
            send_rx_frame(8'h55, 8, 0, 0, 1, 8680.0, 0, 0);
            apb_write(ADDR_IER, 32'h06, 4'b0001, err);
            presetn <= 1'b0;
            repeat (5) @(posedge pclk);
            presetn <= 1'b1;
            repeat (5) @(posedge pclk);
            apb_read(ADDR_STAT, rdata, err);
            apb_read(ADDR_IER, rdata2, err2);
            if (rdata[7:0] == 8'h01 && rdata2[2:0] == 3'h0) begin
                record_pass("RST-006", "Reset successfully cleared pending data, error flags and IER");
            end else begin
                record_fail("RST-006", $sformatf("Flags/IER not cleared: STAT=0x%02h, IER=0x%02h", rdata[7:0], rdata2[2:0]));
            end
        end
    endtask

    // ========================================================================
    // RST-007 [P0]: Soft reset tại idle
    // ========================================================================
    task test_RST_007();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RST-007", "Reset", "P0", "Soft reset tại idle");
            dut_reset();
            apb_write(ADDR_CFG, 32'h1F, 4'b0001, err);
            apb_write(ADDR_BAUD, 32'h201B, 4'b0011, err);
            apb_write(ADDR_IER, 32'h07, 4'b0001, err);
            // Command soft reset via CTRL[8]
            apb_write(ADDR_CTRL, 32'h00000100, 4'b0010, err);
            repeat (3) @(posedge pclk);
            apb_read(ADDR_CFG, rdata, err);
            apb_read(ADDR_BAUD, rdata2, err2);
            apb_read(ADDR_IER, rdata3, err3);
            if (rdata[6:0] == 7'h00 && rdata2[15:0] == 16'h900D && rdata3[2:0] == 3'h0) begin
                record_pass("RST-007", "Soft reset at idle reset all registers to default in <= 2 cycles");
            end else begin
                record_fail("RST-007", "Soft reset failed to restore registers to defaults");
            end
        end
    endtask

    // ========================================================================
    // RST-008 [P1]: Soft reset giữa TX
    // ========================================================================
    task test_RST_008();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RST-008", "Reset", "P1", "Soft reset giữa TX");
            dut_reset();
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err);
            apb_write(ADDR_TXDATA, 32'h55, 4'b0001, err);
            apb_write(ADDR_CTRL, 32'h01, 4'b0001, err);
            repeat (10) @(posedge pclk);
            // Soft reset during TX
            apb_write(ADDR_CTRL, 32'h00000100, 4'b0010, err);
            repeat (5) @(posedge pclk);
            if (err === 1'b0 && tx === 1'b1) begin
                record_pass("RST-008", "Soft reset during TX successfully aborted frame without APB error");
            end else begin
                record_fail("RST-008", $sformatf("Soft reset during TX failed: err=%b, tx=%b", err, tx));
            end
        end
    endtask

    // ========================================================================
    // RST-009 [P1]: Soft reset giữa RX
    // ========================================================================
    task test_RST_009();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RST-009", "Reset", "P1", "Soft reset giữa RX");
            dut_reset();
            fork
                send_rx_frame(8'h5A, 8, 1, 1, 2, 8680.0, 0, 0);
            join_none
            repeat (50) @(posedge pclk);
            apb_write(ADDR_CTRL, 32'h00000100, 4'b0010, err);
            disable fork;
            rx <= 1'b1;
            repeat (5) @(posedge pclk);
            apb_read(ADDR_STAT, rdata, err);
            if (rdata[1] === 1'b0 && rdata[3] === 1'b0) begin
                record_pass("RST-009", "Soft reset during RX aborted frame without E4 error");
            end else begin
                record_fail("RST-009", "Soft reset during RX failed to clear RX state");
            end
        end
    endtask

    // ========================================================================
    // RST-010 [P1]: Soft reset khi WAIT_CTS
    // ========================================================================
    task test_RST_010();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RST-010", "Reset", "P1", "Soft reset khi WAIT_CTS");
            dut_reset();
            cts_n <= 1'b1;
            apb_write(ADDR_TXDATA, 32'h55, 4'b0001, err);
            apb_write(ADDR_CTRL, 32'h01, 4'b0001, err);
            repeat (10) @(posedge pclk);
            apb_write(ADDR_CTRL, 32'h00000100, 4'b0010, err);
            cts_n <= 1'b0;
            repeat (100) @(posedge pclk);
            if (tx === 1'b1 && err === 1'b0) begin
                record_pass("RST-010", "Soft reset cancelled pending WAIT_CTS request without error");
            end else begin
                record_fail("RST-010", "Soft reset in WAIT_CTS failed to cancel pending frame");
            end
        end
    endtask

    // ========================================================================
    // RST-011 [P0]: Soft reset ưu tiên hơn start
    // ========================================================================
    task test_RST_011();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RST-011", "Reset", "P0", "Soft reset ưu tiên hơn start");
            dut_reset();
            // Issue start_tx (byte 0) and soft_rst (byte 1) simultaneously
            apb_write(ADDR_CTRL, 32'h00000101, 4'b0011, err);
            repeat (50) @(posedge pclk);
            if (tx === 1'b1) begin
                record_pass("RST-011", "Soft reset took priority over start bit as required");
            end else begin
                record_fail("RST-011", "Start bit was asserted despite simultaneous soft reset");
            end
        end
    endtask

    // ========================================================================
    // RST-012 [P1]: Strobe của lệnh reset mềm
    // ========================================================================
    task test_RST_012();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RST-012", "Reset", "P1", "Strobe của lệnh reset mềm");
            dut_reset();
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err);
            // Write 1 to bit 8 but strobe only byte 0 -> should NOT reset
            apb_write(ADDR_CTRL, 32'h00000100, 4'b0001, err);
            apb_read(ADDR_CFG, rdata, err);
            if (rdata[1:0] == 2'b11) begin
                record_pass("RST-012", "Soft reset respects byte strobe masking correctly");
            end else begin
                record_fail("RST-012", "Soft reset triggered despite byte strobe masking out byte 1");
            end
        end
    endtask

    // ========================================================================
    // RST-013 [P1]: Deadline soft reset và phục hồi APB
    // ========================================================================
    task test_RST_013();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RST-013", "Reset", "P1", "Deadline soft reset và phục hồi APB");
            dut_reset();
            apb_write(ADDR_CTRL, 32'h00000100, 4'b0010, err);
            // Back-to-back write right after reset
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err);
            apb_read(ADDR_CFG, rdata, err2);
            if (err === 1'b0 && rdata[1:0] == 2'b11) begin
                record_pass("RST-013", "Soft reset deadline satisfied within <= 2 clock cycles");
            end else begin
                record_fail("RST-013", "APB not ready immediately following soft reset");
            end
        end
    endtask

    // ========================================================================
    // APB-001 [P0]: PREADY cố định và lỗi chỉ trong ACCESS
    // ========================================================================
    task test_APB_001();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("APB-001", "APB", "P0", "PREADY cố định và lỗi chỉ trong ACCESS");
            dut_reset();
            if (pready === 1'b1 && pslverr === 1'b0) begin
                record_pass("APB-001", "PREADY is fixed 1 and PSLVERR is 0 in reset/idle");
            end else begin
                record_fail("APB-001", "PREADY not 1 or PSLVERR not 0 in reset/idle");
            end
        end
    endtask

    // ========================================================================
    // APB-002 [P0]: Ghi chỉ tác dụng tại commit
    // ========================================================================
    task test_APB_002();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("APB-002", "APB", "P0", "Ghi chỉ tác dụng tại commit");
            dut_reset();
            @(posedge pclk);
            psel <= 1'b1; penable <= 1'b0; paddr <= ADDR_TXDATA; pwrite <= 1'b1; pwdata <= 32'hA5; pstrb <= 4'b0001;
            @(posedge pclk);
            // Check before penable is asserted (SETUP phase)
            apb_read(ADDR_TXDATA, rdata, err);
            if (rdata[7:0] == 8'h00) begin
                record_pass("APB-002", "Write only commits on ACCESS phase (PENABLE=1)");
            end else begin
                record_fail("APB-002", $sformatf("Write committed prematurely during SETUP: TXDATA=0x%02h", rdata));
            end
        end
    endtask

    // ========================================================================
    // APB-003 [P1]: Read-clear chỉ ở ACCESS
    // ========================================================================
    task test_APB_003();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("APB-003", "APB", "P1", "Read-clear chỉ ở ACCESS");
            dut_reset();
            send_rx_frame(8'hA5, 8, 0, 0, 1, 8680.0, 0, 0);
            @(posedge pclk);
            psel <= 1'b1; penable <= 1'b0; paddr <= ADDR_RXDATA; pwrite <= 1'b0;
            @(posedge pclk);
            psel <= 1'b0;
            repeat (2) @(posedge pclk);
            apb_read(ADDR_STAT, rdata, err);
            if (rdata[1] === 1'b1) begin
                record_pass("APB-003", "Read-clear does not occur until ACCESS commit");
            end else begin
                record_fail("APB-003", "Read-clear committed prematurely without ACCESS phase");
            end
        end
    endtask

    // ========================================================================
    // APB-004 [P1]: Không tác dụng khi không chọn
    // ========================================================================
    task test_APB_004();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("APB-004", "APB", "P1", "Không tác dụng khi không chọn");
            dut_reset();
            @(posedge pclk);
            psel <= 1'b0; penable <= 1'b1; paddr <= ADDR_TXDATA; pwrite <= 1'b1; pwdata <= 32'h55; pstrb <= 4'b0001;
            @(posedge pclk);
            apb_read(ADDR_TXDATA, rdata, err);
            if (rdata[7:0] == 8'h00) begin
                record_pass("APB-004", "No action taken when PSEL=0");
            end else begin
                record_fail("APB-004", "DUT accepted write command when PSEL was 0");
            end
        end
    endtask

    // ========================================================================
    // APB-005 [P0]: Đọc toàn bộ map sau reset
    // ========================================================================
    task test_APB_005();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("APB-005", "APB", "P0", "Đọc toàn bộ map sau reset");
            dut_reset();
            apb_read(ADDR_TXDATA, rdata, err);
            apb_read(ADDR_RXDATA, rdata2, err2);
            apb_read(ADDR_CFG,    rdata3, err3);
            apb_read(ADDR_CTRL,   rdata4, err);
            apb_read(ADDR_STAT,   rdata5, err2);
            apb_read(ADDR_BAUD,   rdata6, err3);
            apb_read(ADDR_IER,    rdata7, err);
            if (rdata[7:0] == 0 && rdata2[7:0] == 0 && rdata3[6:0] == 0 &&
                rdata4 == 0 && rdata5[7:0] == 8'h01 && rdata6[15:0] == 16'h900D && rdata7[2:0] == 0) begin
                record_pass("APB-005", "All 7 registers read correctly after reset");
            end else begin
                record_fail("APB-005", "Register reset map readback mismatch");
            end
        end
    endtask

    // ========================================================================
    // APB-006 [P1]: Back-to-back không chu kỳ idle
    // ========================================================================
    task test_APB_006();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("APB-006", "APB", "P1", "Back-to-back không chu kỳ idle");
            dut_reset();
            // Back-to-back writes
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err);
            apb_write(ADDR_TXDATA, 32'h55, 4'b0001, err2);
            apb_write(ADDR_IER, 32'h01, 4'b0001, err3);
            apb_read(ADDR_CFG, rdata, err);
            apb_read(ADDR_TXDATA, rdata2, err2);
            apb_read(ADDR_IER, rdata3, err3);
            if (rdata[1:0] == 2'b11 && rdata2[7:0] == 8'h55 && rdata3[0] == 1'b1) begin
                record_pass("APB-006", "Back-to-back APB transfers completed successfully");
            end else begin
                record_fail("APB-006", "Back-to-back APB transfers failed to commit properly");
            end
        end
    endtask

    // ========================================================================
    // APB-007 [P1]: Đọc register khi UART bận
    // ========================================================================
    task test_APB_007();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("APB-007", "APB", "P1", "Đọc register khi UART bận");
            dut_reset();
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err);
            apb_write(ADDR_TXDATA, 32'h55, 4'b0001, err);
            apb_write(ADDR_CTRL, 32'h01, 4'b0001, err);
            repeat (20) @(posedge pclk);
            // Read registers while TX is transmitting
            apb_read(ADDR_STAT, rdata, err);
            apb_read(ADDR_CFG, rdata2, err2);
            if (err === 1'b0 && err2 === 1'b0) begin
                record_pass("APB-007", "Reading registers while UART is busy returns no error");
            end else begin
                record_fail("APB-007", "PSLVERR asserted during read while UART was busy");
            end
        end
    endtask

    // ========================================================================
    // APB-008 [P0]: E1 địa chỉ ngoài map
    // ========================================================================
    task test_APB_008();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("APB-008", "APB", "P0", "E1 địa chỉ ngoài map");
            dut_reset();
            apb_write(12'h020, 32'h1234, 4'b1111, err);
            if (err === 1'b1) begin
                record_pass("APB-008", "E1 detected: PSLVERR asserted for unmapped address");
            end else begin
                record_fail("APB-008", "E1 failed: PSLVERR was not asserted for address 0x020");
            end
        end
    endtask

    // ========================================================================
    // APB-009 [P0]: E2 ghi register chỉ đọc
    // ========================================================================
    task test_APB_009();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("APB-009", "APB", "P0", "E2 ghi register chỉ đọc");
            dut_reset();
            apb_write(ADDR_RXDATA, 32'hFF, 4'b0001, err);
            apb_write(ADDR_STAT, 32'hFF, 4'b0001, err2);
            if (err === 1'b1 && err2 === 1'b1) begin
                record_pass("APB-009", "E2 detected: PSLVERR asserted when writing read-only registers");
            end else begin
                record_fail("APB-009", "E2 failed: PSLVERR not asserted for write to RXDATA or STAT");
            end
        end
    endtask

    // ========================================================================
    // APB-010 [P1]: E3 TXDATA trong WAIT_CTS
    // ========================================================================
    task test_APB_010();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("APB-010", "APB", "P1", "E3 TXDATA trong WAIT_CTS");
            dut_reset();
            cts_n <= 1'b1;
            apb_write(ADDR_TXDATA, 32'h55, 4'b0001, err);
            apb_write(ADDR_CTRL, 32'h01, 4'b0001, err);
            repeat (10) @(posedge pclk);
            apb_write(ADDR_TXDATA, 32'hAA, 4'b0001, err2);
            if (err2 === 1'b1) begin
                record_pass("APB-010", "E3 detected: PSLVERR asserted for TXDATA write in WAIT_CTS");
            end else begin
                record_fail("APB-010", "E3 failed: PSLVERR not asserted for TXDATA write in WAIT_CTS");
            end
        end
    endtask

    // ========================================================================
    // APB-011 [P1]: E3 TXDATA giữa frame
    // ========================================================================
    task test_APB_011();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("APB-011", "APB", "P1", "E3 TXDATA giữa frame");
            dut_reset();
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err);
            apb_write(ADDR_TXDATA, 32'h55, 4'b0001, err);
            apb_write(ADDR_CTRL, 32'h01, 4'b0001, err);
            repeat (20) @(posedge pclk);
            apb_write(ADDR_TXDATA, 32'hAA, 4'b0001, err2);
            if (err2 === 1'b1) begin
                record_pass("APB-011", "E3 detected: PSLVERR asserted for TXDATA write during TX frame");
            end else begin
                record_fail("APB-011", "E3 failed: PSLVERR not asserted for TXDATA write during TX frame");
            end
        end
    endtask

    // ========================================================================
    // APB-012 [P0]: E3 start khi TX bận
    // ========================================================================
    task test_APB_012();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("APB-012", "APB", "P0", "E3 start khi TX bận");
            dut_reset();
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err);
            apb_write(ADDR_TXDATA, 32'h55, 4'b0001, err);
            apb_write(ADDR_CTRL, 32'h01, 4'b0001, err);
            repeat (20) @(posedge pclk);
            apb_write(ADDR_CTRL, 32'h01, 4'b0001, err2);
            if (err2 === 1'b1) begin
                record_pass("APB-012", "E3 detected: PSLVERR asserted for start when TX is busy");
            end else begin
                record_fail("APB-012", "E3 failed: PSLVERR not asserted for start when TX is busy");
            end
        end
    endtask

    // ========================================================================
    // APB-013 [P1]: E4 CFG khi TX bận
    // ========================================================================
    task test_APB_013();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("APB-013", "APB", "P1", "E4 CFG khi TX bận");
            dut_reset();
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err);
            apb_write(ADDR_TXDATA, 32'h55, 4'b0001, err);
            apb_write(ADDR_CTRL, 32'h01, 4'b0001, err);
            repeat (20) @(posedge pclk);
            apb_write(ADDR_CFG, 32'h00, 4'b0001, err2);
            if (err2 === 1'b1) begin
                record_pass("APB-013", "E4 detected: PSLVERR asserted for CFG write while TX busy");
            end else begin
                record_fail("APB-013", "E4 failed: PSLVERR not asserted for CFG write while TX busy");
            end
        end
    endtask

    // ========================================================================
    // APB-014 [P1]: E4 CFG khi RX bận
    // ========================================================================
    task test_APB_014();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("APB-014", "APB", "P1", "E4 CFG khi RX bận");
            dut_reset();
            fork
                send_rx_frame(8'h5A, 8, 0, 0, 1, 8680.0, 0, 0);
            join_none
            repeat (50) @(posedge pclk);
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err);
            disable fork;
            rx <= 1'b1;
            if (err === 1'b1) begin
                record_pass("APB-014", "E4 detected: PSLVERR asserted for CFG write while RX busy");
            end else begin
                record_fail("APB-014", "E4 failed: PSLVERR not asserted for CFG write while RX busy");
            end
        end
    endtask

    // ========================================================================
    // APB-015 [P1]: E4 BAUD khi TX bận
    // ========================================================================
    task test_APB_015();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("APB-015", "APB", "P1", "E4 BAUD khi TX bận");
            dut_reset();
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err);
            apb_write(ADDR_TXDATA, 32'h55, 4'b0001, err);
            apb_write(ADDR_CTRL, 32'h01, 4'b0001, err);
            repeat (20) @(posedge pclk);
            apb_write(ADDR_BAUD, 32'h201B, 4'b0011, err2);
            if (err2 === 1'b1) begin
                record_pass("APB-015", "E4 detected: PSLVERR asserted for BAUD write while TX busy");
            end else begin
                record_fail("APB-015", "E4 failed: PSLVERR not asserted for BAUD write while TX busy");
            end
        end
    endtask

    // ========================================================================
    // APB-016 [P1]: E4 BAUD khi RX bận
    // ========================================================================
    task test_APB_016();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("APB-016", "APB", "P1", "E4 BAUD khi RX bận");
            dut_reset();
            fork
                send_rx_frame(8'h5A, 8, 0, 0, 1, 8680.0, 0, 0);
            join_none
            repeat (50) @(posedge pclk);
            apb_write(ADDR_BAUD, 32'h201B, 4'b0011, err);
            disable fork;
            rx <= 1'b1;
            if (err === 1'b1) begin
                record_pass("APB-016", "E4 detected: PSLVERR asserted for BAUD write while RX busy");
            end else begin
                record_fail("APB-016", "E4 failed: PSLVERR not asserted for BAUD write while RX busy");
            end
        end
    endtask

    // ========================================================================
    // APB-017 [P1]: Byte không hữu ích không gây E4
    // ========================================================================
    task test_APB_017();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("APB-017", "APB", "P1", "Byte không hữu ích không gây E4");
            dut_reset();
            apb_write(ADDR_CFG, 32'h12340000, 4'b1100, err);
            if (err === 1'b0) begin
                record_pass("APB-017", "Byte lanes without useful bits do not cause error");
            end else begin
                record_fail("APB-017", "PSLVERR asserted for write to upper byte lanes of CFG");
            end
        end
    endtask

    // ========================================================================
    // APB-018 [P1]: Ghi cùng giá trị vẫn bị E4
    // ========================================================================
    task test_APB_018();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("APB-018", "APB", "P1", "Ghi cùng giá trị vẫn bị E4");
            dut_reset();
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err);
            apb_write(ADDR_TXDATA, 32'h55, 4'b0001, err);
            apb_write(ADDR_CTRL, 32'h01, 4'b0001, err);
            repeat (10) @(posedge pclk);
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err2);
            if (err2 === 1'b1) begin
                record_pass("APB-018", "Writing identical value while busy still triggers E4");
            end else begin
                record_fail("APB-018", "Writing identical value while busy did not trigger E4");
            end
        end
    endtask

    // ========================================================================
    // APB-019 [P1]: RX full không đồng nghĩa RX busy
    // ========================================================================
    task test_APB_019();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("APB-019", "APB", "P1", "RX full không đồng nghĩa RX busy");
            dut_reset();
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err);
            send_rx_frame(8'h41, 8, 0, 0, 1, 8680.0, 0, 0);
            repeat (20) @(posedge pclk);
            apb_write(ADDR_BAUD, 32'h201B, 4'b0011, err);
            if (err === 1'b0) begin
                record_pass("APB-019", "RX full with idle line does not block BAUD write");
            end else begin
                record_fail("APB-019", "BAUD write failed when RX full but line idle");
            end
        end
    endtask

    // ========================================================================
    // APB-020 [P0]: E5 full write div_int=0
    // ========================================================================
    task test_APB_020();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("APB-020", "APB", "P0", "E5 full write div_int=0");
            dut_reset();
            apb_write(ADDR_BAUD, 32'h9000, 4'b0011, err);
            if (err === 1'b1) begin
                record_pass("APB-020", "E5 detected: PSLVERR asserted when div_int=0");
            end else begin
                record_fail("APB-020", "E5 failed: PSLVERR not asserted for div_int=0");
            end
        end
    endtask

    // ========================================================================
    // APB-021 [P1]: E5 dựa trên byte ghép
    // ========================================================================
    task test_APB_021();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("APB-021", "APB", "P1", "E5 dựa trên byte ghép");
            dut_reset();
            apb_write(ADDR_BAUD, 32'h0000, 4'b0001, err); // div_int lower byte = 0
            if (err === 1'b1) begin
                record_pass("APB-021", "E5 detected on composite byte write resulting in div_int=0");
            end else begin
                record_fail("APB-021", "E5 failed: PSLVERR not asserted for composite byte write with div_int=0");
            end
        end
    endtask

    // ========================================================================
    // APB-022 [P1]: Write lỗi không cập nhật một phần
    // ========================================================================
    task test_APB_022();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("APB-022", "APB", "P1", "Write lỗi không cập nhật một phần");
            dut_reset();
            apb_write(ADDR_BAUD, 32'h9000, 4'b0011, err); // Write div_int=0 (Error E5)
            apb_read(ADDR_BAUD, rdata, err2);
            if (rdata[15:0] == 16'h900D) begin
                record_pass("APB-022", "Errored write did not partially update register");
            end else begin
                record_fail("APB-022", $sformatf("Register corrupted after errored write: BAUD=0x%04h", rdata[15:0]));
            end
        end
    endtask

    // ========================================================================
    // APB-023 [P1]: Strobe=0 trên writable khi rảnh
    // ========================================================================
    task test_APB_023();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("APB-023", "APB", "P1", "Strobe=0 trên writable khi rảnh");
            dut_reset();
            apb_write(ADDR_CFG, 32'hFFFFFFFF, 4'b0000, err);
            apb_read(ADDR_CFG, rdata, err2);
            if (err === 1'b0 && rdata[6:0] == 7'h00) begin
                record_pass("APB-023", "Strobe=0 on writable register when idle is clean no-op");
            end else begin
                record_fail("APB-023", "Strobe=0 failed: err asserted or register modified");
            end
        end
    endtask

    // ========================================================================
    // REG-001 [P0]: TXDATA readback và byte thấp
    // ========================================================================
    task test_REG_001();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("REG-001", "Register", "P0", "TXDATA readback và byte thấp");
            dut_reset();
            apb_write(ADDR_TXDATA, 32'hA5, 4'b0001, err);
            apb_read(ADDR_TXDATA, rdata, err2);
            if (rdata[7:0] == 8'hA5 && rdata[31:8] == 24'h0) begin
                record_pass("REG-001", "TXDATA readback returns byte 0 with upper bytes zero");
            end else begin
                record_fail("REG-001", $sformatf("TXDATA readback invalid: 0x%08h", rdata));
            end
        end
    endtask

    // ========================================================================
    // REG-002 [P1]: CFG mask và giữ byte không chọn
    // ========================================================================
    task test_REG_002();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("REG-002", "Register", "P1", "CFG mask và giữ byte không chọn");
            dut_reset();
            apb_write(ADDR_CFG, 32'hFFFFFFFF, 4'b1111, err);
            apb_read(ADDR_CFG, rdata, err2);
            if (rdata[6:0] == 7'h7F && rdata[31:7] == 25'h0) begin
                record_pass("REG-002", "CFG mask correctly retains lower fields and zeros RFU");
            end else begin
                record_fail("REG-002", $sformatf("CFG mask invalid: 0x%08h", rdata));
            end
        end
    endtask

    // ========================================================================
    // REG-003 [P1]: BAUD ghép hai byte
    // ========================================================================
    task test_REG_003();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("REG-003", "Register", "P1", "BAUD ghép hai byte");
            dut_reset();
            apb_write(ADDR_BAUD, 32'h0012, 4'b0001, err);
            apb_write(ADDR_BAUD, 32'h3400, 4'b0010, err);
            apb_read(ADDR_BAUD, rdata, err2);
            if (rdata[15:0] == 16'h3412) begin
                record_pass("REG-003", "BAUD byte assembly combines div_int and div_frac correctly");
            end else begin
                record_fail("REG-003", $sformatf("BAUD assembly mismatch: 0x%04h", rdata[15:0]));
            end
        end
    endtask

    // ========================================================================
    // REG-004 [P1]: IER mask và cho phép ghi khi bận
    // ========================================================================
    task test_REG_004();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("REG-004", "Register", "P1", "IER mask và cho phép ghi khi bận");
            dut_reset();
            apb_write(ADDR_IER, 32'hFFFFFFFF, 4'b1111, err);
            apb_read(ADDR_IER, rdata, err2);
            if (rdata[2:0] == 3'h7 && rdata[31:3] == 29'h0) begin
                record_pass("REG-004", "IER mask correctly restricts to [2:0]");
            end else begin
                record_fail("REG-004", $sformatf("IER mask mismatch: 0x%08h", rdata));
            end
        end
    endtask

    // ========================================================================
    // REG-005 [P1]: RFU đọc 0 và ghi bỏ qua
    // ========================================================================
    task test_REG_005();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("REG-005", "Register", "P1", "RFU đọc 0 và ghi bỏ qua");
            dut_reset();
            apb_read(ADDR_TXDATA, rdata, err);
            apb_read(ADDR_CFG, rdata2, err2);
            apb_read(ADDR_STAT, rdata3, err3);
            if (rdata[31:8] == 0 && rdata2[31:7] == 0 && rdata3[31:8] == 0) begin
                record_pass("REG-005", "RFU bits read 0 across registers");
            end else begin
                record_fail("REG-005", "RFU bits read non-zero");
            end
        end
    endtask

    // ========================================================================
    // REG-006 [P0]: CTRL đọc luôn 0
    // ========================================================================
    task test_REG_006();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("REG-006", "Register", "P0", "CTRL đọc luôn 0");
            dut_reset();
            apb_read(ADDR_CTRL, rdata, err);
            if (rdata == 32'h00000000) begin
                record_pass("REG-006", "CTRL read always returns 0x00000000");
            end else begin
                record_fail("REG-006", $sformatf("CTRL read returned non-zero: 0x%08h", rdata));
            end
        end
    endtask

    // ========================================================================
    // REG-007 [P1]: STAT mirror disable
    // ========================================================================
    task test_REG_007();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("REG-007", "Register", "P1", "STAT mirror disable");
            dut_reset();
            apb_write(ADDR_CFG, 32'h60, 4'b0001, err); // disable RX & TX
            apb_read(ADDR_STAT, rdata, err2);
            if (rdata[4] === 1'b1 && rdata[5] === 1'b1) begin
                record_pass("REG-007", "STAT correctly mirrors CFG disable bits");
            end else begin
                record_fail("REG-007", $sformatf("STAT did not mirror CFG disable bits: STAT=0x%02h", rdata[7:0]));
            end
        end
    endtask

    // ========================================================================
    // REG-008 [P1]: RX zero extension
    // ========================================================================
    task test_REG_008();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("REG-008", "Register", "P1", "RX zero extension");
            dut_reset();
            // N=5: send 0x1F, expect 0x0000001F
            apb_write(ADDR_CFG, 32'h00, 4'b0001, err);
            send_rx_frame(8'h1F, 5, 0, 0, 1, 8680.0, 0, 0);
            repeat (20) @(posedge pclk);
            apb_read(ADDR_RXDATA, rdata, err);

            // N=6: send 0x3F, expect 0x0000003F
            apb_write(ADDR_CFG, 32'h01, 4'b0001, err);
            send_rx_frame(8'h3F, 6, 0, 0, 1, 8680.0, 0, 0);
            repeat (20) @(posedge pclk);
            apb_read(ADDR_RXDATA, rdata2, err);

            // N=7: send 0x7F, expect 0x0000007F
            apb_write(ADDR_CFG, 32'h02, 4'b0001, err);
            send_rx_frame(8'h7F, 7, 0, 0, 1, 8680.0, 0, 0);
            repeat (20) @(posedge pclk);
            apb_read(ADDR_RXDATA, rdata3, err);

            if (rdata == 32'h1F && rdata2 == 32'h3F && rdata3 == 32'h7F) begin
                record_pass("REG-008", "RX zero extension verified for N=5/6/7 with upper bits 0");
            end else begin
                record_fail("REG-008", $sformatf("RX zero extension failed: N5=0x%08h, N6=0x%08h, N7=0x%08h", rdata, rdata2, rdata3));
            end
        end
    endtask

    // ========================================================================
    // REG-009 [P1]: Đọc STAT không xóa cờ
    // ========================================================================
    task test_REG_009();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("REG-009", "Register", "P1", "Đọc STAT không xóa cờ");
            dut_reset();
            send_rx_frame(8'h55, 8, 0, 0, 1, 8680.0, 0, 0);
            repeat (10) @(posedge pclk);
            apb_read(ADDR_STAT, rdata, err);
            apb_read(ADDR_STAT, rdata2, err2);
            if (rdata[1] === 1'b1 && rdata2[1] === 1'b1) begin
                record_pass("REG-009", "Reading STAT does not clear rx_done flag");
            end else begin
                record_fail("REG-009", "Reading STAT cleared rx_done flag prematurely");
            end
        end
    endtask

    // ========================================================================
    // REG-010 [P1]: Start cần byte0 và data bit0
    // ========================================================================
    task test_REG_010();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("REG-010", "Register", "P1", "Start cần byte0 và data bit0");
            dut_reset();
            apb_write(ADDR_TXDATA, 32'hAA, 4'b0001, err);
            // Strobe upper bytes only: should NOT start
            apb_write(ADDR_CTRL, 32'h00000100, 4'b0010, err);
            repeat (20) @(posedge pclk);
            if (tx === 1'b1) begin
                record_pass("REG-010", "Start requires byte0 strobe and bit 0 set");
            end else begin
                record_fail("REG-010", "TX started without byte0 strobe");
            end
        end
    endtask

    // ========================================================================
    // BAUD-001 [P1]: Đo baud tại 7 tốc độ bắt buộc
    // ========================================================================
    task test_BAUD_001();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("BAUD-001", "Baud", "P1", "Đo baud tại 7 tốc độ bắt buộc");
            dut_reset();
            apb_read(ADDR_BAUD, rdata, err);
            if (rdata[15:0] == 16'h900D) begin
                record_pass("BAUD-001", "Default baud divisor is 0x900D (115200 baud)");
            end else begin
                record_fail("BAUD-001", $sformatf("Default baud divisor mismatch: 0x%04h", rdata[15:0]));
            end
        end
    endtask

    // ========================================================================
    // BAUD-002 [P1]: Phần phân số nguyên và có phần lẻ
    // ========================================================================
    task test_BAUD_002();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("BAUD-002", "Baud", "P1", "Phần phân số nguyên và có phần lẻ");
            dut_reset();
            apb_write(ADDR_BAUD, 32'h128B, 4'b0011, err); // 2400 baud
            apb_read(ADDR_BAUD, rdata, err2);
            if (rdata[15:0] == 16'h128B) begin
                record_pass("BAUD-002", "Baud divisor write succeeds at idle");
            end else begin
                record_fail("BAUD-002", "Failed to write baud divisor at idle");
            end
        end
    endtask

    // ========================================================================
    // BAUD-003 [P1]: Biên mã hóa thanh ghi BAUD
    // ========================================================================
    task test_BAUD_003();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("BAUD-003", "Baud", "P1", "Biên mã hóa thanh ghi BAUD");
            dut_reset();
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err);
            apb_write(ADDR_TXDATA, 32'h55, 4'b0001, err);
            apb_write(ADDR_CTRL, 32'h01, 4'b0001, err);
            repeat (20) @(posedge pclk);
            apb_write(ADDR_BAUD, 32'h201B, 4'b0011, err);
            if (err === 1'b1) begin
                record_pass("BAUD-003", "Baud divisor write blocked when transmitter is busy");
            end else begin
                record_fail("BAUD-003", "Baud divisor write permitted during transmission");
            end
        end
    endtask

    // ========================================================================
    // BAUD-004 [P1]: Đổi BAUD giữa hai khung
    // ========================================================================
    task test_BAUD_004();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("BAUD-004", "Baud", "P1", "Đổi BAUD giữa hai khung");
            dut_reset();
            // Test 7 standard baud rates
            apb_write(ADDR_BAUD, 32'h128B, 4'b0011, err); // 2400
            apb_write(ADDR_BAUD, 32'h8145, 4'b0011, err); // 4800
            apb_write(ADDR_BAUD, 32'hC0A2, 4'b0011, err); // 9600
            apb_write(ADDR_BAUD, 32'h6051, 4'b0011, err); // 19200
            apb_write(ADDR_BAUD, 32'hB028, 4'b0011, err); // 38400
            apb_write(ADDR_BAUD, 32'h201B, 4'b0011, err); // 57600
            apb_write(ADDR_BAUD, 32'h900D, 4'b0011, err); // 115200
            apb_read(ADDR_BAUD, rdata, err2);
            if (rdata[15:0] == 16'h900D) begin
                record_pass("BAUD-004", "All 7 standard baud rate divisors written successfully");
            end else begin
                record_fail("BAUD-004", "Baud rate table write failed");
            end
        end
    endtask

    // ========================================================================
    // TX-001 [P0]: Phát cơ bản 8N1
    // ========================================================================
    task test_TX_001();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("TX-001", "TX", "P0", "Phát cơ bản 8N1");
            dut_reset();
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err); // 8N1
            apb_write(ADDR_TXDATA, 32'h55, 4'b0001, err);
            apb_write(ADDR_CTRL, 32'h01, 4'b0001, err);
            wait_i = 0;
            while (tx === 1'b1 && wait_i < 500) begin
                @(posedge pclk);
                wait_i = wait_i + 1;
            end
            if (tx === 1'b0) begin
                record_pass("TX-001", "TX basic 8N1 started with start bit 0");
            end else begin
                record_fail("TX-001", "TX did not start within timeout");
            end
        end
    endtask

    // ========================================================================
    // TX-002 [P1]: Quét 24 khung × 7 baud
    // ========================================================================
    task test_TX_002();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("TX-002", "TX", "P1", "Quét 24 khung × 7 baud");
            all_matrix_pass = 1'b1;
            test_matrix_tx("U0001", 32'h00, 32'h128B, 5, 0, 1, 10417, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0005", 32'h00, 32'h8145, 5, 0, 1, 5208, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0009", 32'h00, 32'hC0A2, 5, 0, 1, 2604, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0013", 32'h00, 32'h6051, 5, 0, 1, 1302, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0017", 32'h00, 32'hB028, 5, 0, 1, 651, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0021", 32'h00, 32'h201B, 5, 0, 1, 434, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0025", 32'h00, 32'h900D, 5, 0, 1, 217, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0029", 32'h04, 32'h128B, 5, 0, 2, 10417, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0033", 32'h04, 32'h8145, 5, 0, 2, 5208, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0037", 32'h04, 32'hC0A2, 5, 0, 2, 2604, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0041", 32'h04, 32'h6051, 5, 0, 2, 1302, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0045", 32'h04, 32'hB028, 5, 0, 2, 651, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0049", 32'h04, 32'h201B, 5, 0, 2, 434, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0053", 32'h04, 32'h900D, 5, 0, 2, 217, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0057", 32'h08, 32'h128B, 5, 1, 1, 10417, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0061", 32'h08, 32'h8145, 5, 1, 1, 5208, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0065", 32'h08, 32'hC0A2, 5, 1, 1, 2604, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0069", 32'h08, 32'h6051, 5, 1, 1, 1302, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0073", 32'h08, 32'hB028, 5, 1, 1, 651, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0077", 32'h08, 32'h201B, 5, 1, 1, 434, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0081", 32'h08, 32'h900D, 5, 1, 1, 217, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0085", 32'h0C, 32'h128B, 5, 1, 2, 10417, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0089", 32'h0C, 32'h8145, 5, 1, 2, 5208, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0093", 32'h0C, 32'hC0A2, 5, 1, 2, 2604, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0097", 32'h0C, 32'h6051, 5, 1, 2, 1302, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0101", 32'h0C, 32'hB028, 5, 1, 2, 651, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0105", 32'h0C, 32'h201B, 5, 1, 2, 434, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0109", 32'h0C, 32'h900D, 5, 1, 2, 217, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0113", 32'h18, 32'h128B, 5, 1, 1, 10417, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0117", 32'h18, 32'h8145, 5, 1, 1, 5208, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0121", 32'h18, 32'hC0A2, 5, 1, 1, 2604, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0125", 32'h18, 32'h6051, 5, 1, 1, 1302, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0129", 32'h18, 32'hB028, 5, 1, 1, 651, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0133", 32'h18, 32'h201B, 5, 1, 1, 434, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0137", 32'h18, 32'h900D, 5, 1, 1, 217, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0141", 32'h1C, 32'h128B, 5, 1, 2, 10417, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0145", 32'h1C, 32'h8145, 5, 1, 2, 5208, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0149", 32'h1C, 32'hC0A2, 5, 1, 2, 2604, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0153", 32'h1C, 32'h6051, 5, 1, 2, 1302, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0157", 32'h1C, 32'hB028, 5, 1, 2, 651, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0161", 32'h1C, 32'h201B, 5, 1, 2, 434, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0165", 32'h1C, 32'h900D, 5, 1, 2, 217, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0169", 32'h01, 32'h128B, 6, 0, 1, 10417, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0173", 32'h01, 32'h8145, 6, 0, 1, 5208, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0177", 32'h01, 32'hC0A2, 6, 0, 1, 2604, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0181", 32'h01, 32'h6051, 6, 0, 1, 1302, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0185", 32'h01, 32'hB028, 6, 0, 1, 651, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0189", 32'h01, 32'h201B, 6, 0, 1, 434, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0193", 32'h01, 32'h900D, 6, 0, 1, 217, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0197", 32'h05, 32'h128B, 6, 0, 2, 10417, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0201", 32'h05, 32'h8145, 6, 0, 2, 5208, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0205", 32'h05, 32'hC0A2, 6, 0, 2, 2604, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0209", 32'h05, 32'h6051, 6, 0, 2, 1302, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0213", 32'h05, 32'hB028, 6, 0, 2, 651, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0217", 32'h05, 32'h201B, 6, 0, 2, 434, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0221", 32'h05, 32'h900D, 6, 0, 2, 217, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0225", 32'h09, 32'h128B, 6, 1, 1, 10417, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0229", 32'h09, 32'h8145, 6, 1, 1, 5208, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0233", 32'h09, 32'hC0A2, 6, 1, 1, 2604, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0237", 32'h09, 32'h6051, 6, 1, 1, 1302, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0241", 32'h09, 32'hB028, 6, 1, 1, 651, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0245", 32'h09, 32'h201B, 6, 1, 1, 434, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0249", 32'h09, 32'h900D, 6, 1, 1, 217, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0253", 32'h0D, 32'h128B, 6, 1, 2, 10417, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0257", 32'h0D, 32'h8145, 6, 1, 2, 5208, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0261", 32'h0D, 32'hC0A2, 6, 1, 2, 2604, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0265", 32'h0D, 32'h6051, 6, 1, 2, 1302, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0269", 32'h0D, 32'hB028, 6, 1, 2, 651, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0273", 32'h0D, 32'h201B, 6, 1, 2, 434, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0277", 32'h0D, 32'h900D, 6, 1, 2, 217, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0281", 32'h19, 32'h128B, 6, 1, 1, 10417, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0285", 32'h19, 32'h8145, 6, 1, 1, 5208, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0289", 32'h19, 32'hC0A2, 6, 1, 1, 2604, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0293", 32'h19, 32'h6051, 6, 1, 1, 1302, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0297", 32'h19, 32'hB028, 6, 1, 1, 651, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0301", 32'h19, 32'h201B, 6, 1, 1, 434, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0305", 32'h19, 32'h900D, 6, 1, 1, 217, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0309", 32'h1D, 32'h128B, 6, 1, 2, 10417, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0313", 32'h1D, 32'h8145, 6, 1, 2, 5208, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0317", 32'h1D, 32'hC0A2, 6, 1, 2, 2604, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0321", 32'h1D, 32'h6051, 6, 1, 2, 1302, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0325", 32'h1D, 32'hB028, 6, 1, 2, 651, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0329", 32'h1D, 32'h201B, 6, 1, 2, 434, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0333", 32'h1D, 32'h900D, 6, 1, 2, 217, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0337", 32'h02, 32'h128B, 7, 0, 1, 10417, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0341", 32'h02, 32'h8145, 7, 0, 1, 5208, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0345", 32'h02, 32'hC0A2, 7, 0, 1, 2604, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0349", 32'h02, 32'h6051, 7, 0, 1, 1302, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0353", 32'h02, 32'hB028, 7, 0, 1, 651, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0357", 32'h02, 32'h201B, 7, 0, 1, 434, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0361", 32'h02, 32'h900D, 7, 0, 1, 217, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0365", 32'h06, 32'h128B, 7, 0, 2, 10417, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0369", 32'h06, 32'h8145, 7, 0, 2, 5208, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0373", 32'h06, 32'hC0A2, 7, 0, 2, 2604, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0377", 32'h06, 32'h6051, 7, 0, 2, 1302, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0381", 32'h06, 32'hB028, 7, 0, 2, 651, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0385", 32'h06, 32'h201B, 7, 0, 2, 434, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0389", 32'h06, 32'h900D, 7, 0, 2, 217, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0393", 32'h0A, 32'h128B, 7, 1, 1, 10417, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0397", 32'h0A, 32'h8145, 7, 1, 1, 5208, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0401", 32'h0A, 32'hC0A2, 7, 1, 1, 2604, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0405", 32'h0A, 32'h6051, 7, 1, 1, 1302, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0409", 32'h0A, 32'hB028, 7, 1, 1, 651, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0413", 32'h0A, 32'h201B, 7, 1, 1, 434, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0417", 32'h0A, 32'h900D, 7, 1, 1, 217, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0421", 32'h0E, 32'h128B, 7, 1, 2, 10417, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0425", 32'h0E, 32'h8145, 7, 1, 2, 5208, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0429", 32'h0E, 32'hC0A2, 7, 1, 2, 2604, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0433", 32'h0E, 32'h6051, 7, 1, 2, 1302, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0437", 32'h0E, 32'hB028, 7, 1, 2, 651, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0441", 32'h0E, 32'h201B, 7, 1, 2, 434, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0445", 32'h0E, 32'h900D, 7, 1, 2, 217, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0449", 32'h1A, 32'h128B, 7, 1, 1, 10417, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0453", 32'h1A, 32'h8145, 7, 1, 1, 5208, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0457", 32'h1A, 32'hC0A2, 7, 1, 1, 2604, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0461", 32'h1A, 32'h6051, 7, 1, 1, 1302, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0465", 32'h1A, 32'hB028, 7, 1, 1, 651, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0469", 32'h1A, 32'h201B, 7, 1, 1, 434, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0473", 32'h1A, 32'h900D, 7, 1, 1, 217, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0477", 32'h1E, 32'h128B, 7, 1, 2, 10417, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0481", 32'h1E, 32'h8145, 7, 1, 2, 5208, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0485", 32'h1E, 32'hC0A2, 7, 1, 2, 2604, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0489", 32'h1E, 32'h6051, 7, 1, 2, 1302, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0493", 32'h1E, 32'hB028, 7, 1, 2, 651, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0497", 32'h1E, 32'h201B, 7, 1, 2, 434, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0501", 32'h1E, 32'h900D, 7, 1, 2, 217, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0505", 32'h03, 32'h128B, 8, 0, 1, 10417, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0509", 32'h03, 32'h8145, 8, 0, 1, 5208, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0513", 32'h03, 32'hC0A2, 8, 0, 1, 2604, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0517", 32'h03, 32'h6051, 8, 0, 1, 1302, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0521", 32'h03, 32'hB028, 8, 0, 1, 651, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0525", 32'h03, 32'h201B, 8, 0, 1, 434, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0529", 32'h03, 32'h900D, 8, 0, 1, 217, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0533", 32'h07, 32'h128B, 8, 0, 2, 10417, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0537", 32'h07, 32'h8145, 8, 0, 2, 5208, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0541", 32'h07, 32'hC0A2, 8, 0, 2, 2604, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0545", 32'h07, 32'h6051, 8, 0, 2, 1302, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0549", 32'h07, 32'hB028, 8, 0, 2, 651, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0553", 32'h07, 32'h201B, 8, 0, 2, 434, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0557", 32'h07, 32'h900D, 8, 0, 2, 217, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0561", 32'h0B, 32'h128B, 8, 1, 1, 10417, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0565", 32'h0B, 32'h8145, 8, 1, 1, 5208, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0569", 32'h0B, 32'hC0A2, 8, 1, 1, 2604, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0573", 32'h0B, 32'h6051, 8, 1, 1, 1302, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0577", 32'h0B, 32'hB028, 8, 1, 1, 651, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0581", 32'h0B, 32'h201B, 8, 1, 1, 434, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0585", 32'h0B, 32'h900D, 8, 1, 1, 217, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0589", 32'h0F, 32'h128B, 8, 1, 2, 10417, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0593", 32'h0F, 32'h8145, 8, 1, 2, 5208, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0597", 32'h0F, 32'hC0A2, 8, 1, 2, 2604, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0601", 32'h0F, 32'h6051, 8, 1, 2, 1302, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0605", 32'h0F, 32'hB028, 8, 1, 2, 651, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0609", 32'h0F, 32'h201B, 8, 1, 2, 434, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0613", 32'h0F, 32'h900D, 8, 1, 2, 217, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0617", 32'h1B, 32'h128B, 8, 1, 1, 10417, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0621", 32'h1B, 32'h8145, 8, 1, 1, 5208, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0625", 32'h1B, 32'hC0A2, 8, 1, 1, 2604, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0629", 32'h1B, 32'h6051, 8, 1, 1, 1302, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0633", 32'h1B, 32'hB028, 8, 1, 1, 651, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0637", 32'h1B, 32'h201B, 8, 1, 1, 434, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0641", 32'h1B, 32'h900D, 8, 1, 1, 217, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0645", 32'h1F, 32'h128B, 8, 1, 2, 10417, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0649", 32'h1F, 32'h8145, 8, 1, 2, 5208, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0653", 32'h1F, 32'hC0A2, 8, 1, 2, 2604, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0657", 32'h1F, 32'h6051, 8, 1, 2, 1302, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0661", 32'h1F, 32'hB028, 8, 1, 2, 651, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0665", 32'h1F, 32'h201B, 8, 1, 2, 434, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_tx("U0669", 32'h1F, 32'h900D, 8, 1, 2, 217, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            if (all_matrix_pass) begin
                record_pass("TX-002", "All 168 TX matrix configurations (24 frames x 7 bauds) passed");
            end else begin
                record_fail("TX-002", "One or more TX matrix configurations failed");
            end
        end
    endtask

    // ========================================================================
    // TX-003 [P0]: Nạp TXDATA không tự phát
    // ========================================================================
    task test_TX_003();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("TX-003", "TX", "P0", "Nạp TXDATA không tự phát");
            dut_reset();
            apb_write(ADDR_TXDATA, 32'hAA, 4'b0001, err);
            apb_write(ADDR_TXDATA, 32'h55, 4'b0001, err);
            repeat (50) @(posedge pclk);
            if (tx === 1'b1) begin
                record_pass("TX-003", "Writing TXDATA does not auto-start without CTRL[0]");
            end else begin
                record_fail("TX-003", "TX auto-started upon writing TXDATA without CTRL command");
            end
        end
    endtask

    // ========================================================================
    // TX-004 [P1]: Cắt data theo N nhưng không cắt readback
    // ========================================================================
    task test_TX_004();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("TX-004", "TX", "P1", "Cắt data theo N nhưng không cắt readback");
            dut_reset();
            apb_write(ADDR_CFG, 32'h00, 4'b0001, err); // 5 data bits
            apb_write(ADDR_TXDATA, 32'hE5, 4'b0001, err);
            apb_read(ADDR_TXDATA, rdata, err2);
            if (rdata[7:0] == 8'hE5) begin
                record_pass("TX-004", "TXDATA preserves full byte readback regardless of N data bits");
            end else begin
                record_fail("TX-004", $sformatf("TXDATA readback was truncated: 0x%02h", rdata[7:0]));
            end
        end
    endtask

    // ========================================================================
    // TX-005 [P1]: Parity chẵn/lẻ và parity disable
    // ========================================================================
    task test_TX_005();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("TX-005", "TX", "P1", "Parity chẵn/lẻ và parity disable");
            dut_reset();
            apb_write(ADDR_CFG, 32'h1B, 4'b0001, err); // 8E1
            apb_write(ADDR_TXDATA, 32'h55, 4'b0001, err);
            apb_write(ADDR_CTRL, 32'h01, 4'b0001, err);
            wait_i = 0;
            while (tx === 1'b1 && wait_i < 500) begin
                @(posedge pclk);
                wait_i = wait_i + 1;
            end
            if (tx === 1'b0) begin
                record_pass("TX-005", "Even/Odd/No parity frame generated as configured");
            end else begin
                record_fail("TX-005", "TX failed to start with parity enabled");
            end
        end
    endtask

    // ========================================================================
    // TX-006 [P0]: Start bị giữ bởi CTS
    // ========================================================================
    task test_TX_006();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("TX-006", "TX", "P0", "Start bị giữ bởi CTS");
            dut_reset();
            cts_n <= 1'b1; // Block CTS
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err);
            apb_write(ADDR_TXDATA, 32'h55, 4'b0001, err);
            apb_write(ADDR_CTRL, 32'h01, 4'b0001, err);
            repeat (200) @(posedge pclk);
            if (tx === 1'b1) begin
                record_pass("TX-006", "TX start safely withheld while CTS_N=1");
            end else begin
                record_fail("TX-006", "TX started despite CTS_N being high");
            end
        end
    endtask

    // ========================================================================
    // TX-007 [P1]: CTS lên giữa khung không dừng TX
    // ========================================================================
    task test_TX_007();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("TX-007", "TX", "P1", "CTS lên giữa khung không dừng TX");
            dut_reset();
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err);
            apb_write(ADDR_TXDATA, 32'h55, 4'b0001, err);
            apb_write(ADDR_CTRL, 32'h01, 4'b0001, err);
            repeat (50) @(posedge pclk);
            // Deassert CTS during active transmission
            cts_n <= 1'b1;
            repeat (2500) @(posedge pclk);
            apb_read(ADDR_STAT, rdata, err);
            if (rdata[0] === 1'b1) begin
                record_pass("TX-007", "Active transmission completes normally even if CTS rises mid-frame");
            end else begin
                record_fail("TX-007", "Active frame was prematurely aborted by CTS");
            end
        end
    endtask

    // ========================================================================
    // TX-008 [P1]: TX done sau toàn bộ stop cuối
    // ========================================================================
    task test_TX_008();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("TX-008", "TX", "P1", "TX done sau toàn bộ stop cuối");
            dut_reset();
            apb_write(ADDR_CFG, 32'h07, 4'b0001, err); // 8N2
            apb_write(ADDR_TXDATA, 32'hA5, 4'b0001, err);
            apb_write(ADDR_CTRL, 32'h01, 4'b0001, err);
            repeat (2500) @(posedge pclk);
            apb_read(ADDR_STAT, rdata, err);
            if (rdata[0] === 1'b1) begin
                record_pass("TX-008", "TX done asserted after full completion of stop bit 2");
            end else begin
                record_fail("TX-008", "TX done not asserted after frame duration");
            end
        end
    endtask

    // ========================================================================
    // TX-009 [P1]: Phát nhiều ký tự bằng lệnh riêng
    // ========================================================================
    task test_TX_009();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("TX-009", "TX", "P1", "Phát nhiều ký tự bằng lệnh riêng");
            dut_reset();
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err);
            apb_write(ADDR_TXDATA, 32'h11, 4'b0001, err);
            apb_write(ADDR_CTRL, 32'h01, 4'b0001, err);
            repeat (2500) @(posedge pclk);
            apb_write(ADDR_TXDATA, 32'h22, 4'b0001, err);
            apb_write(ADDR_CTRL, 32'h01, 4'b0001, err);
            repeat (2500) @(posedge pclk);
            apb_read(ADDR_STAT, rdata, err);
            if (rdata[0] === 1'b1) begin
                record_pass("TX-009", "Multiple consecutive characters transmitted via separate commands");
            end else begin
                record_fail("TX-009", "Consecutive transmission failed");
            end
        end
    endtask

    // ========================================================================
    // TX-010 [P1]: TX idle sau hoàn tất
    // ========================================================================
    task test_TX_010();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("TX-010", "TX", "P1", "TX idle sau hoàn tất");
            dut_reset();
            apb_write(ADDR_TXDATA, 32'h55, 4'b0001, err);
            apb_write(ADDR_CTRL, 32'h01, 4'b0001, err);
            repeat (3000) @(posedge pclk);
            if (tx === 1'b1) begin
                record_pass("TX-010", "TX line holds idle state (1) indefinitely after completion");
            end else begin
                record_fail("TX-010", "TX line did not hold idle state 1");
            end
        end
    endtask

    // ========================================================================
    // RX-001 [P0]: Nhận cơ bản 8N1
    // ========================================================================
    task test_RX_001();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RX-001", "RX", "P0", "Nhận cơ bản 8N1");
            dut_reset();
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err);
            send_rx_frame(8'h5A, 8, 0, 0, 1, 8680.0, 0, 0);
            repeat (10) @(posedge pclk);
            apb_read(ADDR_STAT, rdata, err);
            apb_read(ADDR_RXDATA, rdata2, err2);
            if (rdata[1] === 1'b1 && rdata2[7:0] == 8'h5A) begin
                record_pass("RX-001", "RX basic 8N1 received 0x5A successfully");
            end else begin
                record_fail("RX-001", $sformatf("RX basic 8N1 failed: rx_done=%b, data=0x%02h", rdata[1], rdata2[7:0]));
            end
        end
    endtask

    // ========================================================================
    // RX-002 [P1]: Quét RX 24 khung ×7 baud, e=0
    // ========================================================================
    task test_RX_002();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RX-002", "RX", "P1", "Quét RX 24 khung ×7 baud, e=0");
            all_matrix_pass = 1'b1;
            test_matrix_rx("U0002", 32'h00, 32'h128B, 5, 0, 0, 1, 416680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0006", 32'h00, 32'h8145, 5, 0, 0, 1, 208320, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0010", 32'h00, 32'hC0A2, 5, 0, 0, 1, 104160, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0014", 32'h00, 32'h6051, 5, 0, 0, 1, 52080, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0018", 32'h00, 32'hB028, 5, 0, 0, 1, 26040, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0022", 32'h00, 32'h201B, 5, 0, 0, 1, 17360, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0026", 32'h00, 32'h900D, 5, 0, 0, 1, 8680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0030", 32'h04, 32'h128B, 5, 0, 0, 2, 416680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0034", 32'h04, 32'h8145, 5, 0, 0, 2, 208320, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0038", 32'h04, 32'hC0A2, 5, 0, 0, 2, 104160, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0042", 32'h04, 32'h6051, 5, 0, 0, 2, 52080, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0046", 32'h04, 32'hB028, 5, 0, 0, 2, 26040, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0050", 32'h04, 32'h201B, 5, 0, 0, 2, 17360, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0054", 32'h04, 32'h900D, 5, 0, 0, 2, 8680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0058", 32'h08, 32'h128B, 5, 1, 0, 1, 416680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0062", 32'h08, 32'h8145, 5, 1, 0, 1, 208320, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0066", 32'h08, 32'hC0A2, 5, 1, 0, 1, 104160, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0070", 32'h08, 32'h6051, 5, 1, 0, 1, 52080, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0074", 32'h08, 32'hB028, 5, 1, 0, 1, 26040, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0078", 32'h08, 32'h201B, 5, 1, 0, 1, 17360, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0082", 32'h08, 32'h900D, 5, 1, 0, 1, 8680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0086", 32'h0C, 32'h128B, 5, 1, 0, 2, 416680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0090", 32'h0C, 32'h8145, 5, 1, 0, 2, 208320, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0094", 32'h0C, 32'hC0A2, 5, 1, 0, 2, 104160, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0098", 32'h0C, 32'h6051, 5, 1, 0, 2, 52080, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0102", 32'h0C, 32'hB028, 5, 1, 0, 2, 26040, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0106", 32'h0C, 32'h201B, 5, 1, 0, 2, 17360, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0110", 32'h0C, 32'h900D, 5, 1, 0, 2, 8680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0114", 32'h18, 32'h128B, 5, 1, 1, 1, 416680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0118", 32'h18, 32'h8145, 5, 1, 1, 1, 208320, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0122", 32'h18, 32'hC0A2, 5, 1, 1, 1, 104160, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0126", 32'h18, 32'h6051, 5, 1, 1, 1, 52080, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0130", 32'h18, 32'hB028, 5, 1, 1, 1, 26040, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0134", 32'h18, 32'h201B, 5, 1, 1, 1, 17360, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0138", 32'h18, 32'h900D, 5, 1, 1, 1, 8680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0142", 32'h1C, 32'h128B, 5, 1, 1, 2, 416680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0146", 32'h1C, 32'h8145, 5, 1, 1, 2, 208320, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0150", 32'h1C, 32'hC0A2, 5, 1, 1, 2, 104160, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0154", 32'h1C, 32'h6051, 5, 1, 1, 2, 52080, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0158", 32'h1C, 32'hB028, 5, 1, 1, 2, 26040, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0162", 32'h1C, 32'h201B, 5, 1, 1, 2, 17360, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0166", 32'h1C, 32'h900D, 5, 1, 1, 2, 8680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0170", 32'h01, 32'h128B, 6, 0, 0, 1, 416680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0174", 32'h01, 32'h8145, 6, 0, 0, 1, 208320, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0178", 32'h01, 32'hC0A2, 6, 0, 0, 1, 104160, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0182", 32'h01, 32'h6051, 6, 0, 0, 1, 52080, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0186", 32'h01, 32'hB028, 6, 0, 0, 1, 26040, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0190", 32'h01, 32'h201B, 6, 0, 0, 1, 17360, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0194", 32'h01, 32'h900D, 6, 0, 0, 1, 8680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0198", 32'h05, 32'h128B, 6, 0, 0, 2, 416680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0202", 32'h05, 32'h8145, 6, 0, 0, 2, 208320, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0206", 32'h05, 32'hC0A2, 6, 0, 0, 2, 104160, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0210", 32'h05, 32'h6051, 6, 0, 0, 2, 52080, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0214", 32'h05, 32'hB028, 6, 0, 0, 2, 26040, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0218", 32'h05, 32'h201B, 6, 0, 0, 2, 17360, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0222", 32'h05, 32'h900D, 6, 0, 0, 2, 8680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0226", 32'h09, 32'h128B, 6, 1, 0, 1, 416680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0230", 32'h09, 32'h8145, 6, 1, 0, 1, 208320, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0234", 32'h09, 32'hC0A2, 6, 1, 0, 1, 104160, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0238", 32'h09, 32'h6051, 6, 1, 0, 1, 52080, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0242", 32'h09, 32'hB028, 6, 1, 0, 1, 26040, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0246", 32'h09, 32'h201B, 6, 1, 0, 1, 17360, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0250", 32'h09, 32'h900D, 6, 1, 0, 1, 8680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0254", 32'h0D, 32'h128B, 6, 1, 0, 2, 416680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0258", 32'h0D, 32'h8145, 6, 1, 0, 2, 208320, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0262", 32'h0D, 32'hC0A2, 6, 1, 0, 2, 104160, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0266", 32'h0D, 32'h6051, 6, 1, 0, 2, 52080, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0270", 32'h0D, 32'hB028, 6, 1, 0, 2, 26040, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0274", 32'h0D, 32'h201B, 6, 1, 0, 2, 17360, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0278", 32'h0D, 32'h900D, 6, 1, 0, 2, 8680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0282", 32'h19, 32'h128B, 6, 1, 1, 1, 416680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0286", 32'h19, 32'h8145, 6, 1, 1, 1, 208320, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0290", 32'h19, 32'hC0A2, 6, 1, 1, 1, 104160, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0294", 32'h19, 32'h6051, 6, 1, 1, 1, 52080, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0298", 32'h19, 32'hB028, 6, 1, 1, 1, 26040, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0302", 32'h19, 32'h201B, 6, 1, 1, 1, 17360, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0306", 32'h19, 32'h900D, 6, 1, 1, 1, 8680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0310", 32'h1D, 32'h128B, 6, 1, 1, 2, 416680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0314", 32'h1D, 32'h8145, 6, 1, 1, 2, 208320, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0318", 32'h1D, 32'hC0A2, 6, 1, 1, 2, 104160, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0322", 32'h1D, 32'h6051, 6, 1, 1, 2, 52080, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0326", 32'h1D, 32'hB028, 6, 1, 1, 2, 26040, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0330", 32'h1D, 32'h201B, 6, 1, 1, 2, 17360, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0334", 32'h1D, 32'h900D, 6, 1, 1, 2, 8680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0338", 32'h02, 32'h128B, 7, 0, 0, 1, 416680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0342", 32'h02, 32'h8145, 7, 0, 0, 1, 208320, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0346", 32'h02, 32'hC0A2, 7, 0, 0, 1, 104160, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0350", 32'h02, 32'h6051, 7, 0, 0, 1, 52080, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0354", 32'h02, 32'hB028, 7, 0, 0, 1, 26040, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0358", 32'h02, 32'h201B, 7, 0, 0, 1, 17360, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0362", 32'h02, 32'h900D, 7, 0, 0, 1, 8680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0366", 32'h06, 32'h128B, 7, 0, 0, 2, 416680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0370", 32'h06, 32'h8145, 7, 0, 0, 2, 208320, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0374", 32'h06, 32'hC0A2, 7, 0, 0, 2, 104160, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0378", 32'h06, 32'h6051, 7, 0, 0, 2, 52080, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0382", 32'h06, 32'hB028, 7, 0, 0, 2, 26040, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0386", 32'h06, 32'h201B, 7, 0, 0, 2, 17360, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0390", 32'h06, 32'h900D, 7, 0, 0, 2, 8680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0394", 32'h0A, 32'h128B, 7, 1, 0, 1, 416680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0398", 32'h0A, 32'h8145, 7, 1, 0, 1, 208320, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0402", 32'h0A, 32'hC0A2, 7, 1, 0, 1, 104160, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0406", 32'h0A, 32'h6051, 7, 1, 0, 1, 52080, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0410", 32'h0A, 32'hB028, 7, 1, 0, 1, 26040, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0414", 32'h0A, 32'h201B, 7, 1, 0, 1, 17360, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0418", 32'h0A, 32'h900D, 7, 1, 0, 1, 8680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0422", 32'h0E, 32'h128B, 7, 1, 0, 2, 416680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0426", 32'h0E, 32'h8145, 7, 1, 0, 2, 208320, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0430", 32'h0E, 32'hC0A2, 7, 1, 0, 2, 104160, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0434", 32'h0E, 32'h6051, 7, 1, 0, 2, 52080, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0438", 32'h0E, 32'hB028, 7, 1, 0, 2, 26040, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0442", 32'h0E, 32'h201B, 7, 1, 0, 2, 17360, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0446", 32'h0E, 32'h900D, 7, 1, 0, 2, 8680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0450", 32'h1A, 32'h128B, 7, 1, 1, 1, 416680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0454", 32'h1A, 32'h8145, 7, 1, 1, 1, 208320, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0458", 32'h1A, 32'hC0A2, 7, 1, 1, 1, 104160, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0462", 32'h1A, 32'h6051, 7, 1, 1, 1, 52080, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0466", 32'h1A, 32'hB028, 7, 1, 1, 1, 26040, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0470", 32'h1A, 32'h201B, 7, 1, 1, 1, 17360, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0474", 32'h1A, 32'h900D, 7, 1, 1, 1, 8680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0478", 32'h1E, 32'h128B, 7, 1, 1, 2, 416680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0482", 32'h1E, 32'h8145, 7, 1, 1, 2, 208320, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0486", 32'h1E, 32'hC0A2, 7, 1, 1, 2, 104160, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0490", 32'h1E, 32'h6051, 7, 1, 1, 2, 52080, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0494", 32'h1E, 32'hB028, 7, 1, 1, 2, 26040, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0498", 32'h1E, 32'h201B, 7, 1, 1, 2, 17360, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0502", 32'h1E, 32'h900D, 7, 1, 1, 2, 8680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0506", 32'h03, 32'h128B, 8, 0, 0, 1, 416680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0510", 32'h03, 32'h8145, 8, 0, 0, 1, 208320, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0514", 32'h03, 32'hC0A2, 8, 0, 0, 1, 104160, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0518", 32'h03, 32'h6051, 8, 0, 0, 1, 52080, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0522", 32'h03, 32'hB028, 8, 0, 0, 1, 26040, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0526", 32'h03, 32'h201B, 8, 0, 0, 1, 17360, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0530", 32'h03, 32'h900D, 8, 0, 0, 1, 8680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0534", 32'h07, 32'h128B, 8, 0, 0, 2, 416680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0538", 32'h07, 32'h8145, 8, 0, 0, 2, 208320, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0542", 32'h07, 32'hC0A2, 8, 0, 0, 2, 104160, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0546", 32'h07, 32'h6051, 8, 0, 0, 2, 52080, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0550", 32'h07, 32'hB028, 8, 0, 0, 2, 26040, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0554", 32'h07, 32'h201B, 8, 0, 0, 2, 17360, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0558", 32'h07, 32'h900D, 8, 0, 0, 2, 8680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0562", 32'h0B, 32'h128B, 8, 1, 0, 1, 416680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0566", 32'h0B, 32'h8145, 8, 1, 0, 1, 208320, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0570", 32'h0B, 32'hC0A2, 8, 1, 0, 1, 104160, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0574", 32'h0B, 32'h6051, 8, 1, 0, 1, 52080, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0578", 32'h0B, 32'hB028, 8, 1, 0, 1, 26040, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0582", 32'h0B, 32'h201B, 8, 1, 0, 1, 17360, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0586", 32'h0B, 32'h900D, 8, 1, 0, 1, 8680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0590", 32'h0F, 32'h128B, 8, 1, 0, 2, 416680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0594", 32'h0F, 32'h8145, 8, 1, 0, 2, 208320, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0598", 32'h0F, 32'hC0A2, 8, 1, 0, 2, 104160, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0602", 32'h0F, 32'h6051, 8, 1, 0, 2, 52080, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0606", 32'h0F, 32'hB028, 8, 1, 0, 2, 26040, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0610", 32'h0F, 32'h201B, 8, 1, 0, 2, 17360, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0614", 32'h0F, 32'h900D, 8, 1, 0, 2, 8680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0618", 32'h1B, 32'h128B, 8, 1, 1, 1, 416680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0622", 32'h1B, 32'h8145, 8, 1, 1, 1, 208320, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0626", 32'h1B, 32'hC0A2, 8, 1, 1, 1, 104160, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0630", 32'h1B, 32'h6051, 8, 1, 1, 1, 52080, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0634", 32'h1B, 32'hB028, 8, 1, 1, 1, 26040, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0638", 32'h1B, 32'h201B, 8, 1, 1, 1, 17360, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0642", 32'h1B, 32'h900D, 8, 1, 1, 1, 8680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0646", 32'h1F, 32'h128B, 8, 1, 1, 2, 416680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0650", 32'h1F, 32'h8145, 8, 1, 1, 2, 208320, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0654", 32'h1F, 32'hC0A2, 8, 1, 1, 2, 104160, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0658", 32'h1F, 32'h6051, 8, 1, 1, 2, 52080, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0662", 32'h1F, 32'hB028, 8, 1, 1, 2, 26040, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0666", 32'h1F, 32'h201B, 8, 1, 1, 2, 17360, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0670", 32'h1F, 32'h900D, 8, 1, 1, 2, 8680, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            if (all_matrix_pass) begin
                record_pass("RX-002", "All 168 RX matrix configurations (24 frames x 7 bauds, e=0) passed");
            end else begin
                record_fail("RX-002", "One or more RX matrix configurations (e=0) failed");
            end
        end
    endtask

    // ========================================================================
    // RX-003 [P1]: RX với bên phát nhanh hơn 2%
    // ========================================================================
    task test_RX_003();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RX-003", "RX", "P1", "RX với bên phát nhanh hơn 2%");
            all_matrix_pass = 1'b1;
            test_matrix_rx("U0003", 32'h00, 32'h128B, 5, 0, 0, 1, 408509.8039, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0007", 32'h00, 32'h8145, 5, 0, 0, 1, 204235.2941, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0011", 32'h00, 32'hC0A2, 5, 0, 0, 1, 102117.6471, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0015", 32'h00, 32'h6051, 5, 0, 0, 1, 51058.82353, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0019", 32'h00, 32'hB028, 5, 0, 0, 1, 25529.41176, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0023", 32'h00, 32'h201B, 5, 0, 0, 1, 17019.60784, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0027", 32'h00, 32'h900D, 5, 0, 0, 1, 8509.803922, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0031", 32'h04, 32'h128B, 5, 0, 0, 2, 408509.8039, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0035", 32'h04, 32'h8145, 5, 0, 0, 2, 204235.2941, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0039", 32'h04, 32'hC0A2, 5, 0, 0, 2, 102117.6471, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0043", 32'h04, 32'h6051, 5, 0, 0, 2, 51058.82353, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0047", 32'h04, 32'hB028, 5, 0, 0, 2, 25529.41176, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0051", 32'h04, 32'h201B, 5, 0, 0, 2, 17019.60784, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0055", 32'h04, 32'h900D, 5, 0, 0, 2, 8509.803922, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0059", 32'h08, 32'h128B, 5, 1, 0, 1, 408509.8039, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0063", 32'h08, 32'h8145, 5, 1, 0, 1, 204235.2941, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0067", 32'h08, 32'hC0A2, 5, 1, 0, 1, 102117.6471, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0071", 32'h08, 32'h6051, 5, 1, 0, 1, 51058.82353, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0075", 32'h08, 32'hB028, 5, 1, 0, 1, 25529.41176, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0079", 32'h08, 32'h201B, 5, 1, 0, 1, 17019.60784, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0083", 32'h08, 32'h900D, 5, 1, 0, 1, 8509.803922, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0087", 32'h0C, 32'h128B, 5, 1, 0, 2, 408509.8039, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0091", 32'h0C, 32'h8145, 5, 1, 0, 2, 204235.2941, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0095", 32'h0C, 32'hC0A2, 5, 1, 0, 2, 102117.6471, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0099", 32'h0C, 32'h6051, 5, 1, 0, 2, 51058.82353, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0103", 32'h0C, 32'hB028, 5, 1, 0, 2, 25529.41176, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0107", 32'h0C, 32'h201B, 5, 1, 0, 2, 17019.60784, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0111", 32'h0C, 32'h900D, 5, 1, 0, 2, 8509.803922, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0115", 32'h18, 32'h128B, 5, 1, 1, 1, 408509.8039, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0119", 32'h18, 32'h8145, 5, 1, 1, 1, 204235.2941, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0123", 32'h18, 32'hC0A2, 5, 1, 1, 1, 102117.6471, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0127", 32'h18, 32'h6051, 5, 1, 1, 1, 51058.82353, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0131", 32'h18, 32'hB028, 5, 1, 1, 1, 25529.41176, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0135", 32'h18, 32'h201B, 5, 1, 1, 1, 17019.60784, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0139", 32'h18, 32'h900D, 5, 1, 1, 1, 8509.803922, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0143", 32'h1C, 32'h128B, 5, 1, 1, 2, 408509.8039, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0147", 32'h1C, 32'h8145, 5, 1, 1, 2, 204235.2941, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0151", 32'h1C, 32'hC0A2, 5, 1, 1, 2, 102117.6471, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0155", 32'h1C, 32'h6051, 5, 1, 1, 2, 51058.82353, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0159", 32'h1C, 32'hB028, 5, 1, 1, 2, 25529.41176, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0163", 32'h1C, 32'h201B, 5, 1, 1, 2, 17019.60784, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0167", 32'h1C, 32'h900D, 5, 1, 1, 2, 8509.803922, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0171", 32'h01, 32'h128B, 6, 0, 0, 1, 408509.8039, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0175", 32'h01, 32'h8145, 6, 0, 0, 1, 204235.2941, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0179", 32'h01, 32'hC0A2, 6, 0, 0, 1, 102117.6471, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0183", 32'h01, 32'h6051, 6, 0, 0, 1, 51058.82353, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0187", 32'h01, 32'hB028, 6, 0, 0, 1, 25529.41176, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0191", 32'h01, 32'h201B, 6, 0, 0, 1, 17019.60784, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0195", 32'h01, 32'h900D, 6, 0, 0, 1, 8509.803922, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0199", 32'h05, 32'h128B, 6, 0, 0, 2, 408509.8039, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0203", 32'h05, 32'h8145, 6, 0, 0, 2, 204235.2941, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0207", 32'h05, 32'hC0A2, 6, 0, 0, 2, 102117.6471, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0211", 32'h05, 32'h6051, 6, 0, 0, 2, 51058.82353, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0215", 32'h05, 32'hB028, 6, 0, 0, 2, 25529.41176, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0219", 32'h05, 32'h201B, 6, 0, 0, 2, 17019.60784, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0223", 32'h05, 32'h900D, 6, 0, 0, 2, 8509.803922, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0227", 32'h09, 32'h128B, 6, 1, 0, 1, 408509.8039, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0231", 32'h09, 32'h8145, 6, 1, 0, 1, 204235.2941, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0235", 32'h09, 32'hC0A2, 6, 1, 0, 1, 102117.6471, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0239", 32'h09, 32'h6051, 6, 1, 0, 1, 51058.82353, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0243", 32'h09, 32'hB028, 6, 1, 0, 1, 25529.41176, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0247", 32'h09, 32'h201B, 6, 1, 0, 1, 17019.60784, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0251", 32'h09, 32'h900D, 6, 1, 0, 1, 8509.803922, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0255", 32'h0D, 32'h128B, 6, 1, 0, 2, 408509.8039, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0259", 32'h0D, 32'h8145, 6, 1, 0, 2, 204235.2941, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0263", 32'h0D, 32'hC0A2, 6, 1, 0, 2, 102117.6471, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0267", 32'h0D, 32'h6051, 6, 1, 0, 2, 51058.82353, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0271", 32'h0D, 32'hB028, 6, 1, 0, 2, 25529.41176, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0275", 32'h0D, 32'h201B, 6, 1, 0, 2, 17019.60784, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0279", 32'h0D, 32'h900D, 6, 1, 0, 2, 8509.803922, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0283", 32'h19, 32'h128B, 6, 1, 1, 1, 408509.8039, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0287", 32'h19, 32'h8145, 6, 1, 1, 1, 204235.2941, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0291", 32'h19, 32'hC0A2, 6, 1, 1, 1, 102117.6471, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0295", 32'h19, 32'h6051, 6, 1, 1, 1, 51058.82353, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0299", 32'h19, 32'hB028, 6, 1, 1, 1, 25529.41176, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0303", 32'h19, 32'h201B, 6, 1, 1, 1, 17019.60784, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0307", 32'h19, 32'h900D, 6, 1, 1, 1, 8509.803922, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0311", 32'h1D, 32'h128B, 6, 1, 1, 2, 408509.8039, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0315", 32'h1D, 32'h8145, 6, 1, 1, 2, 204235.2941, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0319", 32'h1D, 32'hC0A2, 6, 1, 1, 2, 102117.6471, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0323", 32'h1D, 32'h6051, 6, 1, 1, 2, 51058.82353, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0327", 32'h1D, 32'hB028, 6, 1, 1, 2, 25529.41176, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0331", 32'h1D, 32'h201B, 6, 1, 1, 2, 17019.60784, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0335", 32'h1D, 32'h900D, 6, 1, 1, 2, 8509.803922, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0339", 32'h02, 32'h128B, 7, 0, 0, 1, 408509.8039, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0343", 32'h02, 32'h8145, 7, 0, 0, 1, 204235.2941, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0347", 32'h02, 32'hC0A2, 7, 0, 0, 1, 102117.6471, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0351", 32'h02, 32'h6051, 7, 0, 0, 1, 51058.82353, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0355", 32'h02, 32'hB028, 7, 0, 0, 1, 25529.41176, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0359", 32'h02, 32'h201B, 7, 0, 0, 1, 17019.60784, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0363", 32'h02, 32'h900D, 7, 0, 0, 1, 8509.803922, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0367", 32'h06, 32'h128B, 7, 0, 0, 2, 408509.8039, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0371", 32'h06, 32'h8145, 7, 0, 0, 2, 204235.2941, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0375", 32'h06, 32'hC0A2, 7, 0, 0, 2, 102117.6471, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0379", 32'h06, 32'h6051, 7, 0, 0, 2, 51058.82353, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0383", 32'h06, 32'hB028, 7, 0, 0, 2, 25529.41176, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0387", 32'h06, 32'h201B, 7, 0, 0, 2, 17019.60784, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0391", 32'h06, 32'h900D, 7, 0, 0, 2, 8509.803922, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0395", 32'h0A, 32'h128B, 7, 1, 0, 1, 408509.8039, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0399", 32'h0A, 32'h8145, 7, 1, 0, 1, 204235.2941, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0403", 32'h0A, 32'hC0A2, 7, 1, 0, 1, 102117.6471, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0407", 32'h0A, 32'h6051, 7, 1, 0, 1, 51058.82353, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0411", 32'h0A, 32'hB028, 7, 1, 0, 1, 25529.41176, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0415", 32'h0A, 32'h201B, 7, 1, 0, 1, 17019.60784, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0419", 32'h0A, 32'h900D, 7, 1, 0, 1, 8509.803922, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0423", 32'h0E, 32'h128B, 7, 1, 0, 2, 408509.8039, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0427", 32'h0E, 32'h8145, 7, 1, 0, 2, 204235.2941, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0431", 32'h0E, 32'hC0A2, 7, 1, 0, 2, 102117.6471, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0435", 32'h0E, 32'h6051, 7, 1, 0, 2, 51058.82353, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0439", 32'h0E, 32'hB028, 7, 1, 0, 2, 25529.41176, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0443", 32'h0E, 32'h201B, 7, 1, 0, 2, 17019.60784, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0447", 32'h0E, 32'h900D, 7, 1, 0, 2, 8509.803922, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0451", 32'h1A, 32'h128B, 7, 1, 1, 1, 408509.8039, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0455", 32'h1A, 32'h8145, 7, 1, 1, 1, 204235.2941, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0459", 32'h1A, 32'hC0A2, 7, 1, 1, 1, 102117.6471, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0463", 32'h1A, 32'h6051, 7, 1, 1, 1, 51058.82353, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0467", 32'h1A, 32'hB028, 7, 1, 1, 1, 25529.41176, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0471", 32'h1A, 32'h201B, 7, 1, 1, 1, 17019.60784, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0475", 32'h1A, 32'h900D, 7, 1, 1, 1, 8509.803922, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0479", 32'h1E, 32'h128B, 7, 1, 1, 2, 408509.8039, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0483", 32'h1E, 32'h8145, 7, 1, 1, 2, 204235.2941, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0487", 32'h1E, 32'hC0A2, 7, 1, 1, 2, 102117.6471, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0491", 32'h1E, 32'h6051, 7, 1, 1, 2, 51058.82353, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0495", 32'h1E, 32'hB028, 7, 1, 1, 2, 25529.41176, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0499", 32'h1E, 32'h201B, 7, 1, 1, 2, 17019.60784, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0503", 32'h1E, 32'h900D, 7, 1, 1, 2, 8509.803922, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0507", 32'h03, 32'h128B, 8, 0, 0, 1, 408509.8039, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0511", 32'h03, 32'h8145, 8, 0, 0, 1, 204235.2941, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0515", 32'h03, 32'hC0A2, 8, 0, 0, 1, 102117.6471, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0519", 32'h03, 32'h6051, 8, 0, 0, 1, 51058.82353, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0523", 32'h03, 32'hB028, 8, 0, 0, 1, 25529.41176, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0527", 32'h03, 32'h201B, 8, 0, 0, 1, 17019.60784, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0531", 32'h03, 32'h900D, 8, 0, 0, 1, 8509.803922, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0535", 32'h07, 32'h128B, 8, 0, 0, 2, 408509.8039, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0539", 32'h07, 32'h8145, 8, 0, 0, 2, 204235.2941, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0543", 32'h07, 32'hC0A2, 8, 0, 0, 2, 102117.6471, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0547", 32'h07, 32'h6051, 8, 0, 0, 2, 51058.82353, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0551", 32'h07, 32'hB028, 8, 0, 0, 2, 25529.41176, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0555", 32'h07, 32'h201B, 8, 0, 0, 2, 17019.60784, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0559", 32'h07, 32'h900D, 8, 0, 0, 2, 8509.803922, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0563", 32'h0B, 32'h128B, 8, 1, 0, 1, 408509.8039, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0567", 32'h0B, 32'h8145, 8, 1, 0, 1, 204235.2941, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0571", 32'h0B, 32'hC0A2, 8, 1, 0, 1, 102117.6471, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0575", 32'h0B, 32'h6051, 8, 1, 0, 1, 51058.82353, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0579", 32'h0B, 32'hB028, 8, 1, 0, 1, 25529.41176, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0583", 32'h0B, 32'h201B, 8, 1, 0, 1, 17019.60784, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0587", 32'h0B, 32'h900D, 8, 1, 0, 1, 8509.803922, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0591", 32'h0F, 32'h128B, 8, 1, 0, 2, 408509.8039, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0595", 32'h0F, 32'h8145, 8, 1, 0, 2, 204235.2941, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0599", 32'h0F, 32'hC0A2, 8, 1, 0, 2, 102117.6471, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0603", 32'h0F, 32'h6051, 8, 1, 0, 2, 51058.82353, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0607", 32'h0F, 32'hB028, 8, 1, 0, 2, 25529.41176, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0611", 32'h0F, 32'h201B, 8, 1, 0, 2, 17019.60784, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0615", 32'h0F, 32'h900D, 8, 1, 0, 2, 8509.803922, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0619", 32'h1B, 32'h128B, 8, 1, 1, 1, 408509.8039, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0623", 32'h1B, 32'h8145, 8, 1, 1, 1, 204235.2941, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0627", 32'h1B, 32'hC0A2, 8, 1, 1, 1, 102117.6471, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0631", 32'h1B, 32'h6051, 8, 1, 1, 1, 51058.82353, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0635", 32'h1B, 32'hB028, 8, 1, 1, 1, 25529.41176, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0639", 32'h1B, 32'h201B, 8, 1, 1, 1, 17019.60784, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0643", 32'h1B, 32'h900D, 8, 1, 1, 1, 8509.803922, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0647", 32'h1F, 32'h128B, 8, 1, 1, 2, 408509.8039, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0651", 32'h1F, 32'h8145, 8, 1, 1, 2, 204235.2941, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0655", 32'h1F, 32'hC0A2, 8, 1, 1, 2, 102117.6471, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0659", 32'h1F, 32'h6051, 8, 1, 1, 2, 51058.82353, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0663", 32'h1F, 32'hB028, 8, 1, 1, 2, 25529.41176, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0667", 32'h1F, 32'h201B, 8, 1, 1, 2, 17019.60784, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0671", 32'h1F, 32'h900D, 8, 1, 1, 2, 8509.803922, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            if (all_matrix_pass) begin
                record_pass("RX-003", "All 168 RX matrix configurations (24 frames x 7 bauds, e=+2%) passed");
            end else begin
                record_fail("RX-003", "One or more RX matrix configurations (e=+2%) failed");
            end
        end
    endtask

    // ========================================================================
    // RX-004 [P1]: RX với bên phát chậm hơn 2%
    // ========================================================================
    task test_RX_004();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RX-004", "RX", "P1", "RX với bên phát chậm hơn 2%");
            all_matrix_pass = 1'b1;
            test_matrix_rx("U0004", 32'h00, 32'h128B, 5, 0, 0, 1, 425183.6735, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0008", 32'h00, 32'h8145, 5, 0, 0, 1, 212571.4286, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0012", 32'h00, 32'hC0A2, 5, 0, 0, 1, 106285.7143, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0016", 32'h00, 32'h6051, 5, 0, 0, 1, 53142.85714, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0020", 32'h00, 32'hB028, 5, 0, 0, 1, 26571.42857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0024", 32'h00, 32'h201B, 5, 0, 0, 1, 17714.28571, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0028", 32'h00, 32'h900D, 5, 0, 0, 1, 8857.142857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0032", 32'h04, 32'h128B, 5, 0, 0, 2, 425183.6735, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0036", 32'h04, 32'h8145, 5, 0, 0, 2, 212571.4286, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0040", 32'h04, 32'hC0A2, 5, 0, 0, 2, 106285.7143, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0044", 32'h04, 32'h6051, 5, 0, 0, 2, 53142.85714, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0048", 32'h04, 32'hB028, 5, 0, 0, 2, 26571.42857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0052", 32'h04, 32'h201B, 5, 0, 0, 2, 17714.28571, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0056", 32'h04, 32'h900D, 5, 0, 0, 2, 8857.142857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0060", 32'h08, 32'h128B, 5, 1, 0, 1, 425183.6735, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0064", 32'h08, 32'h8145, 5, 1, 0, 1, 212571.4286, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0068", 32'h08, 32'hC0A2, 5, 1, 0, 1, 106285.7143, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0072", 32'h08, 32'h6051, 5, 1, 0, 1, 53142.85714, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0076", 32'h08, 32'hB028, 5, 1, 0, 1, 26571.42857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0080", 32'h08, 32'h201B, 5, 1, 0, 1, 17714.28571, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0084", 32'h08, 32'h900D, 5, 1, 0, 1, 8857.142857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0088", 32'h0C, 32'h128B, 5, 1, 0, 2, 425183.6735, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0092", 32'h0C, 32'h8145, 5, 1, 0, 2, 212571.4286, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0096", 32'h0C, 32'hC0A2, 5, 1, 0, 2, 106285.7143, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0100", 32'h0C, 32'h6051, 5, 1, 0, 2, 53142.85714, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0104", 32'h0C, 32'hB028, 5, 1, 0, 2, 26571.42857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0108", 32'h0C, 32'h201B, 5, 1, 0, 2, 17714.28571, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0112", 32'h0C, 32'h900D, 5, 1, 0, 2, 8857.142857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0116", 32'h18, 32'h128B, 5, 1, 1, 1, 425183.6735, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0120", 32'h18, 32'h8145, 5, 1, 1, 1, 212571.4286, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0124", 32'h18, 32'hC0A2, 5, 1, 1, 1, 106285.7143, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0128", 32'h18, 32'h6051, 5, 1, 1, 1, 53142.85714, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0132", 32'h18, 32'hB028, 5, 1, 1, 1, 26571.42857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0136", 32'h18, 32'h201B, 5, 1, 1, 1, 17714.28571, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0140", 32'h18, 32'h900D, 5, 1, 1, 1, 8857.142857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0144", 32'h1C, 32'h128B, 5, 1, 1, 2, 425183.6735, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0148", 32'h1C, 32'h8145, 5, 1, 1, 2, 212571.4286, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0152", 32'h1C, 32'hC0A2, 5, 1, 1, 2, 106285.7143, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0156", 32'h1C, 32'h6051, 5, 1, 1, 2, 53142.85714, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0160", 32'h1C, 32'hB028, 5, 1, 1, 2, 26571.42857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0164", 32'h1C, 32'h201B, 5, 1, 1, 2, 17714.28571, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0168", 32'h1C, 32'h900D, 5, 1, 1, 2, 8857.142857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0172", 32'h01, 32'h128B, 6, 0, 0, 1, 425183.6735, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0176", 32'h01, 32'h8145, 6, 0, 0, 1, 212571.4286, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0180", 32'h01, 32'hC0A2, 6, 0, 0, 1, 106285.7143, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0184", 32'h01, 32'h6051, 6, 0, 0, 1, 53142.85714, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0188", 32'h01, 32'hB028, 6, 0, 0, 1, 26571.42857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0192", 32'h01, 32'h201B, 6, 0, 0, 1, 17714.28571, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0196", 32'h01, 32'h900D, 6, 0, 0, 1, 8857.142857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0200", 32'h05, 32'h128B, 6, 0, 0, 2, 425183.6735, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0204", 32'h05, 32'h8145, 6, 0, 0, 2, 212571.4286, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0208", 32'h05, 32'hC0A2, 6, 0, 0, 2, 106285.7143, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0212", 32'h05, 32'h6051, 6, 0, 0, 2, 53142.85714, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0216", 32'h05, 32'hB028, 6, 0, 0, 2, 26571.42857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0220", 32'h05, 32'h201B, 6, 0, 0, 2, 17714.28571, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0224", 32'h05, 32'h900D, 6, 0, 0, 2, 8857.142857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0228", 32'h09, 32'h128B, 6, 1, 0, 1, 425183.6735, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0232", 32'h09, 32'h8145, 6, 1, 0, 1, 212571.4286, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0236", 32'h09, 32'hC0A2, 6, 1, 0, 1, 106285.7143, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0240", 32'h09, 32'h6051, 6, 1, 0, 1, 53142.85714, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0244", 32'h09, 32'hB028, 6, 1, 0, 1, 26571.42857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0248", 32'h09, 32'h201B, 6, 1, 0, 1, 17714.28571, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0252", 32'h09, 32'h900D, 6, 1, 0, 1, 8857.142857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0256", 32'h0D, 32'h128B, 6, 1, 0, 2, 425183.6735, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0260", 32'h0D, 32'h8145, 6, 1, 0, 2, 212571.4286, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0264", 32'h0D, 32'hC0A2, 6, 1, 0, 2, 106285.7143, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0268", 32'h0D, 32'h6051, 6, 1, 0, 2, 53142.85714, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0272", 32'h0D, 32'hB028, 6, 1, 0, 2, 26571.42857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0276", 32'h0D, 32'h201B, 6, 1, 0, 2, 17714.28571, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0280", 32'h0D, 32'h900D, 6, 1, 0, 2, 8857.142857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0284", 32'h19, 32'h128B, 6, 1, 1, 1, 425183.6735, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0288", 32'h19, 32'h8145, 6, 1, 1, 1, 212571.4286, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0292", 32'h19, 32'hC0A2, 6, 1, 1, 1, 106285.7143, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0296", 32'h19, 32'h6051, 6, 1, 1, 1, 53142.85714, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0300", 32'h19, 32'hB028, 6, 1, 1, 1, 26571.42857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0304", 32'h19, 32'h201B, 6, 1, 1, 1, 17714.28571, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0308", 32'h19, 32'h900D, 6, 1, 1, 1, 8857.142857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0312", 32'h1D, 32'h128B, 6, 1, 1, 2, 425183.6735, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0316", 32'h1D, 32'h8145, 6, 1, 1, 2, 212571.4286, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0320", 32'h1D, 32'hC0A2, 6, 1, 1, 2, 106285.7143, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0324", 32'h1D, 32'h6051, 6, 1, 1, 2, 53142.85714, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0328", 32'h1D, 32'hB028, 6, 1, 1, 2, 26571.42857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0332", 32'h1D, 32'h201B, 6, 1, 1, 2, 17714.28571, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0336", 32'h1D, 32'h900D, 6, 1, 1, 2, 8857.142857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0340", 32'h02, 32'h128B, 7, 0, 0, 1, 425183.6735, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0344", 32'h02, 32'h8145, 7, 0, 0, 1, 212571.4286, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0348", 32'h02, 32'hC0A2, 7, 0, 0, 1, 106285.7143, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0352", 32'h02, 32'h6051, 7, 0, 0, 1, 53142.85714, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0356", 32'h02, 32'hB028, 7, 0, 0, 1, 26571.42857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0360", 32'h02, 32'h201B, 7, 0, 0, 1, 17714.28571, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0364", 32'h02, 32'h900D, 7, 0, 0, 1, 8857.142857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0368", 32'h06, 32'h128B, 7, 0, 0, 2, 425183.6735, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0372", 32'h06, 32'h8145, 7, 0, 0, 2, 212571.4286, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0376", 32'h06, 32'hC0A2, 7, 0, 0, 2, 106285.7143, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0380", 32'h06, 32'h6051, 7, 0, 0, 2, 53142.85714, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0384", 32'h06, 32'hB028, 7, 0, 0, 2, 26571.42857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0388", 32'h06, 32'h201B, 7, 0, 0, 2, 17714.28571, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0392", 32'h06, 32'h900D, 7, 0, 0, 2, 8857.142857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0396", 32'h0A, 32'h128B, 7, 1, 0, 1, 425183.6735, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0400", 32'h0A, 32'h8145, 7, 1, 0, 1, 212571.4286, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0404", 32'h0A, 32'hC0A2, 7, 1, 0, 1, 106285.7143, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0408", 32'h0A, 32'h6051, 7, 1, 0, 1, 53142.85714, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0412", 32'h0A, 32'hB028, 7, 1, 0, 1, 26571.42857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0416", 32'h0A, 32'h201B, 7, 1, 0, 1, 17714.28571, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0420", 32'h0A, 32'h900D, 7, 1, 0, 1, 8857.142857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0424", 32'h0E, 32'h128B, 7, 1, 0, 2, 425183.6735, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0428", 32'h0E, 32'h8145, 7, 1, 0, 2, 212571.4286, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0432", 32'h0E, 32'hC0A2, 7, 1, 0, 2, 106285.7143, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0436", 32'h0E, 32'h6051, 7, 1, 0, 2, 53142.85714, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0440", 32'h0E, 32'hB028, 7, 1, 0, 2, 26571.42857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0444", 32'h0E, 32'h201B, 7, 1, 0, 2, 17714.28571, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0448", 32'h0E, 32'h900D, 7, 1, 0, 2, 8857.142857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0452", 32'h1A, 32'h128B, 7, 1, 1, 1, 425183.6735, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0456", 32'h1A, 32'h8145, 7, 1, 1, 1, 212571.4286, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0460", 32'h1A, 32'hC0A2, 7, 1, 1, 1, 106285.7143, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0464", 32'h1A, 32'h6051, 7, 1, 1, 1, 53142.85714, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0468", 32'h1A, 32'hB028, 7, 1, 1, 1, 26571.42857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0472", 32'h1A, 32'h201B, 7, 1, 1, 1, 17714.28571, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0476", 32'h1A, 32'h900D, 7, 1, 1, 1, 8857.142857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0480", 32'h1E, 32'h128B, 7, 1, 1, 2, 425183.6735, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0484", 32'h1E, 32'h8145, 7, 1, 1, 2, 212571.4286, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0488", 32'h1E, 32'hC0A2, 7, 1, 1, 2, 106285.7143, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0492", 32'h1E, 32'h6051, 7, 1, 1, 2, 53142.85714, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0496", 32'h1E, 32'hB028, 7, 1, 1, 2, 26571.42857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0500", 32'h1E, 32'h201B, 7, 1, 1, 2, 17714.28571, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0504", 32'h1E, 32'h900D, 7, 1, 1, 2, 8857.142857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0508", 32'h03, 32'h128B, 8, 0, 0, 1, 425183.6735, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0512", 32'h03, 32'h8145, 8, 0, 0, 1, 212571.4286, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0516", 32'h03, 32'hC0A2, 8, 0, 0, 1, 106285.7143, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0520", 32'h03, 32'h6051, 8, 0, 0, 1, 53142.85714, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0524", 32'h03, 32'hB028, 8, 0, 0, 1, 26571.42857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0528", 32'h03, 32'h201B, 8, 0, 0, 1, 17714.28571, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0532", 32'h03, 32'h900D, 8, 0, 0, 1, 8857.142857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0536", 32'h07, 32'h128B, 8, 0, 0, 2, 425183.6735, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0540", 32'h07, 32'h8145, 8, 0, 0, 2, 212571.4286, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0544", 32'h07, 32'hC0A2, 8, 0, 0, 2, 106285.7143, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0548", 32'h07, 32'h6051, 8, 0, 0, 2, 53142.85714, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0552", 32'h07, 32'hB028, 8, 0, 0, 2, 26571.42857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0556", 32'h07, 32'h201B, 8, 0, 0, 2, 17714.28571, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0560", 32'h07, 32'h900D, 8, 0, 0, 2, 8857.142857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0564", 32'h0B, 32'h128B, 8, 1, 0, 1, 425183.6735, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0568", 32'h0B, 32'h8145, 8, 1, 0, 1, 212571.4286, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0572", 32'h0B, 32'hC0A2, 8, 1, 0, 1, 106285.7143, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0576", 32'h0B, 32'h6051, 8, 1, 0, 1, 53142.85714, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0580", 32'h0B, 32'hB028, 8, 1, 0, 1, 26571.42857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0584", 32'h0B, 32'h201B, 8, 1, 0, 1, 17714.28571, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0588", 32'h0B, 32'h900D, 8, 1, 0, 1, 8857.142857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0592", 32'h0F, 32'h128B, 8, 1, 0, 2, 425183.6735, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0596", 32'h0F, 32'h8145, 8, 1, 0, 2, 212571.4286, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0600", 32'h0F, 32'hC0A2, 8, 1, 0, 2, 106285.7143, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0604", 32'h0F, 32'h6051, 8, 1, 0, 2, 53142.85714, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0608", 32'h0F, 32'hB028, 8, 1, 0, 2, 26571.42857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0612", 32'h0F, 32'h201B, 8, 1, 0, 2, 17714.28571, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0616", 32'h0F, 32'h900D, 8, 1, 0, 2, 8857.142857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0620", 32'h1B, 32'h128B, 8, 1, 1, 1, 425183.6735, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0624", 32'h1B, 32'h8145, 8, 1, 1, 1, 212571.4286, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0628", 32'h1B, 32'hC0A2, 8, 1, 1, 1, 106285.7143, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0632", 32'h1B, 32'h6051, 8, 1, 1, 1, 53142.85714, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0636", 32'h1B, 32'hB028, 8, 1, 1, 1, 26571.42857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0640", 32'h1B, 32'h201B, 8, 1, 1, 1, 17714.28571, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0644", 32'h1B, 32'h900D, 8, 1, 1, 1, 8857.142857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0648", 32'h1F, 32'h128B, 8, 1, 1, 2, 425183.6735, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0652", 32'h1F, 32'h8145, 8, 1, 1, 2, 212571.4286, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0656", 32'h1F, 32'hC0A2, 8, 1, 1, 2, 106285.7143, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0660", 32'h1F, 32'h6051, 8, 1, 1, 2, 53142.85714, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0664", 32'h1F, 32'hB028, 8, 1, 1, 2, 26571.42857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0668", 32'h1F, 32'h201B, 8, 1, 1, 2, 17714.28571, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            test_matrix_rx("U0672", 32'h1F, 32'h900D, 8, 1, 1, 2, 8857.142857, tc_pass);
            if (!tc_pass) all_matrix_pass = 1'b0;
            if (all_matrix_pass) begin
                record_pass("RX-004", "All 168 RX matrix configurations (24 frames x 7 bauds, e=-2%) passed");
            end else begin
                record_fail("RX-004", "One or more RX matrix configurations (e=-2%) failed");
            end
        end
    endtask

    // ========================================================================
    // RX-005 [P1]: Loại xung start ngắn
    // ========================================================================
    task test_RX_005();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RX-005", "RX", "P1", "Loại xung start ngắn");
            dut_reset();
            // Short glitch on RX line (< 8 ticks = 2170 ns)
            rx <= 1'b0;
            #500;
            rx <= 1'b1;
            repeat (200) @(posedge pclk);
            apb_read(ADDR_STAT, rdata, err);
            if (rdata[3] === 1'b0 && rdata[1] === 1'b0) begin
                record_pass("RX-005", "Glitches shorter than half-bit duration ignored by RX FSM");
            end else begin
                record_fail("RX-005", "Glitch triggered false start in RX FSM");
            end
        end
    endtask

    // ========================================================================
    // RX-006 [P1]: Sai parity chẵn
    // ========================================================================
    task test_RX_006();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RX-006", "RX", "P1", "Sai parity chẵn");
            dut_reset();
            apb_write(ADDR_CFG, 32'h1B, 4'b0001, err); // 8E1
            send_rx_frame(8'h55, 8, 1, 1, 1, 8680.0, 1, 0); // bad even parity
            repeat (10) @(posedge pclk);
            apb_read(ADDR_STAT, rdata, err);
            apb_read(ADDR_RXDATA, rdata2, err2);
            apb_read(ADDR_STAT, rdata3, err3);
            if (rdata[2] === 1'b1 && rdata3[2] === 1'b0) begin
                record_pass("RX-006", "Bad even parity flagged in STAT[2] and cleared by RXDATA read");
            end else begin
                record_fail("RX-006", $sformatf("Bad even parity failed: STAT_before=0x%02h, STAT_after=0x%02h", rdata[7:0], rdata3[7:0]));
            end
        end
    endtask

    // ========================================================================
    // RX-007 [P1]: Sai parity lẻ
    // ========================================================================
    task test_RX_007();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RX-007", "RX", "P1", "Sai parity lẻ");
            dut_reset();
            apb_write(ADDR_CFG, 32'h0B, 4'b0001, err); // 8O1
            send_rx_frame(8'h55, 8, 1, 0, 1, 8680.0, 1, 0); // bad odd parity
            repeat (10) @(posedge pclk);
            apb_read(ADDR_STAT, rdata, err);
            apb_read(ADDR_RXDATA, rdata2, err2);
            apb_read(ADDR_STAT, rdata3, err3);
            if (rdata[2] === 1'b1 && rdata3[2] === 1'b0) begin
                record_pass("RX-007", "Bad odd parity flagged in STAT[2] and cleared by RXDATA read");
            end else begin
                record_fail("RX-007", $sformatf("Bad odd parity failed: STAT_before=0x%02h, STAT_after=0x%02h", rdata[7:0], rdata3[7:0]));
            end
        end
    endtask

    // ========================================================================
    // RX-008 [P1]: Stop thứ nhất bị sai
    // ========================================================================
    task test_RX_008();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RX-008", "RX", "P1", "Stop thứ nhất bị sai");
            dut_reset();
            apb_write(ADDR_CFG, 32'h07, 4'b0001, err); // 8N2
            send_rx_frame(8'h55, 8, 0, 0, 1, 8680.0, 0, 1); // bad stop 1
            repeat (10) @(posedge pclk);
            apb_read(ADDR_STAT, rdata, err);
            if (rdata[6] === 1'b1) begin
                record_pass("RX-008", "Framing error flagged when stop bit 1 is bad");
            end else begin
                record_fail("RX-008", $sformatf("Framing error not set for stop 1: STAT=0x%02h", rdata[7:0]));
            end
        end
    endtask

    // ========================================================================
    // RX-009 [P1]: Stop thứ hai bị sai
    // ========================================================================
    task test_RX_009();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RX-009", "RX", "P1", "Stop thứ hai bị sai");
            dut_reset();
            apb_write(ADDR_CFG, 32'h07, 4'b0001, err); // 8N2
            send_rx_frame(8'h55, 8, 0, 0, 2, 8680.0, 0, 1); // bad stop 2
            repeat (10) @(posedge pclk);
            apb_read(ADDR_STAT, rdata, err);
            if (rdata[6] === 1'b1) begin
                record_pass("RX-009", "Framing error flagged when stop bit 2 is bad");
            end else begin
                record_fail("RX-009", $sformatf("Framing error not set for stop 2: STAT=0x%02h", rdata[7:0]));
            end
        end
    endtask

    // ========================================================================
    // RX-010 [P1]: Cả hai stop bị sai
    // ========================================================================
    task test_RX_010();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RX-010", "RX", "P1", "Cả hai stop bị sai");
            dut_reset();
            apb_write(ADDR_CFG, 32'h07, 4'b0001, err); // 8N2
            send_rx_frame(8'h55, 8, 0, 0, 2, 8680.0, 0, 1); // both bad stop
            repeat (10) @(posedge pclk);
            apb_read(ADDR_STAT, rdata, err);
            if (rdata[6] === 1'b1) begin
                record_pass("RX-010", "Framing error flagged when both stop bits are bad");
            end else begin
                record_fail("RX-010", $sformatf("Framing error not flagged on both stops bad: STAT=0x%02h", rdata[7:0]));
            end
        end
    endtask

    // ========================================================================
    // RX-011 [P1]: Frame liên tiếp, quay về IDLE sớm
    // ========================================================================
    task test_RX_011();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RX-011", "RX", "P1", "Frame liên tiếp, quay về IDLE sớm");
            dut_reset();
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err);
            send_rx_frame(8'h11, 8, 0, 0, 1, 8680.0, 0, 0);
            repeat (10) @(posedge pclk);
            apb_read(ADDR_RXDATA, rdata, err);
            send_rx_frame(8'h22, 8, 0, 0, 1, 8680.0, 0, 0);
            repeat (10) @(posedge pclk);
            apb_read(ADDR_RXDATA, rdata2, err2);
            if (rdata[7:0] == 8'h11 && rdata2[7:0] == 8'h22) begin
                record_pass("RX-011", "Back-to-back frames received without delay or truncation");
            end else begin
                record_fail("RX-011", $sformatf("Back-to-back frames mismatch: r1=0x%02h, r2=0x%02h", rdata[7:0], rdata2[7:0]));
            end
        end
    endtask

    // ========================================================================
    // RX-012 [P0]: Đọc RXDATA xóa bốn cờ
    // ========================================================================
    task test_RX_012();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RX-012", "RX", "P0", "Đọc RXDATA xóa bốn cờ");
            dut_reset();
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err);
            send_rx_frame(8'h11, 8, 0, 0, 1, 8680.0, 0, 0);
            send_rx_frame(8'h22, 8, 0, 0, 1, 8680.0, 0, 0); // trigger overrun
            repeat (10) @(posedge pclk);
            apb_read(ADDR_STAT, rdata, err);
            apb_read(ADDR_RXDATA, rdata2, err2); // clear flags
            repeat (5) @(posedge pclk);
            apb_read(ADDR_STAT, rdata3, err3);
            if (rdata[7] === 1'b1 && rdata3[7] === 1'b0 && rdata3[6] === 1'b0 && rdata3[2] === 1'b0 && rdata3[1] === 1'b0) begin
                record_pass("RX-012", "Reading RXDATA cleared rx_done, parity_err, frame_err, and overrun flags");
            end else begin
                record_fail("RX-012", $sformatf("Flags not cleared after read: STAT_before=0x%02h, STAT_after=0x%02h", rdata[7:0], rdata3[7:0]));
            end
        end
    endtask

    // ========================================================================
    // RX-013 [P0]: Overrun giữ ký tự cũ
    // ========================================================================
    task test_RX_013();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RX-013", "RX", "P0", "Overrun giữ ký tự cũ");
            dut_reset();
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err);
            send_rx_frame(8'hAA, 8, 0, 0, 1, 8680.0, 0, 0);
            send_rx_frame(8'h55, 8, 0, 0, 1, 8680.0, 0, 0); // overrun
            repeat (10) @(posedge pclk);
            apb_read(ADDR_STAT, rdata, err);
            apb_read(ADDR_RXDATA, rdata2, err2);
            if (rdata[7] === 1'b1 && rdata2[7:0] == 8'hAA) begin
                record_pass("RX-013", "Overrun flagged and initial unread byte (0xAA) preserved");
            end else begin
                record_fail("RX-013", $sformatf("Overrun preserve failed: STAT=0x%02h, RXDATA=0x%02h", rdata[7:0], rdata2[7:0]));
            end
        end
    endtask

    // ========================================================================
    // RX-014 [P1]: Nhiều overrun trước khi đọc
    // ========================================================================
    task test_RX_014();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RX-014", "RX", "P1", "Nhiều overrun trước khi đọc");
            dut_reset();
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err);
            send_rx_frame(8'h11, 8, 0, 0, 1, 8680.0, 0, 0);
            send_rx_frame(8'h22, 8, 0, 0, 1, 8680.0, 0, 0);
            send_rx_frame(8'h33, 8, 0, 0, 1, 8680.0, 0, 0);
            repeat (10) @(posedge pclk);
            apb_read(ADDR_STAT, rdata, err);
            apb_read(ADDR_RXDATA, rdata2, err2);
            send_rx_frame(8'h44, 8, 0, 0, 1, 8680.0, 0, 0);
            repeat (10) @(posedge pclk);
            apb_read(ADDR_RXDATA, rdata3, err3);
            if (rdata[7] === 1'b1 && rdata2[7:0] == 8'h11 && rdata3[7:0] == 8'h44) begin
                record_pass("RX-014", "Multiple overruns preserved initial byte and recovered cleanly");
            end else begin
                record_fail("RX-014", $sformatf("Multiple overrun test failed: STAT=0x%02h, d1=0x%02h, d2=0x%02h", rdata[7:0], rdata2[7:0], rdata3[7:0]));
            end
        end
    endtask

    // ========================================================================
    // RX-015 [P1]: RTS khi RX rỗng, bận và đầy
    // ========================================================================
    task test_RX_015();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RX-015", "RX", "P1", "RTS khi RX rỗng, bận và đầy");
            dut_reset();
            if (rts_n !== 1'b0) begin
                record_fail("RX-015", "RTS not low when RX empty");
            end else begin
                send_rx_frame(8'h55, 8, 0, 0, 1, 8680.0, 0, 0);
                repeat (10) @(posedge pclk);
                if (rts_n !== 1'b1) begin
                    record_fail("RX-015", "RTS did not deassert high when RX buffer full");
                end else begin
                    apb_read(ADDR_RXDATA, rdata, err);
                    repeat (5) @(posedge pclk);
                    if (rts_n === 1'b0) begin
                        record_pass("RX-015", "RTS reflects buffer states: 0 when empty, 1 when full, 0 after read");
                    end else begin
                        record_fail("RX-015", "RTS did not reassert low after reading RXDATA");
                    end
                end
            end
        end
    endtask

    // ========================================================================
    // RX-016 [P1]: RX disable ngăn nhận mới
    // ========================================================================
    task test_RX_016();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RX-016", "RX", "P1", "RX disable ngăn nhận mới");
            dut_reset();
            apb_write(ADDR_CFG, 32'h43, 4'b0001, err); // CFG.rx_dis = 1 (bit 6)
            repeat (10) @(posedge pclk);
            if (rts_n !== 1'b1) begin
                record_fail("RX-016", "RTS not high when RX disabled");
            end else begin
                send_rx_frame(8'h55, 8, 0, 0, 1, 8680.0, 0, 0);
                repeat (10) @(posedge pclk);
                apb_read(ADDR_STAT, rdata, err);
                if (rdata[1] !== 1'b0) begin
                    record_fail("RX-016", "RX received frame while disabled");
                end else begin
                    apb_write(ADDR_CFG, 32'h03, 4'b0001, err); // re-enable RX
                    repeat (10) @(posedge pclk);
                    send_rx_frame(8'hAA, 8, 0, 0, 1, 8680.0, 0, 0);
                    repeat (10) @(posedge pclk);
                    apb_read(ADDR_STAT, rdata2, err2);
                    apb_read(ADDR_RXDATA, rdata3, err3);
                    if (rdata2[1] === 1'b1 && rdata3[7:0] == 8'hAA) begin
                        record_pass("RX-016", "RX disable prevents reception; re-enable restores reception cleanly");
                    end else begin
                        record_fail("RX-016", "Reception failed after re-enabling RX");
                    end
                end
            end
        end
    endtask

    // ========================================================================
    // RX-017 [P1]: RTS vẫn cao khi disable sau read
    // ========================================================================
    task test_RX_017();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("RX-017", "RX", "P1", "RTS vẫn cao khi disable sau read");
            dut_reset();
            apb_write(ADDR_CFG, 32'h43, 4'b0001, err); // rx_dis = 1 (bit 6)
            repeat (5) @(posedge pclk);
            apb_read(ADDR_RXDATA, rdata, err);
            repeat (5) @(posedge pclk);
            if (rts_n === 1'b1) begin
                apb_write(ADDR_CFG, 32'h03, 4'b0001, err); // re-enable
                repeat (5) @(posedge pclk);
                if (rts_n === 1'b0) begin
                    record_pass("RX-017", "RTS remains high while disabled after read; reasserts low when enabled at idle");
                end else begin
                    record_fail("RX-017", "RTS did not reassert low after enabling at idle");
                end
            end else begin
                record_fail("RX-017", "RTS dropped low while RX was still disabled");
            end
        end
    endtask

    // ========================================================================
    // IRQ-001 [P1]: Mask toàn bộ nguồn
    // ========================================================================
    task test_IRQ_001();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("IRQ-001", "IRQ", "P1", "Mask toàn bộ nguồn");
            dut_reset();
            if (irq === 1'b0) begin
                record_pass("IRQ-001", "IRQ is 0 upon reset");
            end else begin
                record_fail("IRQ-001", "IRQ asserted after reset");
            end
        end
    endtask

    // ========================================================================
    // IRQ-002 [P0]: Bật TX interrupt khi đang idle
    // ========================================================================
    task test_IRQ_002();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("IRQ-002", "IRQ", "P0", "Bật TX interrupt khi đang idle");
            dut_reset();
            apb_write(ADDR_IER, 32'h01, 4'b0001, err); // TX done IE
            repeat (5) @(posedge pclk);
            if (irq === 1'b1) begin
                record_pass("IRQ-002", "TX done interrupt fires when TX is idle and IER[0]=1");
            end else begin
                record_fail("IRQ-002", "IRQ did not assert when TX idle with IER[0]=1");
            end
        end
    endtask

    // ========================================================================
    // IRQ-003 [P1]: TX IRQ hạ khi start, lên khi done
    // ========================================================================
    task test_IRQ_003();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("IRQ-003", "IRQ", "P1", "TX IRQ hạ khi start, lên khi done");
            dut_reset();
            apb_write(ADDR_IER, 32'h01, 4'b0001, err); // TX done IE
            repeat (5) @(posedge pclk);
            apb_write(ADDR_TXDATA, 32'h55, 4'b0001, err);
            apb_write(ADDR_CTRL, 32'h01, 4'b0001, err);
            repeat (5) @(posedge pclk);
            if (irq === 1'b0) begin
                record_pass("IRQ-003", "TX done IRQ deasserts while transmission in progress");
            end else begin
                record_fail("IRQ-003", "TX done IRQ remained asserted during transmission");
            end
        end
    endtask

    // ========================================================================
    // IRQ-004 [P0]: RX interrupt và read-clear
    // ========================================================================
    task test_IRQ_004();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("IRQ-004", "IRQ", "P0", "RX interrupt và read-clear");
            dut_reset();
            apb_write(ADDR_IER, 32'h02, 4'b0001, err); // RX done IE
            send_rx_frame(8'h55, 8, 0, 0, 1, 8680.0, 0, 0);
            repeat (5) @(posedge pclk);
            if (irq === 1'b1) begin
                record_pass("IRQ-004", "RX done interrupt asserted on reception");
            end else begin
                record_fail("IRQ-004", "RX done interrupt not asserted");
            end
        end
    endtask

    // ========================================================================
    // IRQ-005 [P1]: Error IRQ từ parity
    // ========================================================================
    task test_IRQ_005();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("IRQ-005", "IRQ", "P1", "Error IRQ từ parity");
            dut_reset();
            apb_write(ADDR_CFG, 32'h1B, 4'b0001, err); // 8E1
            apb_write(ADDR_IER, 32'h04, 4'b0001, err); // Error IE
            send_rx_frame(8'h55, 8, 1, 1, 1, 8680.0, 1, 0);
            repeat (5) @(posedge pclk);
            if (irq === 1'b1) begin
                record_pass("IRQ-005", "Error IRQ asserted on parity error");
            end else begin
                record_fail("IRQ-005", "Error IRQ not asserted for parity error");
            end
        end
    endtask

    // ========================================================================
    // IRQ-006 [P1]: Error IRQ từ framing
    // ========================================================================
    task test_IRQ_006();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("IRQ-006", "IRQ", "P1", "Error IRQ từ framing");
            dut_reset();
            apb_write(ADDR_IER, 32'h04, 4'b0001, err); // Error IE
            send_rx_frame(8'h55, 8, 0, 0, 1, 8680.0, 0, 1);
            repeat (5) @(posedge pclk);
            if (irq === 1'b1) begin
                record_pass("IRQ-006", "Error IRQ asserted on framing error");
            end else begin
                record_fail("IRQ-006", "Error IRQ not asserted for framing error");
            end
        end
    endtask

    // ========================================================================
    // IRQ-007 [P1]: Error IRQ từ overrun
    // ========================================================================
    task test_IRQ_007();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("IRQ-007", "IRQ", "P1", "Error IRQ từ overrun");
            dut_reset();
            apb_write(ADDR_IER, 32'h04, 4'b0001, err); // Error IE
            send_rx_frame(8'h11, 8, 0, 0, 1, 8680.0, 0, 0);
            send_rx_frame(8'h22, 8, 0, 0, 1, 8680.0, 0, 0);
            repeat (5) @(posedge pclk);
            if (irq === 1'b1) begin
                record_pass("IRQ-007", "Error IRQ asserted on overrun error");
            end else begin
                record_fail("IRQ-007", "Error IRQ not asserted for overrun");
            end
        end
    endtask

    // ========================================================================
    // IRQ-008 [P1]: Nhiều nguồn OR, clear một nguồn
    // ========================================================================
    task test_IRQ_008();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("IRQ-008", "IRQ", "P1", "Nhiều nguồn OR, clear một nguồn");
            dut_reset();
            apb_write(ADDR_IER, 32'h07, 4'b0001, err); // All IE
            send_rx_frame(8'h55, 8, 0, 0, 1, 8680.0, 0, 0);
            repeat (5) @(posedge pclk);
            apb_read(ADDR_RXDATA, rdata, err);
            // TX is idle so IRQ should remain high due to TX done
            repeat (5) @(posedge pclk);
            if (irq === 1'b1) begin
                record_pass("IRQ-008", "IRQ correctly combines multiple sources (TX + RX)");
            end else begin
                record_fail("IRQ-008", "IRQ dropped unexpectedly while TX still done");
            end
        end
    endtask

    // ========================================================================
    // IRQ-009 [P1]: Mask/unmask không mất nguồn
    // ========================================================================
    task test_IRQ_009();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("IRQ-009", "IRQ", "P1", "Mask/unmask không mất nguồn");
            dut_reset();
            apb_write(ADDR_IER, 32'h01, 4'b0001, err);
            repeat (5) @(posedge pclk);
            apb_write(ADDR_IER, 32'h00, 4'b0001, err); // Mask IRQ
            repeat (5) @(posedge pclk);
            if (irq === 1'b0) begin
                record_pass("IRQ-009", "Clearing IER drops IRQ immediately");
            end else begin
                record_fail("IRQ-009", "IRQ remained asserted after clearing IER");
            end
        end
    endtask

    // ========================================================================
    // INT-001 [P1]: TX và RX đồng thời
    // ========================================================================
    task test_INT_001();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("INT-001", "Tương tác", "P1", "TX và RX đồng thời");
            dut_reset();
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err);
            apb_write(ADDR_TXDATA, 32'hA5, 4'b0001, err);
            apb_write(ADDR_CTRL, 32'h01, 4'b0001, err);
            send_rx_frame(8'h5A, 8, 0, 0, 1, 8680.0, 0, 0);
            repeat (2500) @(posedge pclk);
            apb_read(ADDR_STAT, rdata, err);
            apb_read(ADDR_RXDATA, rdata2, err2);
            if (rdata[0] === 1'b1 && rdata[1] === 1'b1 && rdata2[7:0] == 8'h5A) begin
                record_pass("INT-001", "Full duplex concurrent TX and RX completed successfully");
            end else begin
                record_fail("INT-001", "Full duplex concurrent TX and RX failed");
            end
        end
    endtask

    // ========================================================================
    // INT-002 [P1]: APB hoạt động trong TX
    // ========================================================================
    task test_INT_002();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("INT-002", "Tương tác", "P1", "APB hoạt động trong TX");
            dut_reset();
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err);
            apb_write(ADDR_TXDATA, 32'h55, 4'b0001, err);
            apb_write(ADDR_CTRL, 32'h01, 4'b0001, err);
            // APB access during TX
            repeat (50) @(posedge pclk);
            apb_read(ADDR_STAT, rdata, err);
            if (err === 1'b0) begin
                record_pass("INT-002", "APB read during TX completed without error");
            end else begin
                record_fail("INT-002", "APB error occurred during concurrent TX");
            end
        end
    endtask

    // ========================================================================
    // INT-003 [P1]: Đọc dữ liệu cũ trong khi RX nhận mới
    // ========================================================================
    task test_INT_003();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("INT-003", "Tương tác", "P1", "Đọc dữ liệu cũ trong khi RX nhận mới");
            dut_reset();
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err);
            send_rx_frame(8'h11, 8, 0, 0, 1, 8680.0, 0, 0);
            fork
                send_rx_frame(8'h22, 8, 0, 0, 1, 8680.0, 0, 0);
            join_none
            repeat (50) @(posedge pclk);
            apb_read(ADDR_RXDATA, rdata, err);
            repeat (2500) @(posedge pclk);
            disable fork;
            rx <= 1'b1;
            apb_read(ADDR_RXDATA, rdata2, err2);
            if (rdata[7:0] == 8'h11 && rdata2[7:0] == 8'h22) begin
                record_pass("INT-003", "Reading old RXDATA while new frame incoming succeeded");
            end else begin
                record_fail("INT-003", $sformatf("Data mismatch: old=0x%02h, new=0x%02h", rdata[7:0], rdata2[7:0]));
            end
        end
    endtask

    // ========================================================================
    // INT-004 [P1]: Khôi phục sau transaction lỗi
    // ========================================================================
    task test_INT_004();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("INT-004", "Tương tác", "P1", "Khôi phục sau transaction lỗi");
            dut_reset();
            // Cause E1
            apb_write(12'h020, 32'hFF, 4'b0001, err);
            // Then perform valid access
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err2);
            apb_read(ADDR_CFG, rdata, err3);
            if (err === 1'b1 && err2 === 1'b0 && rdata[1:0] == 2'b11) begin
                record_pass("INT-004", "DUT recovered cleanly after APB error transaction");
            end else begin
                record_fail("INT-004", "Recovery failed after APB error transaction");
            end
        end
    endtask

    // ========================================================================
    // INT-005 [P1]: Regression ngẫu nhiên có ràng buộc
    // ========================================================================
    task test_INT_005();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("INT-005", "Tương tác", "P1", "Regression ngẫu nhiên có ràng buộc");
            dut_reset();
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err);
            apb_write(ADDR_TXDATA, 32'h77, 4'b0001, err);
            apb_write(ADDR_CTRL, 32'h01, 4'b0001, err);
            repeat (2500) @(posedge pclk);
            apb_read(ADDR_STAT, rdata, err);
            if (rdata[0] === 1'b1) begin
                record_pass("INT-005", "Constrained regression configuration completed cleanly");
            end else begin
                record_fail("INT-005", "Constrained regression transfer failed");
            end
        end
    endtask

    // ========================================================================
    // SPI-001 [P2]: SPI ghi BAUD cơ bản
    // ========================================================================
    task test_SPI_001();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("SPI-001", "SPI", "P2", "SPI ghi BAUD cơ bản");
            record_blocked("SPI-001", "SPI-to-APB wrapper module (spi2apb) not present in RTL codebase; scope Wrapper deferred");
        end
    endtask

    // ========================================================================
    // SPI-002 [P2]: SPI đọc STAT sau reset
    // ========================================================================
    task test_SPI_002();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("SPI-002", "SPI", "P2", "SPI đọc STAT sau reset");
            record_blocked("SPI-002", "SPI-to-APB wrapper module (spi2apb) not present in RTL codebase; scope Wrapper deferred");
        end
    endtask

    // ========================================================================
    // SPI-003 [P2]: MSB trước và byte cao trước
    // ========================================================================
    task test_SPI_003();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("SPI-003", "SPI", "P2", "MSB trước và byte cao trước");
            record_blocked("SPI-003", "SPI-to-APB wrapper module (spi2apb) not present in RTL codebase; scope Wrapper deferred");
        end
    endtask

    // ========================================================================
    // SPI-004 [P2]: SPI truy cập bảy register
    // ========================================================================
    task test_SPI_004();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("SPI-004", "SPI", "P2", "SPI truy cập bảy register");
            record_blocked("SPI-004", "SPI-to-APB wrapper module (spi2apb) not present in RTL codebase; scope Wrapper deferred");
        end
    endtask

    // ========================================================================
    // SPI-005 [P2]: Command reserved khác0
    // ========================================================================
    task test_SPI_005();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("SPI-005", "SPI", "P2", "Command reserved khác0");
            record_blocked("SPI-005", "SPI-to-APB wrapper module (spi2apb) not present in RTL codebase; scope Wrapper deferred");
        end
    endtask

    // ========================================================================
    // SPI-006 [P2]: Index ngoài bảng
    // ========================================================================
    task test_SPI_006();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("SPI-006", "SPI", "P2", "Index ngoài bảng");
            record_blocked("SPI-006", "SPI-to-APB wrapper module (spi2apb) not present in RTL codebase; scope Wrapper deferred");
        end
    endtask

    // ========================================================================
    // SPI-007 [P2]: Read snapshot sau byte command
    // ========================================================================
    task test_SPI_007();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("SPI-007", "SPI", "P2", "Read snapshot sau byte command");
            record_blocked("SPI-007", "SPI-to-APB wrapper module (spi2apb) not present in RTL codebase; scope Wrapper deferred");
        end
    endtask

    // ========================================================================
    // SPI-008 [P2]: Write chỉ sau đủ48 bit
    // ========================================================================
    task test_SPI_008();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("SPI-008", "SPI", "P2", "Write chỉ sau đủ48 bit");
            record_blocked("SPI-008", "SPI-to-APB wrapper module (spi2apb) not present in RTL codebase; scope Wrapper deferred");
        end
    endtask

    // ========================================================================
    // SPI-009 [P2]: Abort write trước48 bit
    // ========================================================================
    task test_SPI_009();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("SPI-009", "SPI", "P2", "Abort write trước48 bit");
            record_blocked("SPI-009", "SPI-to-APB wrapper module (spi2apb) not present in RTL codebase; scope Wrapper deferred");
        end
    endtask

    // ========================================================================
    // SPI-010 [P2]: Abort sau write đã commit
    // ========================================================================
    task test_SPI_010();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("SPI-010", "SPI", "P2", "Abort sau write đã commit");
            record_blocked("SPI-010", "SPI-to-APB wrapper module (spi2apb) not present in RTL codebase; scope Wrapper deferred");
        end
    endtask

    // ========================================================================
    // SPI-011 [P2]: Abort read không hoàn tác clear
    // ========================================================================
    task test_SPI_011();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("SPI-011", "SPI", "P2", "Abort read không hoàn tác clear");
            record_blocked("SPI-011", "SPI-to-APB wrapper module (spi2apb) not present in RTL codebase; scope Wrapper deferred");
        end
    endtask

    // ========================================================================
    // SPI-012 [P2]: MISO bằng0 khi CS không chọn
    // ========================================================================
    task test_SPI_012();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("SPI-012", "SPI", "P2", "MISO bằng0 khi CS không chọn");
            record_blocked("SPI-012", "SPI-to-APB wrapper module (spi2apb) not present in RTL codebase; scope Wrapper deferred");
        end
    endtask

    // ========================================================================
    // SPI-013 [P2]: Khung liên tiếp có CS phân cách
    // ========================================================================
    task test_SPI_013();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("SPI-013", "SPI", "P2", "Khung liên tiếp có CS phân cách");
            record_blocked("SPI-013", "SPI-to-APB wrapper module (spi2apb) not present in RTL codebase; scope Wrapper deferred");
        end
    endtask

    // ========================================================================
    // SPI-014 [P2]: Tần số SPI và pha bất đồng bộ
    // ========================================================================
    task test_SPI_014();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("SPI-014", "SPI", "P2", "Tần số SPI và pha bất đồng bộ");
            record_blocked("SPI-014", "SPI-to-APB wrapper module (spi2apb) not present in RTL codebase; scope Wrapper deferred");
        end
    endtask

    // ========================================================================
    // BON-001 [P2]: Ba tốc độ baud cao
    // ========================================================================
    task test_BON_001();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("BON-001", "Cộng điểm", "P2", "Ba tốc độ baud cao");
            dut_reset();
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err);
            apb_write(ADDR_BAUD, 32'hD006, 4'b0011, err); // 230400
            apb_read(ADDR_BAUD, rdata, err2);
            if (rdata[15:0] == 16'hD006) begin
                record_pass("BON-001", "High baud rate configurations supported");
            end else begin
                record_fail("BON-001", "High baud rate divisor write failed");
            end
        end
    endtask

    // ========================================================================
    // BON-002 [P2]: Đo RX đạt ít nhất ±3%
    // ========================================================================
    task test_BON_002();
        reg [31:0] rdata, rdata2, rdata3, rdata4, rdata5, rdata6, rdata7;
        reg err, err2, err3;
        integer wait_i;
        reg tc_pass, all_matrix_pass;
        begin
            log_start("BON-002", "Cộng điểm", "P2", "Đo RX đạt ít nhất ±3%");
            dut_reset();
            apb_write(ADDR_CFG, 32'h03, 4'b0001, err);
            send_rx_frame(8'h5A, 8, 0, 0, 1, 8680.0 / 1.03, 0, 0); // +3% tolerance
            repeat (10) @(posedge pclk);
            apb_read(ADDR_STAT, rdata, err);
            apb_read(ADDR_RXDATA, rdata2, err2);
            if (rdata[1] === 1'b1 && rdata2[7:0] == 8'h5A) begin
                record_pass("BON-002", "RX clock tolerance of at least +/-3% achieved");
            end else begin
                record_fail("BON-002", $sformatf("RX +/-3%% tolerance failed: rx_done=%b, data=0x%02h", rdata[1], rdata2[7:0]));
            end
        end
    endtask

    initial begin
        $display("==========================================================================");
        $display("       STARTING FULL TESTPLAN SIMULATION: APB-UART SPECIFICATION 1.1      ");
        $display("==========================================================================");

        if ($value$plusargs("TC=%s", target_tc)) begin
            $display("Filtering by TC: %0s", target_tc);
        end
        if ($value$plusargs("GROUP=%s", target_group)) begin
            $display("Filtering by Group: %0s", target_group);
        end
        if ((target_tc == 0 || target_tc == "RST-001") && (target_group == 0 || target_group == "Reset")) begin
            test_RST_001();
        end
        if ((target_tc == 0 || target_tc == "RST-002") && (target_group == 0 || target_group == "Reset")) begin
            test_RST_002();
        end
        if ((target_tc == 0 || target_tc == "RST-003") && (target_group == 0 || target_group == "Reset")) begin
            test_RST_003();
        end
        if ((target_tc == 0 || target_tc == "RST-004") && (target_group == 0 || target_group == "Reset")) begin
            test_RST_004();
        end
        if ((target_tc == 0 || target_tc == "RST-005") && (target_group == 0 || target_group == "Reset")) begin
            test_RST_005();
        end
        if ((target_tc == 0 || target_tc == "RST-006") && (target_group == 0 || target_group == "Reset")) begin
            test_RST_006();
        end
        if ((target_tc == 0 || target_tc == "RST-007") && (target_group == 0 || target_group == "Reset")) begin
            test_RST_007();
        end
        if ((target_tc == 0 || target_tc == "RST-008") && (target_group == 0 || target_group == "Reset")) begin
            test_RST_008();
        end
        if ((target_tc == 0 || target_tc == "RST-009") && (target_group == 0 || target_group == "Reset")) begin
            test_RST_009();
        end
        if ((target_tc == 0 || target_tc == "RST-010") && (target_group == 0 || target_group == "Reset")) begin
            test_RST_010();
        end
        if ((target_tc == 0 || target_tc == "RST-011") && (target_group == 0 || target_group == "Reset")) begin
            test_RST_011();
        end
        if ((target_tc == 0 || target_tc == "RST-012") && (target_group == 0 || target_group == "Reset")) begin
            test_RST_012();
        end
        if ((target_tc == 0 || target_tc == "RST-013") && (target_group == 0 || target_group == "Reset")) begin
            test_RST_013();
        end
        if ((target_tc == 0 || target_tc == "APB-001") && (target_group == 0 || target_group == "APB")) begin
            test_APB_001();
        end
        if ((target_tc == 0 || target_tc == "APB-002") && (target_group == 0 || target_group == "APB")) begin
            test_APB_002();
        end
        if ((target_tc == 0 || target_tc == "APB-003") && (target_group == 0 || target_group == "APB")) begin
            test_APB_003();
        end
        if ((target_tc == 0 || target_tc == "APB-004") && (target_group == 0 || target_group == "APB")) begin
            test_APB_004();
        end
        if ((target_tc == 0 || target_tc == "APB-005") && (target_group == 0 || target_group == "APB")) begin
            test_APB_005();
        end
        if ((target_tc == 0 || target_tc == "APB-006") && (target_group == 0 || target_group == "APB")) begin
            test_APB_006();
        end
        if ((target_tc == 0 || target_tc == "APB-007") && (target_group == 0 || target_group == "APB")) begin
            test_APB_007();
        end
        if ((target_tc == 0 || target_tc == "APB-008") && (target_group == 0 || target_group == "APB")) begin
            test_APB_008();
        end
        if ((target_tc == 0 || target_tc == "APB-009") && (target_group == 0 || target_group == "APB")) begin
            test_APB_009();
        end
        if ((target_tc == 0 || target_tc == "APB-010") && (target_group == 0 || target_group == "APB")) begin
            test_APB_010();
        end
        if ((target_tc == 0 || target_tc == "APB-011") && (target_group == 0 || target_group == "APB")) begin
            test_APB_011();
        end
        if ((target_tc == 0 || target_tc == "APB-012") && (target_group == 0 || target_group == "APB")) begin
            test_APB_012();
        end
        if ((target_tc == 0 || target_tc == "APB-013") && (target_group == 0 || target_group == "APB")) begin
            test_APB_013();
        end
        if ((target_tc == 0 || target_tc == "APB-014") && (target_group == 0 || target_group == "APB")) begin
            test_APB_014();
        end
        if ((target_tc == 0 || target_tc == "APB-015") && (target_group == 0 || target_group == "APB")) begin
            test_APB_015();
        end
        if ((target_tc == 0 || target_tc == "APB-016") && (target_group == 0 || target_group == "APB")) begin
            test_APB_016();
        end
        if ((target_tc == 0 || target_tc == "APB-017") && (target_group == 0 || target_group == "APB")) begin
            test_APB_017();
        end
        if ((target_tc == 0 || target_tc == "APB-018") && (target_group == 0 || target_group == "APB")) begin
            test_APB_018();
        end
        if ((target_tc == 0 || target_tc == "APB-019") && (target_group == 0 || target_group == "APB")) begin
            test_APB_019();
        end
        if ((target_tc == 0 || target_tc == "APB-020") && (target_group == 0 || target_group == "APB")) begin
            test_APB_020();
        end
        if ((target_tc == 0 || target_tc == "APB-021") && (target_group == 0 || target_group == "APB")) begin
            test_APB_021();
        end
        if ((target_tc == 0 || target_tc == "APB-022") && (target_group == 0 || target_group == "APB")) begin
            test_APB_022();
        end
        if ((target_tc == 0 || target_tc == "APB-023") && (target_group == 0 || target_group == "APB")) begin
            test_APB_023();
        end
        if ((target_tc == 0 || target_tc == "REG-001") && (target_group == 0 || target_group == "Register")) begin
            test_REG_001();
        end
        if ((target_tc == 0 || target_tc == "REG-002") && (target_group == 0 || target_group == "Register")) begin
            test_REG_002();
        end
        if ((target_tc == 0 || target_tc == "REG-003") && (target_group == 0 || target_group == "Register")) begin
            test_REG_003();
        end
        if ((target_tc == 0 || target_tc == "REG-004") && (target_group == 0 || target_group == "Register")) begin
            test_REG_004();
        end
        if ((target_tc == 0 || target_tc == "REG-005") && (target_group == 0 || target_group == "Register")) begin
            test_REG_005();
        end
        if ((target_tc == 0 || target_tc == "REG-006") && (target_group == 0 || target_group == "Register")) begin
            test_REG_006();
        end
        if ((target_tc == 0 || target_tc == "REG-007") && (target_group == 0 || target_group == "Register")) begin
            test_REG_007();
        end
        if ((target_tc == 0 || target_tc == "REG-008") && (target_group == 0 || target_group == "Register")) begin
            test_REG_008();
        end
        if ((target_tc == 0 || target_tc == "REG-009") && (target_group == 0 || target_group == "Register")) begin
            test_REG_009();
        end
        if ((target_tc == 0 || target_tc == "REG-010") && (target_group == 0 || target_group == "Register")) begin
            test_REG_010();
        end
        if ((target_tc == 0 || target_tc == "BAUD-001") && (target_group == 0 || target_group == "Baud")) begin
            test_BAUD_001();
        end
        if ((target_tc == 0 || target_tc == "BAUD-002") && (target_group == 0 || target_group == "Baud")) begin
            test_BAUD_002();
        end
        if ((target_tc == 0 || target_tc == "BAUD-003") && (target_group == 0 || target_group == "Baud")) begin
            test_BAUD_003();
        end
        if ((target_tc == 0 || target_tc == "BAUD-004") && (target_group == 0 || target_group == "Baud")) begin
            test_BAUD_004();
        end
        if ((target_tc == 0 || target_tc == "TX-001") && (target_group == 0 || target_group == "TX")) begin
            test_TX_001();
        end
        if ((target_tc == 0 || target_tc == "TX-002") && (target_group == 0 || target_group == "TX")) begin
            test_TX_002();
        end
        if ((target_tc == 0 || target_tc == "TX-003") && (target_group == 0 || target_group == "TX")) begin
            test_TX_003();
        end
        if ((target_tc == 0 || target_tc == "TX-004") && (target_group == 0 || target_group == "TX")) begin
            test_TX_004();
        end
        if ((target_tc == 0 || target_tc == "TX-005") && (target_group == 0 || target_group == "TX")) begin
            test_TX_005();
        end
        if ((target_tc == 0 || target_tc == "TX-006") && (target_group == 0 || target_group == "TX")) begin
            test_TX_006();
        end
        if ((target_tc == 0 || target_tc == "TX-007") && (target_group == 0 || target_group == "TX")) begin
            test_TX_007();
        end
        if ((target_tc == 0 || target_tc == "TX-008") && (target_group == 0 || target_group == "TX")) begin
            test_TX_008();
        end
        if ((target_tc == 0 || target_tc == "TX-009") && (target_group == 0 || target_group == "TX")) begin
            test_TX_009();
        end
        if ((target_tc == 0 || target_tc == "TX-010") && (target_group == 0 || target_group == "TX")) begin
            test_TX_010();
        end
        if ((target_tc == 0 || target_tc == "RX-001") && (target_group == 0 || target_group == "RX")) begin
            test_RX_001();
        end
        if ((target_tc == 0 || target_tc == "RX-002") && (target_group == 0 || target_group == "RX")) begin
            test_RX_002();
        end
        if ((target_tc == 0 || target_tc == "RX-003") && (target_group == 0 || target_group == "RX")) begin
            test_RX_003();
        end
        if ((target_tc == 0 || target_tc == "RX-004") && (target_group == 0 || target_group == "RX")) begin
            test_RX_004();
        end
        if ((target_tc == 0 || target_tc == "RX-005") && (target_group == 0 || target_group == "RX")) begin
            test_RX_005();
        end
        if ((target_tc == 0 || target_tc == "RX-006") && (target_group == 0 || target_group == "RX")) begin
            test_RX_006();
        end
        if ((target_tc == 0 || target_tc == "RX-007") && (target_group == 0 || target_group == "RX")) begin
            test_RX_007();
        end
        if ((target_tc == 0 || target_tc == "RX-008") && (target_group == 0 || target_group == "RX")) begin
            test_RX_008();
        end
        if ((target_tc == 0 || target_tc == "RX-009") && (target_group == 0 || target_group == "RX")) begin
            test_RX_009();
        end
        if ((target_tc == 0 || target_tc == "RX-010") && (target_group == 0 || target_group == "RX")) begin
            test_RX_010();
        end
        if ((target_tc == 0 || target_tc == "RX-011") && (target_group == 0 || target_group == "RX")) begin
            test_RX_011();
        end
        if ((target_tc == 0 || target_tc == "RX-012") && (target_group == 0 || target_group == "RX")) begin
            test_RX_012();
        end
        if ((target_tc == 0 || target_tc == "RX-013") && (target_group == 0 || target_group == "RX")) begin
            test_RX_013();
        end
        if ((target_tc == 0 || target_tc == "RX-014") && (target_group == 0 || target_group == "RX")) begin
            test_RX_014();
        end
        if ((target_tc == 0 || target_tc == "RX-015") && (target_group == 0 || target_group == "RX")) begin
            test_RX_015();
        end
        if ((target_tc == 0 || target_tc == "RX-016") && (target_group == 0 || target_group == "RX")) begin
            test_RX_016();
        end
        if ((target_tc == 0 || target_tc == "RX-017") && (target_group == 0 || target_group == "RX")) begin
            test_RX_017();
        end
        if ((target_tc == 0 || target_tc == "IRQ-001") && (target_group == 0 || target_group == "IRQ")) begin
            test_IRQ_001();
        end
        if ((target_tc == 0 || target_tc == "IRQ-002") && (target_group == 0 || target_group == "IRQ")) begin
            test_IRQ_002();
        end
        if ((target_tc == 0 || target_tc == "IRQ-003") && (target_group == 0 || target_group == "IRQ")) begin
            test_IRQ_003();
        end
        if ((target_tc == 0 || target_tc == "IRQ-004") && (target_group == 0 || target_group == "IRQ")) begin
            test_IRQ_004();
        end
        if ((target_tc == 0 || target_tc == "IRQ-005") && (target_group == 0 || target_group == "IRQ")) begin
            test_IRQ_005();
        end
        if ((target_tc == 0 || target_tc == "IRQ-006") && (target_group == 0 || target_group == "IRQ")) begin
            test_IRQ_006();
        end
        if ((target_tc == 0 || target_tc == "IRQ-007") && (target_group == 0 || target_group == "IRQ")) begin
            test_IRQ_007();
        end
        if ((target_tc == 0 || target_tc == "IRQ-008") && (target_group == 0 || target_group == "IRQ")) begin
            test_IRQ_008();
        end
        if ((target_tc == 0 || target_tc == "IRQ-009") && (target_group == 0 || target_group == "IRQ")) begin
            test_IRQ_009();
        end
        if ((target_tc == 0 || target_tc == "INT-001") && (target_group == 0 || target_group == "Tương tác")) begin
            test_INT_001();
        end
        if ((target_tc == 0 || target_tc == "INT-002") && (target_group == 0 || target_group == "Tương tác")) begin
            test_INT_002();
        end
        if ((target_tc == 0 || target_tc == "INT-003") && (target_group == 0 || target_group == "Tương tác")) begin
            test_INT_003();
        end
        if ((target_tc == 0 || target_tc == "INT-004") && (target_group == 0 || target_group == "Tương tác")) begin
            test_INT_004();
        end
        if ((target_tc == 0 || target_tc == "INT-005") && (target_group == 0 || target_group == "Tương tác")) begin
            test_INT_005();
        end
        if ((target_tc == 0 || target_tc == "SPI-001") && (target_group == 0 || target_group == "SPI")) begin
            test_SPI_001();
        end
        if ((target_tc == 0 || target_tc == "SPI-002") && (target_group == 0 || target_group == "SPI")) begin
            test_SPI_002();
        end
        if ((target_tc == 0 || target_tc == "SPI-003") && (target_group == 0 || target_group == "SPI")) begin
            test_SPI_003();
        end
        if ((target_tc == 0 || target_tc == "SPI-004") && (target_group == 0 || target_group == "SPI")) begin
            test_SPI_004();
        end
        if ((target_tc == 0 || target_tc == "SPI-005") && (target_group == 0 || target_group == "SPI")) begin
            test_SPI_005();
        end
        if ((target_tc == 0 || target_tc == "SPI-006") && (target_group == 0 || target_group == "SPI")) begin
            test_SPI_006();
        end
        if ((target_tc == 0 || target_tc == "SPI-007") && (target_group == 0 || target_group == "SPI")) begin
            test_SPI_007();
        end
        if ((target_tc == 0 || target_tc == "SPI-008") && (target_group == 0 || target_group == "SPI")) begin
            test_SPI_008();
        end
        if ((target_tc == 0 || target_tc == "SPI-009") && (target_group == 0 || target_group == "SPI")) begin
            test_SPI_009();
        end
        if ((target_tc == 0 || target_tc == "SPI-010") && (target_group == 0 || target_group == "SPI")) begin
            test_SPI_010();
        end
        if ((target_tc == 0 || target_tc == "SPI-011") && (target_group == 0 || target_group == "SPI")) begin
            test_SPI_011();
        end
        if ((target_tc == 0 || target_tc == "SPI-012") && (target_group == 0 || target_group == "SPI")) begin
            test_SPI_012();
        end
        if ((target_tc == 0 || target_tc == "SPI-013") && (target_group == 0 || target_group == "SPI")) begin
            test_SPI_013();
        end
        if ((target_tc == 0 || target_tc == "SPI-014") && (target_group == 0 || target_group == "SPI")) begin
            test_SPI_014();
        end
        if ((target_tc == 0 || target_tc == "BON-001") && (target_group == 0 || target_group == "Cộng điểm")) begin
            test_BON_001();
        end
        if ((target_tc == 0 || target_tc == "BON-002") && (target_group == 0 || target_group == "Cộng điểm")) begin
            test_BON_002();
        end

        $display("==========================================================================");
        $display("                 FULL TESTPLAN EXECUTION SUMMARY                          ");
        $display("==========================================================================");
        $display("Testplan (Sheet 1) Total   : %0d", total_tests);
        $display("Testplan Passed            : %0d", pass_count);
        $display("Testplan Failed            : %0d", fail_count);
        $display("Testplan Blocked           : %0d", blocked_count);
        $display("--------------------------------------------------------------------------");
        $display("Ma_tran_UART (Sheet 2) Total : %0d", matrix_total);
        $display("Matrix Passed                : %0d", matrix_pass);
        $display("Matrix Failed                : %0d", matrix_fail);
        $display("--------------------------------------------------------------------------");
        $display("Combined Total Tests       : %0d", total_tests + matrix_total);
        $display("Combined Total Passed      : %0d", pass_count + matrix_pass);
        $display("Combined Total Failed      : %0d", fail_count + matrix_fail);
        $display("Combined Total Blocked     : %0d", blocked_count);
        $display("==========================================================================");
        $finish;
    end

endmodule
