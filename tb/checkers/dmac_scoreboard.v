`timescale 1ns / 1ps

// =============================================================================
// Module: dmac_scoreboard (Independent 256-Byte Shadow RAM & Commit Checker)
// Owner : M5 - Le Quang Huy
// Spec  : docs/verification/01_TEST_MATRIX_T01_T20.md
// =============================================================================

module dmac_scoreboard #(
    parameter ADDR_WIDTH     = 8,
    parameter DATA_WIDTH     = 8,
    parameter LEN_WIDTH      = 8,
    parameter FATAL_ON_ERROR = 1
) (
    input  wire                  clk,
    input  wire                  rst_n,

    // Observed DMAC Master Bus Signals (at DMAC boundary)
    input  wire                  dma_hlda,
    input  wire                  dma_bus_oe,
    input  wire                  dma_rd_n,
    input  wire                  dma_wr_n,
    input  wire [ADDR_WIDTH-1:0] dma_addr,
    input  wire [DATA_WIDTH-1:0] dma_wdata,
    input  wire [DATA_WIDTH-1:0] dma_rdata,
    input  wire                  dma_ready,

    // Live Counters & Error Flags
    output reg  [31:0]           dma_read_commits,
    output reg  [31:0]           dma_write_commits,
    output reg  [31:0]           error_count
);

    localparam MEM_DEPTH = (1 << ADDR_WIDTH);

    // Verification modes for sb_verify_end_of_task
    localparam [1:0] SB_MODE_FULL_COPY     = 2'd0; // Valid LEN > 0 completion
    localparam [1:0] SB_MODE_REJECT_NO_TX  = 2'd1; // LEN=0, RANGE, OVERLAP, BUS_TIMEOUT
    localparam [1:0] SB_MODE_PARTIAL_ABORT = 2'd2; // Mid-transfer MEM_TIMEOUT or rst_n

    reg [DATA_WIDTH-1:0] pre_ram    [0:MEM_DEPTH-1];
    reg [DATA_WIDTH-1:0] exp_ram    [0:MEM_DEPTH-1];
    reg [DATA_WIDTH-1:0] actual_buf [0:MEM_DEPTH-1];

    reg                  task_armed;
    reg                  task_expect_writes;
    reg [ADDR_WIDTH-1:0] armed_src;
    reg [ADDR_WIDTH-1:0] armed_dst;
    reg [LEN_WIDTH:0]    armed_len; // 9-bit zero-extended length

    integer idx;

    initial begin
        dma_read_commits   = 32'd0;
        dma_write_commits  = 32'd0;
        error_count        = 32'd0;
        task_armed         = 1'b0;
        task_expect_writes = 1'b0;
        armed_src          = {ADDR_WIDTH{1'b0}};
        armed_dst          = {ADDR_WIDTH{1'b0}};
        armed_len          = {(LEN_WIDTH+1){1'b0}};
        for (idx = 0; idx < MEM_DEPTH; idx = idx + 1) begin
            pre_ram[idx]    = {DATA_WIDTH{1'b0}};
            exp_ram[idx]    = {DATA_WIDTH{1'b0}};
            actual_buf[idx] = {DATA_WIDTH{1'b0}};
        end
    end

    // Helper to report errors consistently
    task sb_report_error(input [8*120-1:0] msg);
        begin
            error_count = error_count + 32'd1;
            $display("[SCOREBOARD ERROR @ %0t] %0s", $time, msg);
            if (FATAL_ON_ERROR) begin
                $fatal(1, "[SCOREBOARD FATAL] Test aborted due to scoreboard mismatch.");
            end
        end
    endtask

    // 1. Load pre-transfer snapshot byte from actual RAM before START
    task sb_set_pre_byte(
        input [ADDR_WIDTH-1:0] addr,
        input [DATA_WIDTH-1:0] data
    );
        begin
            pre_ram[addr] = data;
            exp_ram[addr] = data;
        end
    endtask

    // 2. Load post-transfer actual byte from RAM before final check
    task sb_set_actual_byte(
        input [ADDR_WIDTH-1:0] addr,
        input [DATA_WIDTH-1:0] data
    );
        begin
            actual_buf[addr] = data;
        end
    endtask

    // 3. Arm scoreboard right before CPU writes COMMAND.START = 1
    task sb_arm_task(
        input [ADDR_WIDTH-1:0] src,
        input [ADDR_WIDTH-1:0] dst,
        input [LEN_WIDTH-1:0]  len,
        input                  expect_valid_writes
    );
        integer k;
        reg [LEN_WIDTH:0] src_end_chk;
        reg [LEN_WIDTH:0] dst_end_chk;
        begin
            dma_read_commits   = 32'd0;
            dma_write_commits  = 32'd0;
            armed_src          = src;
            armed_dst          = dst;
            armed_len          = {1'b0, len};
            task_expect_writes = expect_valid_writes;
            task_armed         = 1'b1;

            // Default expected RAM equals pre-transfer snapshot
            for (k = 0; k < MEM_DEPTH; k = k + 1) begin
                exp_ram[k] = pre_ram[k];
            end

            // Independently compute expected destination bytes for valid tasks
            src_end_chk = {1'b0, src} + {1'b0, len};
            dst_end_chk = {1'b0, dst} + {1'b0, len};
            if (expect_valid_writes && (len > 0) &&
                (src_end_chk <= MEM_DEPTH) && (dst_end_chk <= MEM_DEPTH)) begin
                for (k = 0; k < len; k = k + 1) begin
                    exp_ram[dst + k] = pre_ram[src + k];
                end
            end
        end
    endtask

    // 4. Live Transaction & Bounds Tracking at Rising Clock Edge
    wire dma_active_bus = dma_hlda && dma_bus_oe;
    wire read_accept    = rst_n && dma_active_bus && !dma_rd_n && dma_wr_n && dma_ready;
    wire write_accept   = rst_n && dma_active_bus && !dma_wr_n && dma_rd_n && dma_ready;

    always @(posedge clk) begin
        if (read_accept) begin
            dma_read_commits <= dma_read_commits + 32'd1;
        end

        if (write_accept) begin
            dma_write_commits <= dma_write_commits + 32'd1;

            if (task_armed) begin
                if (!task_expect_writes || (armed_len == 0)) begin
                    $display("[SCOREBOARD @ %0t] Unexpected DMA write to 0x%02h on rejected/zero-len task!",
                             $time, dma_addr);
                    sb_report_error("Write occurred during non-writing task");
                end else if (({1'b0, dma_addr} < {1'b0, armed_dst}) ||
                             ({1'b0, dma_addr} >= ({1'b0, armed_dst} + armed_len))) begin
                    $display("[SCOREBOARD @ %0t] Out-of-bounds DMA write at addr=0x%02h (valid=[0x%02h..0x%02h])",
                             $time, dma_addr, armed_dst, armed_dst + armed_len - 1);
                    sb_report_error("INV-05 Violation: Out-of-bounds RAM write");
                end
            end
        end
    end

    // 5. Full 256-Byte & Transaction Count Verification after Task Ends
    task sb_verify_result(
        input [1:0] check_mode
    );
        integer a;
        integer byte_mismatches;
        reg [DATA_WIDTH-1:0] expected_val;
        begin
            byte_mismatches = 0;
            task_armed      = 1'b0;

            // Check commit counts first
            case (check_mode)
                SB_MODE_FULL_COPY: begin
                    if (dma_read_commits !== {23'd0, armed_len}) begin
                        $display("[SCOREBOARD] Read commits mismatch: got %0d, expected %0d",
                                 dma_read_commits, armed_len);
                        sb_report_error("Read commit count != LEN");
                    end
                    if (dma_write_commits !== {23'd0, armed_len}) begin
                        $display("[SCOREBOARD] Write commits mismatch: got %0d, expected %0d",
                                 dma_write_commits, armed_len);
                        sb_report_error("Write commit count != LEN");
                    end
                end

                SB_MODE_REJECT_NO_TX: begin
                    if (dma_read_commits !== 32'd0 || dma_write_commits !== 32'd0) begin
                        $display("[SCOREBOARD] Rejected/No-op task issued transactions: R=%0d, W=%0d",
                                 dma_read_commits, dma_write_commits);
                        sb_report_error("Transactions occurred on rejected/LEN=0 task");
                    end
                end

                SB_MODE_PARTIAL_ABORT: begin
                    if (dma_write_commits > {23'd0, armed_len}) begin
                        $display("[SCOREBOARD] Aborted task exceeded LEN writes: W=%0d > LEN=%0d",
                                 dma_write_commits, armed_len);
                        sb_report_error("Partial abort write commits exceeded LEN");
                    end
                end

                default: begin
                    sb_report_error("Unknown check_mode in sb_verify_result");
                end
            endcase

            // Compare all 256 bytes of RAM (both destination and protected non-destination)
            for (a = 0; a < MEM_DEPTH; a = a + 1) begin
                if (check_mode == SB_MODE_PARTIAL_ABORT) begin
                    // Prefix [dst .. dst + dma_write_commits - 1] matches src; rest stays pre_ram
                    if ((dma_write_commits > 0) &&
                        (a >= armed_dst) &&
                        (a < (armed_dst + dma_write_commits))) begin
                        expected_val = pre_ram[armed_src + (a - armed_dst)];
                    end else begin
                        expected_val = pre_ram[a];
                    end
                end else if (check_mode == SB_MODE_REJECT_NO_TX) begin
                    expected_val = pre_ram[a];
                end else begin
                    expected_val = exp_ram[a];
                end

                if (actual_buf[a] !== expected_val) begin
                    byte_mismatches = byte_mismatches + 1;
                    $display("[SCOREBOARD] RAM[0x%02h] mismatch: actual=0x%02h, expected=0x%02h",
                             a[ADDR_WIDTH-1:0], actual_buf[a], expected_val);
                end
            end

            if (byte_mismatches > 0) begin
                sb_report_error("256-byte RAM image mismatch detected");
            end
        end
    endtask

endmodule
