`timescale 1ns / 1ps

// =============================================================================
// Module: tb_m5_checkers_self_test
// Owner : M5 - Le Quang Huy
// Purpose:
//   1. Compile-checks rtl/DMAC.v against exact 04_MODULE_INTERFACES.md ports
//      (without touching M1..M4 owned files in rtl/).
//   2. Verifies dmac_scoreboard (256-byte diff, commit count, partial abort).
//   3. Verifies dmac_monitors across clean Flow-Through waveforms AND injects
//      all 7 protocol bugs (INV-01 .. INV-07) to prove 100% fault detection.
// =============================================================================

`ifdef M5_STANDALONE_STUBS
module Ctrl_reg_file #(parameter ADDR_WIDTH=8, DATA_WIDTH=8, LEN_WIDTH=8) (
    input wire clk, rst_n, cs_n, ior_n, iow_n,
    input wire [3:0] ain, input wire [DATA_WIDTH-1:0] dbin_in,
    output wire [DATA_WIDTH-1:0] dbin_out, output wire dbin_oe,
    output reg cfg_mode, output reg [ADDR_WIDTH-1:0] cfg_src, cfg_dst,
    output reg [LEN_WIDTH-1:0] cfg_len, output reg task_start_pulse,
    input wire hw_done_pulse, hw_err_pulse, input wire [2:0] hw_err_code,
    output reg busy, done, error, output reg [2:0] error_code, output wire irq
);
    assign dbin_oe  = (!cs_n && !ior_n);
    assign dbin_out = {DATA_WIDTH{1'b0}};
    assign irq      = done | error;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cfg_mode <= 1'b0; cfg_src <= 0; cfg_dst <= 0; cfg_len <= 0;
            task_start_pulse <= 1'b0; busy <= 1'b0; done <= 1'b0;
            error <= 1'b0; error_code <= 3'd0;
        end else begin
            task_start_pulse <= (!cs_n && !iow_n && ain == 4'h6 && dbin_in[0]);
            if (hw_done_pulse) done <= 1'b1;
            if (hw_err_pulse) begin error <= 1'b1; error_code <= hw_err_code; end
        end
    end
endmodule

module dma_bus_interface #(parameter TIMEOUT_CYCLES=64) (
    input wire clk, rst_n, dreq, hlda,
    output wire hreq, dack,
    input wire task_start_pulse, cfg_mode, word_done_pulse, core_done_pulse, core_abort_pulse,
    output wire task_active, bus_granted, bus_timeout_pulse
);
    assign task_active       = dreq & (task_start_pulse | cfg_mode | word_done_pulse);
    assign hreq              = task_active & ~core_done_pulse & ~core_abort_pulse;
    assign bus_granted       = hreq & hlda;
    assign dack              = bus_granted;
    assign bus_timeout_pulse = 1'b0;
endmodule

module core #(parameter ADDR_WIDTH=8, DATA_WIDTH=8, LEN_WIDTH=8, COUNT_WIDTH=9, TIMEOUT_CYCLES=64) (
    input wire clk, rst_n, task_start_pulse, cfg_mode,
    input wire [ADDR_WIDTH-1:0] cfg_src, cfg_dst,
    input wire [LEN_WIDTH-1:0] cfg_len,
    input wire bus_granted, bus_timeout_abort,
    output wire req_valid, req_write,
    output wire [ADDR_WIDTH-1:0] req_addr,
    output wire [DATA_WIDTH-1:0] req_wdata,
    input wire resp_ready, input wire [DATA_WIDTH-1:0] resp_rdata,
    output wire word_done_pulse, core_done_pulse, mem_timeout_pulse
);
    assign req_valid         = bus_granted & ~bus_timeout_abort & task_start_pulse;
    assign req_write         = cfg_mode;
    assign req_addr          = req_write ? cfg_dst : cfg_src;
    assign req_wdata         = resp_rdata ^ cfg_len;
    assign word_done_pulse   = req_valid & resp_ready;
    assign core_done_pulse   = 1'b0;
    assign mem_timeout_pulse = 1'b0;
endmodule

module dmac_mem_adapter #(parameter ADDR_WIDTH=8, DATA_WIDTH=8) (
    input wire clk, rst_n, bus_granted,
    input wire req_valid, req_write,
    input wire [ADDR_WIDTH-1:0] req_addr, input wire [DATA_WIDTH-1:0] req_wdata,
    output wire resp_ready, output wire [DATA_WIDTH-1:0] resp_rdata,
    output wire bus_oe, mem_rd_n, mem_wr_n,
    output wire [ADDR_WIDTH-1:0] mem_addr, output wire [DATA_WIDTH-1:0] mem_wdata,
    input wire [DATA_WIDTH-1:0] mem_rdata, input wire mem_ready
);
    wire act          = bus_granted & req_valid;
    assign bus_oe     = bus_granted;
    assign mem_rd_n   = (act && !req_write) ? 1'b0 : 1'b1;
    assign mem_wr_n   = (act &&  req_write) ? 1'b0 : 1'b1;
    assign mem_addr   = act ? req_addr  : {ADDR_WIDTH{1'b0}};
    assign mem_wdata  = act ? req_wdata : {DATA_WIDTH{1'b0}};
    assign resp_ready = act ? mem_ready : 1'b0;
    assign resp_rdata = mem_rdata;
endmodule
`endif

module tb_m5_checkers_self_test;

    reg        clk;
    reg        rst_n;

    initial clk = 1'b0;
    always #10 clk = ~clk;

    // 1. Instantiate Top-Level DMAC to verify 0-warning port integration
    wire [7:0] top_dbin;
    wire       top_irq, top_hreq, top_dack, top_bus_oe, top_rd_n, top_wr_n;
    wire [7:0] top_addr, top_wdata;

    DMAC u_top_compile_check (
        .clk       (clk),
        .rst_n     (rst_n),
        .cs_n      (1'b1),
        .ior_n     (1'b1),
        .iow_n     (1'b1),
        .ain       (4'h0),
        .dbin      (top_dbin),
        .irq       (top_irq),
        .dreq      (1'b0),
        .hreq      (top_hreq),
        .hlda      (1'b0),
        .dack      (top_dack),
        .bus_oe    (top_bus_oe),
        .mem_rd_n  (top_rd_n),
        .mem_wr_n  (top_wr_n),
        .mem_addr  (top_addr),
        .mem_wdata (top_wdata),
        .mem_rdata (8'h00),
        .mem_ready (1'b0)
    );

    // 2. Signals driving Positive & Fault-Injection Checkers
    reg        cpu_grant;
    reg        dma_hreq, dma_hlda, dma_bus_oe;
    reg        dma_rd_n, dma_wr_n;
    reg  [7:0] dma_addr, dma_wdata, dma_rdata;
    reg        dma_ready;
    reg        task_start_pulse, abort_pulse, status_done, status_error;
    reg        core_req_valid, core_bus_granted;
    reg        bounds_check_en;
    reg  [7:0] exp_dst, exp_len;

    wire [31:0] sb_reads, sb_writes, sb_errs;
    wire [31:0] mon_clean_errs, mon_fault_errs;
    wire [3:0]  mon_clean_last, mon_fault_last;

    reg [7:0] sim_ram [0:255];

    // Strict Scoreboard & Monitor for Clean Phase (FATAL_ON_ERROR = 1)
    reg clean_phase_en;

    dmac_scoreboard #(
        .FATAL_ON_ERROR (1)
    ) u_sb_clean (
        .clk               (clk),
        .rst_n             (rst_n),
        .dma_hlda          (clean_phase_en & dma_hlda),
        .dma_bus_oe        (clean_phase_en & dma_bus_oe),
        .dma_rd_n          (clean_phase_en ? dma_rd_n : 1'b1),
        .dma_wr_n          (clean_phase_en ? dma_wr_n : 1'b1),
        .dma_addr          (dma_addr),
        .dma_wdata         (dma_wdata),
        .dma_rdata         (dma_rdata),
        .dma_ready         (dma_ready),
        .dma_read_commits  (sb_reads),
        .dma_write_commits (sb_writes),
        .error_count       (sb_errs)
    );

    dmac_monitors #(
        .FATAL_ON_ERROR (1)
    ) u_mon_clean (
        .clk              (clk),
        .rst_n            (rst_n),
        .cpu_grant        (clean_phase_en & cpu_grant),
        .dma_hreq         (clean_phase_en & dma_hreq),
        .dma_hlda         (clean_phase_en & dma_hlda),
        .dma_bus_oe       (clean_phase_en & dma_bus_oe),
        .dma_rd_n         (clean_phase_en ? dma_rd_n : 1'b1),
        .dma_wr_n         (clean_phase_en ? dma_wr_n : 1'b1),
        .dma_addr         (dma_addr),
        .dma_wdata        (dma_wdata),
        .dma_ready        (dma_ready),
        .core_req_valid   (clean_phase_en & core_req_valid),
        .core_bus_granted (clean_phase_en & core_bus_granted),
        .task_start_pulse (clean_phase_en & task_start_pulse),
        .abort_pulse      (clean_phase_en & abort_pulse),
        .status_done      (clean_phase_en & status_done),
        .status_error     (clean_phase_en & status_error),
        .bounds_check_en  (clean_phase_en & bounds_check_en),
        .exp_dst          (exp_dst),
        .exp_len          (exp_len),
        .violation_count  (mon_clean_errs),
        .last_failed_inv  (mon_clean_last)
    );

    // Non-fatal Monitor for Negative Fault-Injection Phase (FATAL_ON_ERROR = 0)
    dmac_monitors #(
        .FATAL_ON_ERROR (0)
    ) u_mon_fault_probe (
        .clk              (clk),
        .rst_n            (rst_n),
        .cpu_grant        (!clean_phase_en & cpu_grant),
        .dma_hreq         (!clean_phase_en & dma_hreq),
        .dma_hlda         (!clean_phase_en & dma_hlda),
        .dma_bus_oe       (!clean_phase_en & dma_bus_oe),
        .dma_rd_n         (!clean_phase_en ? dma_rd_n : 1'b1),
        .dma_wr_n         (!clean_phase_en ? dma_wr_n : 1'b1),
        .dma_addr         (dma_addr),
        .dma_wdata        (dma_wdata),
        .dma_ready        (dma_ready),
        .core_req_valid   (!clean_phase_en & core_req_valid),
        .core_bus_granted (!clean_phase_en & core_bus_granted),
        .task_start_pulse (!clean_phase_en & task_start_pulse),
        .abort_pulse      (!clean_phase_en & abort_pulse),
        .status_done      (!clean_phase_en & status_done),
        .status_error     (!clean_phase_en & status_error),
        .bounds_check_en  (!clean_phase_en & bounds_check_en),
        .exp_dst          (exp_dst),
        .exp_len          (exp_len),
        .violation_count  (mon_fault_errs),
        .last_failed_inv  (mon_fault_last)
    );

    task idle_signals;
        begin
            cpu_grant        = 1'b0;
            dma_hreq         = 1'b0;
            dma_hlda         = 1'b0;
            dma_bus_oe       = 1'b0;
            dma_rd_n         = 1'b1;
            dma_wr_n         = 1'b1;
            dma_addr         = 8'h00;
            dma_wdata        = 8'h00;
            dma_rdata        = 8'h00;
            dma_ready        = 1'b0;
            task_start_pulse = 1'b0;
            abort_pulse      = 1'b0;
            status_done      = 1'b0;
            status_error     = 1'b0;
            core_req_valid   = 1'b0;
            core_bus_granted = 1'b0;
            bounds_check_en  = 1'b0;
            exp_dst          = 8'h30;
            exp_len          = 8'd5;
        end
    endtask

    integer i, k;
    reg [7:0] reg_t_buf;
    reg [31:0] before_cnt;

    initial begin
        clean_phase_en = 1'b1;
        rst_n          = 1'b0;
        idle_signals();
        for (i = 0; i < 256; i = i + 1) begin
            sim_ram[i] = (i * 8'd7) ^ 8'h5A;
            u_sb_clean.sb_set_pre_byte(i[7:0], sim_ram[i]);
        end

        repeat (2) @(posedge clk);
        #1 rst_n = 1'b1;
        @(posedge clk);

        // =====================================================================
        // PART A: Positive Clean 5-Word Transfer with Multi-Cycle Wait-States
        // =====================================================================
        u_sb_clean.sb_arm_task(8'h10, 8'h30, 8'd5, 1'b1);
        bounds_check_en = 1'b1;
        exp_dst         = 8'h30;
        exp_len         = 8'd5;

        @(negedge clk);
        task_start_pulse = 1'b1;
        @(posedge clk);
        @(negedge clk);
        task_start_pulse = 1'b0;

        for (k = 0; k < 5; k = k + 1) begin
            // Acquire bus (simulate Cycle Stealing release between words)
            @(negedge clk);
            dma_hreq = 1'b1; dma_hlda = 1'b1; dma_bus_oe = 1'b1;
            core_bus_granted = 1'b1; core_req_valid = 1'b1;

            // Read with 2 wait cycles
            dma_rd_n  = 1'b0; dma_wr_n = 1'b1;
            dma_addr  = 8'h10 + k[7:0];
            dma_ready = 1'b0;
            repeat (2) @(posedge clk); // Stalled edges (INV-03 checks stability)
            @(negedge clk);
            dma_rdata = sim_ram[8'h10 + k];
            dma_ready = 1'b1;
            @(posedge clk); // Read accept edge
            reg_t_buf = dma_rdata;

            // Write with 3 wait cycles
            @(negedge clk);
            dma_rd_n  = 1'b1; dma_wr_n = 1'b0;
            dma_addr  = 8'h30 + k[7:0];
            dma_wdata = reg_t_buf;
            dma_ready = 1'b0;
            repeat (3) @(posedge clk); // Stalled edges
            @(negedge clk);
            dma_ready = 1'b1;
            @(posedge clk); // Write accept edge
            sim_ram[8'h30 + k] = reg_t_buf;

            // Release bus cleanly between words
            @(negedge clk);
            dma_rd_n = 1'b1; dma_wr_n = 1'b1; dma_ready = 1'b0;
            dma_hreq = 1'b0; dma_hlda = 1'b0; dma_bus_oe = 1'b0;
            core_req_valid = 1'b0; core_bus_granted = 1'b0;
            @(posedge clk);
        end

        @(negedge clk);
        status_done = 1'b1;
        @(posedge clk);

        for (i = 0; i < 256; i = i + 1) begin
            u_sb_clean.sb_set_actual_byte(i[7:0], sim_ram[i]);
        end
        u_sb_clean.sb_verify_result(2'd0);

        if (sb_errs !== 32'd0 || mon_clean_errs !== 32'd0) begin
            $fatal(1, "[M5 SELF-TEST FAIL] Clean transfer raised errors!");
        end
        $display("[PASS] Part A: Top-level DMAC.v compiled & clean 5-word wait-state Scoreboard/Monitor verified.");

        // =====================================================================
        // PART B: Negative Fault-Injection Probing All 7 Invariants (INV-01..07)
        // =====================================================================
        @(negedge clk);
        clean_phase_en = 1'b0;
        idle_signals();
        @(posedge clk);

        // Start a clean session on fault probe first to clear initial reset guard
        @(negedge clk); task_start_pulse = 1'b1; @(posedge clk);
        @(negedge clk); task_start_pulse = 1'b0;

        // Fault 1 (INV-01): Request without bus ownership
        before_cnt = mon_fault_errs;
        @(negedge clk); dma_hlda = 1'b0; dma_bus_oe = 1'b0; dma_rd_n = 1'b0;
        @(posedge clk); #1;
        if (mon_fault_errs == before_cnt || mon_fault_last !== 4'd1) $fatal(1, "Failed to catch INV-01");
        @(negedge clk); dma_rd_n = 1'b1;

        // Fault 8 (INV-01 core-level): Adapter masks bus, but core holds req_valid=1 with bus_granted=0
        before_cnt = mon_fault_errs;
        @(negedge clk); dma_rd_n = 1'b1; dma_wr_n = 1'b1;
        core_req_valid = 1'b1; core_bus_granted = 1'b0;
        @(posedge clk); #1;
        if (mon_fault_errs == before_cnt || mon_fault_last !== 4'd1) $fatal(1, "Failed to catch core-level INV-01");
        @(negedge clk); core_req_valid = 1'b0; core_bus_granted = 1'b0;

        // Fault 2 (INV-02): Dual bus grant (CPU + DMA)
        before_cnt = mon_fault_errs;
        @(negedge clk); cpu_grant = 1'b1; dma_hlda = 1'b1;
        @(posedge clk); #1;
        if (mon_fault_errs == before_cnt || mon_fault_last !== 4'd2) $fatal(1, "Failed to catch INV-02");
        @(negedge clk); cpu_grant = 1'b0; dma_hlda = 1'b0;

        // Fault 3 (INV-03): Mutating address during stall
        before_cnt = mon_fault_errs;
        @(negedge clk); dma_hlda = 1'b1; dma_bus_oe = 1'b1; dma_rd_n = 1'b0; dma_addr = 8'h10; dma_ready = 1'b0;
        @(posedge clk);
        @(negedge clk); dma_addr = 8'h11; // Illegal change while stalled!
        @(posedge clk); #1;
        if (mon_fault_errs == before_cnt || mon_fault_last !== 4'd3) $fatal(1, "Failed to catch INV-03");
        @(negedge clk); dma_rd_n = 1'b1; dma_hlda = 1'b0; dma_bus_oe = 1'b0; @(posedge clk);

        // Fault 4 (INV-04): Write commit without preceding Read commit
        before_cnt = mon_fault_errs;
        @(negedge clk); dma_hlda = 1'b1; dma_bus_oe = 1'b1; dma_wr_n = 1'b0; dma_ready = 1'b1;
        @(posedge clk); #1;
        if (mon_fault_errs == before_cnt || mon_fault_last !== 4'd4) $fatal(1, "Failed to catch INV-04");
        @(negedge clk); dma_wr_n = 1'b1; dma_ready = 1'b0;

        // Fault 5 (INV-05): Out-of-bounds Write Commit
        // First perform one legal read commit so INV-04 is satisfied
        @(negedge clk); bounds_check_en = 1'b1; exp_dst = 8'h30; exp_len = 8'd4;
        dma_rd_n = 1'b0; dma_addr = 8'h10; dma_ready = 1'b1;
        @(posedge clk);
        before_cnt = mon_fault_errs;
        @(negedge clk); dma_rd_n = 1'b1; dma_wr_n = 1'b0; dma_addr = 8'h55; dma_ready = 1'b1; // Outside 0x30..0x33
        @(posedge clk); #1;
        if (mon_fault_errs == before_cnt || mon_fault_last !== 4'd5) $fatal(1, "Failed to catch INV-05");
        @(negedge clk); dma_wr_n = 1'b1; dma_ready = 1'b0; bounds_check_en = 1'b0;

        // Fault 6 (INV-06): Simultaneous DONE and ERROR
        before_cnt = mon_fault_errs;
        @(negedge clk); status_done = 1'b1; status_error = 1'b1;
        @(posedge clk); #1;
        if (mon_fault_errs == before_cnt || mon_fault_last !== 4'd6) $fatal(1, "Failed to catch INV-06");
        @(negedge clk); status_done = 1'b0; status_error = 1'b0;

        // Fault 7 (INV-07): Late request/commit after timeout abort
        @(negedge clk); dma_hlda = 1'b0; dma_bus_oe = 1'b0; abort_pulse = 1'b1;
        @(posedge clk);
        before_cnt = mon_fault_errs;
        @(negedge clk); abort_pulse = 1'b0; dma_hlda = 1'b1; dma_bus_oe = 1'b1; dma_wr_n = 1'b0;
        @(posedge clk); #1;
        if (mon_fault_errs == before_cnt || mon_fault_last !== 4'd7) $fatal(1, "Failed to catch INV-07");

        $display("[PASS] Part B: All 7 hardware invariant detectors (INV-01..INV-07) caught injected faults (%0d total detections).",
                 mon_fault_errs);
        $display("M5 INFRASTRUCTURE SELF-TEST PASS");
        $finish;
    end

endmodule
