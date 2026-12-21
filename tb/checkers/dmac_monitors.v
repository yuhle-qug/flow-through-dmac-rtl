`timescale 1ns / 1ps

// =============================================================================
// Module: dmac_monitors (Continuous Clock-Edge Checker for INV-01 .. INV-07)
// Owner : M5 - Le Quang Huy
// Spec  : docs/verification/01_TEST_MATRIX_T01_T20.md (Section 1)
// =============================================================================

module dmac_monitors #(
    parameter ADDR_WIDTH     = 8,
    parameter DATA_WIDTH     = 8,
    parameter LEN_WIDTH      = 8,
    parameter FATAL_ON_ERROR = 1
) (
    input  wire                  clk,
    input  wire                  rst_n,

    // Bus Ownership & Arbitration Signals
    input  wire                  cpu_grant,
    input  wire                  dma_hreq,
    input  wire                  dma_hlda,
    input  wire                  dma_bus_oe,

    // DMAC Memory Bus Signals
    input  wire                  dma_rd_n,
    input  wire                  dma_wr_n,
    input  wire [ADDR_WIDTH-1:0] dma_addr,
    input  wire [DATA_WIDTH-1:0] dma_wdata,
    input  wire                  dma_ready,

    // Internal/Status Coordination Signals for Protocol Invariants
    input  wire                  core_req_valid,
    input  wire                  core_bus_granted,
    input  wire                  task_start_pulse,
    input  wire                  abort_pulse,      // bus_timeout_pulse | mem_timeout_pulse
    input  wire                  status_done,
    input  wire                  status_error,

    // Optional Active Task Bounds Window (for INV-05 & INV-06)
    input  wire                  bounds_check_en,
    input  wire [ADDR_WIDTH-1:0] exp_dst,
    input  wire [LEN_WIDTH-1:0]  exp_len,

    // Diagnostic Outputs
    output reg  [31:0]           violation_count,
    output reg  [3:0]            last_failed_inv
);

    // State trackers for multi-cycle invariants
    reg                  stalled_q;
    reg                  prev_rd_n;
    reg                  prev_wr_n;
    reg [ADDR_WIDTH-1:0] prev_addr;
    reg [DATA_WIDTH-1:0] prev_wdata;

    reg                  has_buffered_word;
    reg [31:0]           task_write_cnt;
    reg                  done_q;
    reg                  late_commit_guard;
    reg                  in_reset_seen;

    initial begin
        violation_count   = 32'd0;
        last_failed_inv   = 4'd0;
        stalled_q         = 1'b0;
        prev_rd_n         = 1'b1;
        prev_wr_n         = 1'b1;
        prev_addr         = {ADDR_WIDTH{1'b0}};
        prev_wdata        = {DATA_WIDTH{1'b0}};
        has_buffered_word = 1'b0;
        task_write_cnt    = 32'd0;
        done_q            = 1'b0;
        late_commit_guard = 1'b0;
        in_reset_seen     = 1'b0;
    end

    task flag_invariant(
        input [3:0]        inv_id,
        input [8*120-1:0]  detail
    );
        begin
            violation_count = violation_count + 32'd1;
            last_failed_inv = inv_id;
            $display("[MONITOR INV-0%0d FAIL @ %0t] %0s", inv_id, $time, detail);
            if (FATAL_ON_ERROR) begin
                $fatal(1, "[MONITOR FATAL] Stopped on INV-0%0d violation.", inv_id);
            end
        end
    endtask

    wire dma_req_active = (!dma_rd_n) || (!dma_wr_n);
    wire dma_read_acc   = dma_hlda && dma_bus_oe && !dma_rd_n && dma_wr_n && dma_ready;
    wire dma_write_acc  = dma_hlda && dma_bus_oe && !dma_wr_n && dma_rd_n && dma_ready;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            stalled_q         <= 1'b0;
            has_buffered_word <= 1'b0;
            task_write_cnt    <= 32'd0;
            done_q            <= 1'b0;
            in_reset_seen     <= 1'b1;
            late_commit_guard <= 1'b1; // Arm INV-07 guard after any reset assertion
        end else begin
            // -----------------------------------------------------------------
            // INV-01: DMA only drives memory requests when granted bus ownership
            //         (and never asserts mem_rd_n and mem_wr_n simultaneously)
            // -----------------------------------------------------------------
            if (!dma_rd_n && !dma_wr_n) begin
                flag_invariant(4'd1, "DMAC asserted mem_rd_n=0 and mem_wr_n=0 simultaneously");
            end
            if (dma_req_active && !(dma_hlda && dma_bus_oe)) begin
                flag_invariant(4'd1, "DMAC drove memory request without bus ownership (hlda && bus_oe)");
            end
            if (core_req_valid && !core_bus_granted) begin
                flag_invariant(4'd1, "Core asserted req_valid=1 while bus_granted=0 (failed to yield bus)");
            end

            // -----------------------------------------------------------------
            // INV-02: At most one bus master owns the shared bus at any cycle
            // -----------------------------------------------------------------
            if (cpu_grant && dma_hlda) begin
                flag_invariant(4'd2, "Both cpu_grant and dma_hlda asserted in the same cycle");
            end

            // -----------------------------------------------------------------
            // INV-07: Zero late-commit / late-request after reset or timeout
            //         (Cleared when a new valid task_start_pulse launches)
            // -----------------------------------------------------------------
            if (task_start_pulse) begin
                late_commit_guard <= 1'b0;
                in_reset_seen     <= 1'b0;
                task_write_cnt    <= 32'd0;
                has_buffered_word <= 1'b0;
            end else begin
                if (late_commit_guard && dma_req_active) begin
                    flag_invariant(4'd7, "Late memory request/commit observed after reset or timeout abort");
                end
                if (abort_pulse) begin
                    late_commit_guard <= 1'b1;
                    has_buffered_word <= 1'b0;
                end
            end

            // -----------------------------------------------------------------
            // INV-03: Wait-state signal stability while stalled (!dma_ready)
            // -----------------------------------------------------------------
            if (stalled_q && !abort_pulse && !late_commit_guard) begin
                if ((dma_rd_n !== prev_rd_n) ||
                    (dma_wr_n !== prev_wr_n) ||
                    (dma_addr !== prev_addr) ||
                    (!prev_wr_n && (dma_wdata !== prev_wdata))) begin
                    flag_invariant(4'd3, "Request control/address/wdata mutated during wait-state stall");
                end
            end

            // Update stall tracker for next rising edge
            if (dma_hlda && dma_bus_oe && dma_req_active && !dma_ready && !abort_pulse) begin
                stalled_q  <= 1'b1;
                prev_rd_n  <= dma_rd_n;
                prev_wr_n  <= dma_wr_n;
                prev_addr  <= dma_addr;
                prev_wdata <= dma_wdata;
            end else begin
                stalled_q  <= 1'b0;
            end

            // -----------------------------------------------------------------
            // INV-04: Read-to-Write Flow-Through Pairing
            // -----------------------------------------------------------------
            if (!abort_pulse && !late_commit_guard) begin
                if (dma_read_acc) begin
                    if (has_buffered_word) begin
                        flag_invariant(4'd4, "Two consecutive DMA read commits without an intervening write");
                    end else begin
                        has_buffered_word <= 1'b1;
                    end
                end
                if (dma_write_acc) begin
                    if (!has_buffered_word) begin
                        flag_invariant(4'd4, "DMA write commit occurred without a preceding read commit");
                    end else begin
                        has_buffered_word <= 1'b0;
                    end
                    task_write_cnt <= task_write_cnt + 32'd1;
                end
            end

            // -----------------------------------------------------------------
            // INV-05: Destination Bounds Guard on Write Commit
            // -----------------------------------------------------------------
            if (dma_write_acc && bounds_check_en) begin
                if ((exp_len == 0) ||
                    ({1'b0, dma_addr} < {1'b0, exp_dst}) ||
                    ({1'b0, dma_addr} >= ({1'b0, exp_dst} + {1'b0, exp_len}))) begin
                    flag_invariant(4'd5, "DMA write commit fell outside destination [DST..DST+LEN-1]");
                end
            end

            // -----------------------------------------------------------------
            // INV-06: DONE / ERROR Mutual Exclusion & Exact Commit Count on DONE
            // -----------------------------------------------------------------
            if (status_done && status_error) begin
                flag_invariant(4'd6, "STATUS.DONE and STATUS.ERROR asserted simultaneously");
            end
            if (!done_q && status_done && bounds_check_en) begin
                if (task_write_cnt !== {24'd0, exp_len}) begin
                    flag_invariant(4'd6, "STATUS.DONE rose before completing exactly LEN write commits");
                end
            end
            done_q <= status_done;
        end
    end

endmodule
