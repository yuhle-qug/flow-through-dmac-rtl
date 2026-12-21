`timescale 1ns/1ps

module tb_csr_unit;

    // 1. CLOCK AND RESET

    reg clk = 0;
    reg rst_n = 0;

    always #10 clk = ~clk;

    // 2. CPU INTERFACE

    reg cs_n = 1;
    reg ior_n = 1;
    reg iow_n = 1;

    reg [3:0] ain = 0;
    reg [7:0] dbin_in = 0;

    wire [7:0] dbin_out;
    wire dbin_oe;

    // 3. CONFIGURATION OUTPUTS

    wire cfg_mode;
    wire [7:0] cfg_src;
    wire [7:0] cfg_dst;
    wire [7:0] cfg_len;

    wire task_start_pulse;

    // 4. HARDWARE EVENTS AND STATUS

    reg hw_done_pulse = 0;
    reg hw_err_pulse = 0;
    reg [2:0] hw_err_code = 0;

    wire busy;
    wire done;
    wire error;
    wire [2:0] error_code;
    wire irq;

    // 5. CSR REGISTER MAP

    localparam [3:0] REG_MODE    = 4'h0;
    localparam [3:0] REG_SRC     = 4'h1;
    localparam [3:0] REG_DST     = 4'h3;
    localparam [3:0] REG_LEN     = 4'h4;
    localparam [3:0] REG_COMMAND = 4'h6;
    localparam [3:0] REG_STATUS  = 4'h7;
    localparam [3:0] REG_IRQ_EN  = 4'h8;
    localparam [3:0] REG_ERR     = 4'h9;

    integer passed = 0;
    integer start_count = 0;
    integer i;

    reg [23:0] active_test = "T00";

    // 6. DEVICE UNDER TEST

    Ctrl_reg_file #(
        .ADDR_WIDTH(8),
        .DATA_WIDTH(8),
        .LEN_WIDTH(8)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),

        .cs_n(cs_n),
        .ior_n(ior_n),
        .iow_n(iow_n),

        .ain(ain),
        .dbin_in(dbin_in),
        .dbin_out(dbin_out),
        .dbin_oe(dbin_oe),

        .cfg_mode(cfg_mode),
        .cfg_src(cfg_src),
        .cfg_dst(cfg_dst),
        .cfg_len(cfg_len),

        .task_start_pulse(task_start_pulse),

        .hw_done_pulse(hw_done_pulse),
        .hw_err_pulse(hw_err_pulse),
        .hw_err_code(hw_err_code),

        .busy(busy),
        .done(done),
        .error(error),
        .error_code(error_code),
        .irq(irq)
    );

    // 7. AUTOMATIC CHECKER

    task check_true;
        input condition;
        input [8*96-1:0] message;

        begin
            if (condition !== 1'b1)
                $fatal(
                    1,
                    "FAIL %0s: %0s at time %0t",
                    active_test, message, $time
                );
        end
    endtask

    // 8. CONTINUOUS UNIT MONITOR

    always @(posedge clk) begin
        #1;

        if (!rst_n) begin
            start_count = 0;
        end
        else begin

            if (task_start_pulse === 1'b1)
                start_count = start_count + 1;
            else begin
                check_true(
                    task_start_pulse === 1'b0,
                    "Unknown START pulse"
                );
            end

            check_true(
                !((done === 1'b1) && (error === 1'b1)),
                "DONE and ERROR are both active"
            );

            check_true(
                dbin_oe === (!cs_n && !ior_n && iow_n),
                "Incorrect CPU read output enable"
            );
        end
    end

    // 9. RESET DUT

    task reset_dut;
        begin
            @(negedge clk);

            rst_n = 1'b0;

            cs_n = 1'b1;
            ior_n = 1'b1;
            iow_n = 1'b1;

            ain = 4'h0;
            dbin_in = 8'h00;

            hw_done_pulse = 1'b0;
            hw_err_pulse = 1'b0;
            hw_err_code = 3'd0;

            repeat (2) @(negedge clk);

            rst_n = 1'b1;
        end
    endtask

    // 10. GENERATE CPU WRITE / HARDWARE EVENTS

    task drive_cycle;
        input do_write;
        input [3:0] addr;
        input [7:0] data;
        input done_event;
        input err_event;
        input [2:0] err_value;

        begin
            @(negedge clk);

            cs_n = !do_write;
            iow_n = !do_write;
            ior_n = 1'b1;

            ain = addr;
            dbin_in = data;

            hw_done_pulse = done_event;
            hw_err_pulse = err_event;
            hw_err_code = err_value;

            @(posedge clk);
            #2;

            @(negedge clk);

            cs_n = 1'b1;
            iow_n = 1'b1;

            hw_done_pulse = 1'b0;
            hw_err_pulse = 1'b0;
            hw_err_code = 3'd0;
        end
    endtask

    // 11. CPU WRITE TASK

    task csr_write;
        input [3:0] addr;
        input [7:0] data;

        begin
            drive_cycle(
                1'b1, addr, data,
                1'b0, 1'b0, 3'd0
            );
        end
    endtask

    // 12. CPU READ AND SELF-CHECK

    task csr_read;
        input [3:0] addr;
        input [7:0] expected_data;

        begin
            @(negedge clk);

            cs_n = 1'b0;
            ior_n = 1'b0;
            iow_n = 1'b1;
            ain = addr;

            #1;

            check_true(
                dbin_oe === 1'b1,
                "CSR read output not enabled"
            );

            if (dbin_out !== expected_data)
                $fatal(
                    1,
                    "FAIL %0s: CSR addr=%h expected=%h actual=%h",
                    active_test, addr,
                    expected_data, dbin_out
                );

            @(negedge clk);

            cs_n = 1'b1;
            ior_n = 1'b1;

            #1;

            check_true(
                dbin_oe === 1'b0,
                "CSR read output remains enabled"
            );
        end
    endtask

    // 13. SIMULATED HARDWARE EVENT

    task hw_event;
        input done_event;
        input err_event;
        input [2:0] err_value;

        begin
            drive_cycle(
                1'b0, 4'h0, 8'h00,
                done_event, err_event, err_value
            );
        end
    endtask

    // 14. CONFIGURE A DMA TASK

    task configure;
        input mode;
        input [7:0] src;
        input [7:0] dst;
        input [7:0] len;

        begin
            csr_write(REG_MODE, {7'b0, mode});
            csr_write(REG_SRC, src);
            csr_write(REG_DST, dst);
            csr_write(REG_LEN, len);
        end
    endtask

    // 15. CHECK CONFIGURATION

    task check_config;
        input mode;
        input [7:0] src;
        input [7:0] dst;
        input [7:0] len;

        begin
            check_true(
                (cfg_mode === mode) &&
                (cfg_src === src) &&
                (cfg_dst === dst) &&
                (cfg_len === len),
                "Configuration output mismatch"
            );

            csr_read(REG_MODE, {7'b0, mode});
            csr_read(REG_SRC, src);
            csr_read(REG_DST, dst);
            csr_read(REG_LEN, len);
        end
    endtask


    // 16. CHECK STATUS, ERROR_CODE AND IRQ


    task check_state;
        input [7:0] expected_status;
        input [2:0] expected_code;
        input expected_irq;

        begin
            if ({error, done, busy} !== expected_status[2:0])
                $fatal(
                    1,
                    "FAIL %0s: STATUS expected=%b actual=%b",
                    active_test,
                    expected_status[2:0],
                    {error, done, busy}
                );

            if (error_code !== expected_code)
                $fatal(
                    1,
                    "FAIL %0s: ERROR_CODE expected=%d actual=%d",
                    active_test, expected_code, error_code
                );

            if (irq !== expected_irq)
                $fatal(
                    1,
                    "FAIL %0s: IRQ expected=%b actual=%b",
                    active_test, expected_irq, irq
                );

            csr_read(REG_STATUS, expected_status);
            csr_read(REG_ERR, {5'b0, expected_code});
        end
    endtask


    // 17. CHECK START PULSE


    task command_expect;
        input [7:0] command_data;
        input expected_pulse;

        integer previous_count;

        begin
            previous_count = start_count;

            csr_write(REG_COMMAND, command_data);

            check_true(
                task_start_pulse === expected_pulse,
                "Unexpected START pulse"
            );

            check_true(
                start_count ==
                    previous_count + (expected_pulse ? 1 : 0),
                "Incorrect START pulse count"
            );

            @(posedge clk);
            #2;

            check_true(
                task_start_pulse === 1'b0,
                "START pulse exceeds one clock cycle"
            );

            check_true(
                start_count ==
                    previous_count + (expected_pulse ? 1 : 0),
                "Unexpected repeated START pulse"
            );
        end
    endtask


    // 18. REJECT INVALID CONFIGURATION


    task reject_config;
        input [7:0] src;
        input [7:0] dst;
        input [7:0] len;
        input [2:0] expected_code;

        begin
            configure(1'b0, src, dst, len);

            command_expect(8'h01, 1'b0);

            check_state(
                8'h04,
                expected_code,
                1'b0
            );
        end
    endtask


    // 19. ACCEPT VALID CONFIGURATION


    task accept_config;
        input [7:0] src;
        input [7:0] dst;
        input [7:0] len;

        begin
            configure(1'b0, src, dst, len);

            command_expect(8'h01, 1'b1);

            check_state(8'h01, 3'd0, 1'b0);

            hw_event(1'b1, 1'b0, 3'd0);

            check_state(8'h02, 3'd0, 1'b0);
        end
    endtask


    // 20. TEST RESULT REPORTING


    task begin_test;
        input [23:0] test_id;

        begin
            active_test = test_id;
            reset_dut;
        end
    endtask

    task pass_test;
        input [8*96-1:0] description;

        begin
            passed = passed + 1;

            $display(
                "PASS %0s: %0s",
                active_test, description
            );
        end
    endtask


    // 21. WATCHDOG


    initial begin
        #100000;

        $fatal(
            1,
            "FAIL %0s: Simulation watchdog timeout",
            active_test
        );
    end


    // 22. OFFICIAL UNIT TEST SEQUENCE


    initial begin

        $display("========================================");
        $display("DMAC CSR UNIT TEST - M2");
        $display("========================================");

        // ------------------------------------------------
        // T01: Reset and CSR readback
        // ------------------------------------------------

        begin_test("T01");

        for (i = 0; i < 16; i = i + 1)
            csr_read(i[3:0], 8'h00);

        check_state(8'h00, 3'd0, 1'b0);

        check_true(
            task_start_pulse === 1'b0,
            "START active after reset"
        );

        configure(1'b1, 8'd16, 8'd48, 8'd5);
        csr_write(REG_IRQ_EN, 8'h03);

        check_config(1'b1, 8'd16, 8'd48, 8'd5);
        csr_read(REG_IRQ_EN, 8'h03);

        command_expect(8'h00, 1'b0);
        csr_read(REG_COMMAND, 8'h00);

        reset_dut;

        for (i = 0; i < 16; i = i + 1)
            csr_read(i[3:0], 8'h00);

        check_state(8'h00, 3'd0, 1'b0);

        check_true(
            start_count == 0,
            "Unexpected START after reset"
        );

        pass_test("Reset and CSR readback");

        // ------------------------------------------------
        // T02: LEN = 0 in both transfer modes
        // ------------------------------------------------

        begin_test("T02");

        for (i = 0; i < 2; i = i + 1) begin

            configure(
                i[0],
                8'd255,
                8'd255,
                8'd0
            );

            csr_read(REG_MODE, {7'b0, i[0]});

            command_expect(8'h01, 1'b0);

            check_state(
                8'h02,
                3'd0,
                1'b0
            );

        end

        check_true(
            start_count == 0,
            "Zero-length task generated START"
        );

        pass_test("LEN=0 in Burst and Cycle Stealing");

        // ------------------------------------------------
        // T06: RANGE and valid memory boundaries
        // ------------------------------------------------

        begin_test("T06");

        // Source overflow
        reject_config(
            8'd250, 8'd20, 8'd10, 3'd1
        );

        // Destination overflow
        reject_config(
            8'd0, 8'd200, 8'd60, 3'd1
        );

        // RANGE must take priority over OVERLAP
        reject_config(
            8'd250, 8'd250, 8'd10, 3'd1
        );

        // Valid boundary: end address = 256 exclusive
        accept_config(
            8'd0, 8'd128, 8'd128
        );

        // Reverse direction
        accept_config(
            8'd128, 8'd0, 8'd128
        );

        // Last byte of memory is valid
        accept_config(
            8'd255, 8'd0, 8'd1
        );

        check_true(
            start_count == 3,
            "Incorrect number of valid START pulses"
        );

        pass_test("9-bit RANGE and valid boundaries");

        // ------------------------------------------------
        // T07: OVERLAP rejection
        // ------------------------------------------------

        begin_test("T07");

        reject_config(
            8'd32, 8'd40, 8'd16, 3'd2
        );

        reject_config(
            8'd40, 8'd32, 8'd16, 3'd2
        );

        reject_config(
            8'd50, 8'd50, 8'd1, 3'd2
        );

        check_true(
            start_count == 0,
            "Overlapping task generated START"
        );

        // Adjacent intervals must be accepted
        accept_config(
            8'd32, 8'd48, 8'd16
        );

        check_true(
            start_count == 1,
            "Adjacent intervals rejected"
        );

        pass_test("OVERLAP rejection and adjacent ranges");

        // ------------------------------------------------
        // T16: BUSY protection
        // ------------------------------------------------

        begin_test("T16");

        configure(
            1'b1,
            8'd16,
            8'd48,
            8'd5
        );

        csr_write(REG_IRQ_EN, 8'h03);

        command_expect(8'h01, 1'b1);

        check_state(8'h01, 3'd0, 1'b0);

        // Attempt to modify configuration while BUSY
        csr_write(REG_MODE, 8'h00);
        csr_write(REG_SRC, 8'd200);
        csr_write(REG_DST, 8'd210);
        csr_write(REG_LEN, 8'd11);
        csr_write(REG_IRQ_EN, 8'h00);

        // Configuration must remain unchanged
        check_config(
            1'b1,
            8'd16,
            8'd48,
            8'd5
        );

        csr_read(REG_IRQ_EN, 8'h03);

        // Repeated START must be ignored
        command_expect(8'h01, 1'b0);

        check_true(
            start_count == 1,
            "Repeated START while BUSY"
        );

        // BUSY must not be writable through STATUS
        csr_write(REG_STATUS, 8'hFF);

        check_state(8'h01, 3'd0, 1'b0);

        // Complete the original task
        hw_event(1'b1, 1'b0, 3'd0);

        check_state(8'h02, 3'd0, 1'b1);

        check_config(
            1'b1,
            8'd16,
            8'd48,
            8'd5
        );

        // Configuration is writable again after completion
        configure(
            1'b0,
            8'd20,
            8'd80,
            8'd8
        );

        check_config(
            1'b0,
            8'd20,
            8'd80,
            8'd8
        );

        pass_test("Write and START ignored while BUSY");

        // ------------------------------------------------
        // T18: IRQ, W1C and same-edge priority
        // ------------------------------------------------

        begin_test("T18");

        configure(1'b0, 8'd16, 8'd48, 8'd5);

        // DONE interrupt disabled
        csr_write(REG_IRQ_EN, 8'h00);

        command_expect(8'h01, 1'b1);

        hw_event(1'b1, 1'b0, 3'd0);

        check_state(8'h02, 3'd0, 1'b0);

        // Enable DONE interrupt
        csr_write(REG_IRQ_EN, 8'h01);

        check_state(8'h02, 3'd0, 1'b1);

        // Writing zero must preserve sticky DONE
        csr_write(REG_STATUS, 8'h00);

        check_state(8'h02, 3'd0, 1'b1);

        // Clearing ERROR must not clear DONE
        csr_write(REG_STATUS, 8'h04);

        check_state(8'h02, 3'd0, 1'b1);

        // Clear DONE and deassert IRQ
        csr_write(REG_STATUS, 8'h02);

        check_state(8'h00, 3'd0, 1'b0);

        // ERROR interrupt disabled
        command_expect(8'h01, 1'b1);

        hw_event(1'b0, 1'b1, 3'd4);

        check_state(8'h04, 3'd4, 1'b0);

        // Enable ERROR interrupt
        csr_write(REG_IRQ_EN, 8'h02);

        check_state(8'h04, 3'd4, 1'b1);

        // Writing zero must preserve ERROR and ERROR_CODE
        csr_write(REG_STATUS, 8'h00);

        check_state(8'h04, 3'd4, 1'b1);

        // Clearing DONE must not clear ERROR
        csr_write(REG_STATUS, 8'h02);

        check_state(8'h04, 3'd4, 1'b1);

        // Clear ERROR and ERROR_CODE
        csr_write(REG_STATUS, 8'h04);

        check_state(8'h00, 3'd0, 1'b0);

        // Enable both interrupt sources
        csr_write(REG_IRQ_EN, 8'h03);

        // Same-edge DONE priority
        command_expect(8'h01, 1'b1);

        drive_cycle(
            1'b1, REG_STATUS, 8'h02,
            1'b1, 1'b0, 3'd0
        );

        check_state(8'h02, 3'd0, 1'b1);

        csr_write(REG_STATUS, 8'h02);

        check_state(8'h00, 3'd0, 1'b0);

        // Same-edge ERROR priority: BUS_TIMEOUT
        command_expect(8'h01, 1'b1);

        drive_cycle(
            1'b1, REG_STATUS, 8'h04,
            1'b0, 1'b1, 3'd3
        );

        check_state(8'h04, 3'd3, 1'b1);

        csr_write(REG_STATUS, 8'h04);

        check_state(8'h00, 3'd0, 1'b0);

        // Same-edge ERROR priority: MEM_TIMEOUT
        command_expect(8'h01, 1'b1);

        drive_cycle(
            1'b1, REG_STATUS, 8'h04,
            1'b0, 1'b1, 3'd4
        );

        check_state(8'h04, 3'd4, 1'b1);

        csr_write(REG_STATUS, 8'h06);

        check_state(8'h00, 3'd0, 1'b0);

        pass_test("IRQ mask, W1C and same-edge priority");

        // ------------------------------------------------
        // T20: Reserved addresses and reserved bits
        // ------------------------------------------------

        begin_test("T20");

        // Check writable bits and reserved-bit masking
        csr_write(REG_MODE, 8'hFF);
        csr_write(REG_SRC, 8'hFF);
        csr_write(REG_DST, 8'hFF);
        csr_write(REG_LEN, 8'hFF);
        csr_write(REG_IRQ_EN, 8'hFF);

        check_config(
            1'b1,
            8'hFF,
            8'hFF,
            8'hFF
        );

        csr_read(REG_IRQ_EN, 8'h03);

        // COMMAND reserved bits must not cause START
        command_expect(8'hFE, 1'b0);

        csr_read(REG_COMMAND, 8'h00);

        check_state(8'h00, 3'd0, 1'b0);

        // Prepare a valid task
        configure(
            1'b1,
            8'd16,
            8'd48,
            8'd5
        );

        // START bit is 1; reserved bits must be ignored
        command_expect(8'hFF, 1'b1);

        csr_read(REG_COMMAND, 8'h00);

        hw_event(1'b0, 1'b1, 3'd4);

        check_state(8'h04, 3'd4, 1'b1);

        // Write and read all reserved CSR addresses
        for (i = 0; i < 16; i = i + 1) begin

            if ((i == 2) || (i == 5) || (i >= 10)) begin

                csr_write(i[3:0], 8'hFF);

                csr_read(i[3:0], 8'h00);

            end

        end

        // ERROR_CODE is read-only
        csr_write(REG_ERR, 8'hFF);

        // Write reserved STATUS bits and BUSY bit
        // without clearing DONE or ERROR
        csr_write(REG_STATUS, 8'hF9);

        check_state(8'h04, 3'd4, 1'b1);

        // Reserved writes must not change configuration
        check_config(
            1'b1,
            8'd16,
            8'd48,
            8'd5
        );

        csr_read(REG_IRQ_EN, 8'h03);

        check_true(
            start_count == 1,
            "Reserved write generated unexpected START"
        );

        // Only W1C bits may affect STATUS
        csr_write(REG_STATUS, 8'hFF);

        check_state(8'h00, 3'd0, 1'b0);

        pass_test("Reserved CSR read-zero and write-ignore");

        // ------------------------------------------------
        // FINAL RESULT
        // ------------------------------------------------

        check_true(
            passed == 7,
            "Incomplete official unit test sequence"
        );

        $display("========================================");
        $display(
            "ALL CSR UNIT TESTS PASSED: %0d/7",
            passed
        );
        $display("========================================");

        $finish;

    end

endmodule