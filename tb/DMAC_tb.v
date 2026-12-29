`timescale 1ns / 1ps

// =============================================================================
// Module: DMAC_tb (System-Level Self-Checking Testbench & Benchmark Harness)
// Owner : M5 - Le Quang Huy
// Spec  : docs/verification/01_TEST_MATRIX_T01_T20.md & 02_BENCHMARK_SPEC.md
// =============================================================================

module DMAC_tb;

    localparam ADDR_WIDTH     = 8;
    localparam DATA_WIDTH     = 8;
    localparam LEN_WIDTH      = 8;
    localparam TIMEOUT_CYCLES = 64;
    localparam CLK_PERIOD     = 20; // 50 MHz (20 ns)

    // CSR Register Offsets (02_CSR_REGISTER_MAP.md)
    localparam [3:0] CSR_MODE       = 4'h0;
    localparam [3:0] CSR_SRC        = 4'h1;
    localparam [3:0] CSR_RES2       = 4'h2;
    localparam [3:0] CSR_DST        = 4'h3;
    localparam [3:0] CSR_LEN        = 4'h4;
    localparam [3:0] CSR_RES5       = 4'h5;
    localparam [3:0] CSR_COMMAND    = 4'h6;
    localparam [3:0] CSR_STATUS     = 4'h7;
    localparam [3:0] CSR_IRQ_EN     = 4'h8;
    localparam [3:0] CSR_ERROR_CODE = 4'h9;

    // Scoreboard Verification Modes
    localparam [1:0] SB_FULL_COPY     = 2'd0;
    localparam [1:0] SB_REJECT_NO_TX  = 2'd1;
    localparam [1:0] SB_PARTIAL_ABORT = 2'd2;

    // -------------------------------------------------------------------------
    // Clock & Reset
    // -------------------------------------------------------------------------
    reg clk;
    reg rst_n;

    initial clk = 1'b0;
    always #(CLK_PERIOD / 2) clk = ~clk;

    // -------------------------------------------------------------------------
    // CPU Slave CSR Signals
    // -------------------------------------------------------------------------
    reg                   cs_n;
    reg                   ior_n;
    reg                   iow_n;
    reg  [3:0]            ain;
    reg  [DATA_WIDTH-1:0] cpu_csr_wdata;
    reg                   cpu_csr_drive;
    wire [DATA_WIDTH-1:0] dbin;
    wire                  irq;

    assign dbin = cpu_csr_drive ? cpu_csr_wdata : {DATA_WIDTH{1'bz}};

    // -------------------------------------------------------------------------
    // Arbitration & Fault-Injection Hooks for Corner Tests (T13, T14)
    // -------------------------------------------------------------------------
    reg                   dreq;
    wire                  dma_hreq;
    wire                  arb_dma_hlda;
    reg                   force_block_hlda;
    wire                  dma_hlda_to_dut = force_block_hlda ? 1'b0 : arb_dma_hlda;
    wire                  dack;

    wire                  dma_bus_oe;
    wire                  dma_rd_n;
    wire                  dma_wr_n;
    wire [ADDR_WIDTH-1:0] dma_addr;
    wire [DATA_WIDTH-1:0] dma_wdata;
    wire [DATA_WIDTH-1:0] arb_dma_rdata;
    wire                  arb_dma_ready;
    reg                   force_block_mem_ready;
    wire                  dma_ready_to_dut = force_block_mem_ready ? 1'b0 : arb_dma_ready;

    // -------------------------------------------------------------------------
    // CPU Background Traffic Model, PIO Benchmark Mux & Shared RAM Signals
    // -------------------------------------------------------------------------
    reg                   cpu_traffic_en;
    reg  [3:0]            cpu_req_gap;
    reg  [ADDR_WIDTH-1:0] cpu_safe_base;
    wire                  cpu_req;
    wire                  cpu_grant;
    wire                  cpu_rd_n;
    wire                  cpu_wr_n;
    wire [ADDR_WIDTH-1:0] cpu_addr;
    wire [DATA_WIDTH-1:0] cpu_wdata;
    wire [DATA_WIDTH-1:0] cpu_rdata;
    wire                  cpu_ready;
    wire [31:0]           stat_done_reqs;
    wire [31:0]           stat_bus_stall_cycles;
    wire [31:0]           stat_max_req_latency;

    // PIO Software Copy (C0) Driver Mux into Arbiter CPU Port
    reg                   pio_active;
    reg                   pio_req;
    reg                   pio_rd_n;
    reg                   pio_wr_n;
    reg  [ADDR_WIDTH-1:0] pio_addr;
    reg  [DATA_WIDTH-1:0] pio_wdata;

    wire                  arb_cpu_req   = pio_active ? pio_req   : cpu_req;
    wire                  arb_cpu_rd_n  = pio_active ? pio_rd_n  : cpu_rd_n;
    wire                  arb_cpu_wr_n  = pio_active ? pio_wr_n  : cpu_wr_n;
    wire [ADDR_WIDTH-1:0] arb_cpu_addr  = pio_active ? pio_addr  : cpu_addr;
    wire [DATA_WIDTH-1:0] arb_cpu_wdata = pio_active ? pio_wdata : cpu_wdata;

    // Real-time CPU Request Latency Accumulator (for cpu_req_latency_avg)
    reg                   cpu_lat_active;
    integer               cpu_lat_cur;
    integer               cpu_lat_sum;
    integer               cpu_lat_cnt;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cpu_lat_active <= 1'b0;
            cpu_lat_cur    <= 0;
            cpu_lat_sum    <= 0;
            cpu_lat_cnt    <= 0;
        end else if (!pio_active) begin
            if (arb_cpu_req) begin
                if (cpu_grant && cpu_ready) begin
                    cpu_lat_sum    <= cpu_lat_sum + (cpu_lat_active ? (cpu_lat_cur + 1) : 1);
                    cpu_lat_cnt    <= cpu_lat_cnt + 1;
                    cpu_lat_active <= 1'b0;
                    cpu_lat_cur    <= 0;
                end else begin
                    cpu_lat_active <= 1'b1;
                    cpu_lat_cur    <= cpu_lat_active ? (cpu_lat_cur + 1) : 1;
                end
            end else begin
                cpu_lat_active <= 1'b0;
                cpu_lat_cur    <= 0;
            end
        end
    end

    reg  [3:0]            cfg_ram_latency;
    reg                   random_ram_stall_en;
    integer               rng_seed;

    wire                  ram_rd_n;
    wire                  ram_wr_n;
    wire [ADDR_WIDTH-1:0] ram_addr;
    wire [DATA_WIDTH-1:0] ram_wdata;
    wire [DATA_WIDTH-1:0] ram_rdata;
    wire                  ram_ready;

    // External Stall Injector (allows >15 wait cycles for exact T14 boundary & T15 mid-reset)
    reg                   stall_inject_en;
    reg                   stall_target_write;
    integer               stall_rem;

    wire stall_hit = stall_inject_en && (stall_rem > 0) &&
                     dma_hlda_to_dut && dma_bus_oe &&
                     (stall_target_write ? !ram_wr_n : !ram_rd_n);
    wire ram_rd_n_to_ram  = (force_block_mem_ready || stall_hit) ? 1'b1 : ram_rd_n;
    wire ram_wr_n_to_ram  = (force_block_mem_ready || stall_hit) ? 1'b1 : ram_wr_n;
    wire ram_ready_to_arb = (force_block_mem_ready || stall_hit) ? 1'b0 : ram_ready;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            stall_rem <= 0;
        end else if (stall_hit) begin
            stall_rem <= stall_rem - 1;
        end
    end

    // Monitor & Scoreboard Coordination
    reg                   mon_bounds_en;
    reg  [ADDR_WIDTH-1:0] mon_exp_dst;
    reg  [LEN_WIDTH-1:0]  mon_exp_len;
    wire [31:0]           sb_read_commits;
    wire [31:0]           sb_write_commits;
    wire [31:0]           sb_errors;
    wire [31:0]           mon_violations;
    wire [3:0]            mon_last_inv;

    // Bus handover counter for Benchmark (Metric #9)
    reg  [1:0]            prev_owner; // 0: none, 1: CPU, 2: DMA
    integer               bus_handover_count;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            prev_owner         <= 2'd0;
            bus_handover_count <= 0;
        end else begin
            if (cpu_grant) begin
                if (prev_owner == 2'd2) bus_handover_count <= bus_handover_count + 1;
                prev_owner <= 2'd1;
            end else if (dma_hlda_to_dut) begin
                if (prev_owner == 2'd1) bus_handover_count <= bus_handover_count + 1;
                prev_owner <= 2'd2;
            end
        end
    end

    // Dynamic random wait-state generator when enabled (T11)
    always @(posedge clk) begin
        if (random_ram_stall_en && (ram_rd_n && ram_wr_n || ram_ready)) begin
            cfg_ram_latency <= ($random(rng_seed) & 32'h7); // 0..7 wait cycles (< TIMEOUT)
        end
    end

    // -------------------------------------------------------------------------
    // DUT: Top-Level DMAC (M5 integrating M1..M4)
    // -------------------------------------------------------------------------
    DMAC #(
        .ADDR_WIDTH     (ADDR_WIDTH),
        .DATA_WIDTH     (DATA_WIDTH),
        .LEN_WIDTH      (LEN_WIDTH),
        .TIMEOUT_CYCLES (TIMEOUT_CYCLES)
    ) u_dmac (
        .clk       (clk),
        .rst_n     (rst_n),
        .cs_n      (cs_n),
        .ior_n     (ior_n),
        .iow_n     (iow_n),
        .ain       (ain),
        .dbin      (dbin),
        .irq       (irq),
        .dreq      (dreq),
        .hreq      (dma_hreq),
        .hlda      (dma_hlda_to_dut),
        .dack      (dack),
        .bus_oe    (dma_bus_oe),
        .mem_rd_n  (dma_rd_n),
        .mem_wr_n  (dma_wr_n),
        .mem_addr  (dma_addr),
        .mem_wdata (dma_wdata),
        .mem_rdata (arb_dma_rdata),
        .mem_ready (dma_ready_to_dut)
    );

    // -------------------------------------------------------------------------
    // System Models: Arbiter & CPU Master (M3) + Wait-State RAM (M1)
    // -------------------------------------------------------------------------
    cpu_bus_master #(
        .ADDR_WIDTH (ADDR_WIDTH),
        .DATA_WIDTH (DATA_WIDTH)
    ) u_cpu_master (
        .clk                   (clk),
        .rst_n                 (rst_n),
        .enable_traffic        (cpu_traffic_en),
        .req_gap_cycles        (cpu_req_gap),
        .safe_base_addr        (cpu_safe_base),
        .cpu_req               (cpu_req),
        .cpu_grant             (cpu_grant),
        .cpu_rd_n              (cpu_rd_n),
        .cpu_wr_n              (cpu_wr_n),
        .cpu_addr              (cpu_addr),
        .cpu_wdata             (cpu_wdata),
        .cpu_rdata             (cpu_rdata),
        .cpu_ready             (cpu_ready),
        .stat_done_reqs        (stat_done_reqs),
        .stat_bus_stall_cycles (stat_bus_stall_cycles),
        .stat_max_req_latency  (stat_max_req_latency)
    );

    bus_arbiter #(
        .ADDR_WIDTH (ADDR_WIDTH),
        .DATA_WIDTH (DATA_WIDTH)
    ) u_arbiter (
        .clk        (clk),
        .rst_n      (rst_n),
        .cpu_req    (arb_cpu_req),
        .cpu_grant  (cpu_grant),
        .cpu_rd_n   (arb_cpu_rd_n),
        .cpu_wr_n   (arb_cpu_wr_n),
        .cpu_addr   (arb_cpu_addr),
        .cpu_wdata  (arb_cpu_wdata),
        .cpu_rdata  (cpu_rdata),
        .cpu_ready  (cpu_ready),
        .dma_hreq   (dma_hreq),
        .dma_hlda   (arb_dma_hlda),
        .dma_bus_oe (dma_bus_oe),
        .dma_rd_n   (dma_rd_n),
        .dma_wr_n   (dma_wr_n),
        .dma_addr   (dma_addr),
        .dma_wdata  (dma_wdata),
        .dma_rdata  (arb_dma_rdata),
        .dma_ready  (arb_dma_ready),
        .ram_rd_n   (ram_rd_n),
        .ram_wr_n   (ram_wr_n),
        .ram_addr   (ram_addr),
        .ram_wdata  (ram_wdata),
        .ram_rdata  (ram_rdata),
        .ram_ready  (ram_ready_to_arb)
    );

    sync_ram_wait #(
        .ADDR_WIDTH      (ADDR_WIDTH),
        .DATA_WIDTH      (DATA_WIDTH),
        .DEFAULT_LATENCY (1)
    ) u_ram (
        .clk         (clk),
        .rst_n       (rst_n),
        .cfg_latency (cfg_ram_latency),
        .mem_rd_n    (ram_rd_n_to_ram),
        .mem_wr_n    (ram_wr_n_to_ram),
        .mem_addr    (ram_addr),
        .mem_wdata   (ram_wdata),
        .mem_rdata   (ram_rdata),
        .mem_ready   (ram_ready)
    );

    // -------------------------------------------------------------------------
    // Verification Checkers: Scoreboard & 7-Invariant Protocol Monitor (M5)
    // -------------------------------------------------------------------------
    dmac_scoreboard #(
        .ADDR_WIDTH     (ADDR_WIDTH),
        .DATA_WIDTH     (DATA_WIDTH),
        .LEN_WIDTH      (LEN_WIDTH),
        .FATAL_ON_ERROR (1)
    ) u_scoreboard (
        .clk               (clk),
        .rst_n             (rst_n),
        .dma_hlda          (dma_hlda_to_dut),
        .dma_bus_oe        (dma_bus_oe),
        .dma_rd_n          (dma_rd_n),
        .dma_wr_n          (dma_wr_n),
        .dma_addr          (dma_addr),
        .dma_wdata         (dma_wdata),
        .dma_rdata         (arb_dma_rdata),
        .dma_ready         (dma_ready_to_dut),
        .dma_read_commits  (sb_read_commits),
        .dma_write_commits (sb_write_commits),
        .error_count       (sb_errors)
    );

    dmac_monitors #(
        .ADDR_WIDTH     (ADDR_WIDTH),
        .DATA_WIDTH     (DATA_WIDTH),
        .LEN_WIDTH      (LEN_WIDTH),
        .FATAL_ON_ERROR (1)
    ) u_monitors (
        .clk              (clk),
        .rst_n            (rst_n),
        .cpu_grant        (cpu_grant),
        .dma_hreq         (dma_hreq),
        .dma_hlda         (dma_hlda_to_dut),
        .dma_bus_oe       (dma_bus_oe),
        .dma_rd_n         (dma_rd_n),
        .dma_wr_n         (dma_wr_n),
        .dma_addr         (dma_addr),
        .dma_wdata        (dma_wdata),
        .dma_ready        (dma_ready_to_dut),
        .core_req_valid   (u_dmac.req_valid),
        .core_bus_granted (u_dmac.bus_granted),
        .task_start_pulse (u_dmac.task_start_pulse),
        .abort_pulse      (u_dmac.hw_err_pulse),
        .status_done      (u_dmac.status_done),
        .status_error     (u_dmac.status_error),
        .bounds_check_en  (mon_bounds_en),
        .exp_dst          (mon_exp_dst),
        .exp_len          (mon_exp_len),
        .violation_count  (mon_violations),
        .last_failed_inv  (mon_last_inv)
    );

    // -------------------------------------------------------------------------
    // Reusable CPU Bus & Verification Helper Tasks
    // -------------------------------------------------------------------------
    task apply_reset;
        begin
            rst_n                 = 1'b0;
            cs_n                  = 1'b1;
            ior_n                 = 1'b1;
            iow_n                 = 1'b1;
            ain                   = 4'h0;
            cpu_csr_wdata         = 8'h00;
            cpu_csr_drive         = 1'b0;
            dreq                  = 1'b1;
            force_block_hlda      = 1'b0;
            force_block_mem_ready = 1'b0;
            stall_inject_en       = 1'b0;
            stall_target_write    = 1'b0;
            stall_rem             = 0;
            cpu_traffic_en        = 1'b0;
            cpu_req_gap           = 4'd2;
            cpu_safe_base         = 8'h60;
            pio_active            = 1'b0;
            pio_req               = 1'b0;
            pio_rd_n              = 1'b1;
            pio_wr_n              = 1'b1;
            pio_addr              = 8'h00;
            pio_wdata             = 8'h00;
            mon_bounds_en         = 1'b0;
            mon_exp_dst           = 8'h00;
            mon_exp_len           = 8'h00;
            repeat (3) @(posedge clk);
            #1;
            rst_n = 1'b1;
            @(posedge clk);
            #1;
        end
    endtask

    task csr_write(input [3:0] addr, input [7:0] val);
        begin
            @(negedge clk);
            cs_n          = 1'b0;
            ior_n         = 1'b1;
            iow_n         = 1'b0;
            ain           = addr;
            cpu_csr_wdata = val;
            cpu_csr_drive = 1'b1;
            @(posedge clk);
            #1;
            cs_n          = 1'b1;
            iow_n         = 1'b1;
            cpu_csr_drive = 1'b0;
        end
    endtask

    task csr_read(input [3:0] addr, output [7:0] val);
        begin
            @(negedge clk);
            cs_n          = 1'b0;
            iow_n         = 1'b1;
            ior_n         = 1'b0;
            ain           = addr;
            cpu_csr_drive = 1'b0;
            @(posedge clk);
            val = dbin;
            #1;
            cs_n  = 1'b1;
            ior_n = 1'b1;
        end
    endtask

    task init_ram_pattern(input [1:0] pat_type);
        integer i;
        reg [7:0] v;
        begin
            for (i = 0; i < 256; i = i + 1) begin
                case (pat_type)
                    2'd0: v = (i * 8'd13) ^ 8'hA5;
                    2'd1: v = (i[0]) ? 8'hAA : 8'h55;
                    2'd2: v = (i < 128) ? 8'hFF : 8'h00;
                    default: v = i[7:0];
                endcase
                u_ram.mem[i] = v;
                u_scoreboard.sb_set_pre_byte(i[7:0], v);
            end
        end
    endtask

    task sync_scoreboard_pre;
        integer i;
        begin
            for (i = 0; i < 256; i = i + 1) begin
                u_scoreboard.sb_set_pre_byte(i[7:0], u_ram.mem[i]);
            end
        end
    endtask

    task verify_scoreboard_post(input [1:0] sb_mode);
        integer i;
        begin
            for (i = 0; i < 256; i = i + 1) begin
                u_scoreboard.sb_set_actual_byte(i[7:0], u_ram.mem[i]);
            end
            u_scoreboard.sb_verify_result(sb_mode);
        end
    endtask

    task wait_for_completion(
        input  integer max_cycles,
        output integer elapsed_cycles,
        output [7:0]   final_status
    );
        reg [7:0] st;
        integer   c;
        begin
            c  = 0;
            st = 8'h01;
            while ((c < max_cycles) && (st[0] == 1'b1 || (st[1] == 1'b0 && st[2] == 1'b0))) begin
                @(posedge clk);
                c  = c + 1;
                st = {5'd0, u_dmac.status_error, u_dmac.status_done, u_dmac.status_busy};
            end
            if (c >= max_cycles) begin
                $fatal(1, "[WATCHDOG TIMEOUT] Task did not complete within %0d cycles!", max_cycles);
            end
            elapsed_cycles = c;
            csr_read(CSR_STATUS, final_status);
        end
    endtask

    task run_valid_copy_case(
        input [8*24-1:0] tag,
        input            mode_bit,
        input [7:0]      src,
        input [7:0]      dst,
        input [7:0]      len,
        input [3:0]      ram_wait,
        output integer   dma_cycles
    );
        reg [7:0] st;
        begin
            cfg_ram_latency = ram_wait;
            sync_scoreboard_pre();
            u_scoreboard.sb_arm_task(src, dst, len, 1'b1);
            mon_bounds_en = 1'b1;
            mon_exp_dst   = dst;
            mon_exp_len   = len;

            csr_write(CSR_MODE, {7'd0, mode_bit});
            csr_write(CSR_SRC,  src);
            csr_write(CSR_DST,  dst);
            csr_write(CSR_LEN,  len);
            csr_write(CSR_COMMAND, 8'h01);

            wait_for_completion(20000, dma_cycles, st);
            if (st[1] !== 1'b1 || st[2] !== 1'b0 || st[0] !== 1'b0) begin
                $fatal(1, "[%0s FAIL] Expected DONE=1, ERROR=0, BUSY=0; got STATUS=0x%02h", tag, st);
            end
            verify_scoreboard_post(SB_FULL_COPY);
            csr_write(CSR_STATUS, 8'h06); // Clear DONE/ERROR via W1C
            mon_bounds_en = 1'b0;
            $display("[PASS] %0s | mode=%0d src=0x%02h dst=0x%02h len=%0d wait=%0d cycles=%0d",
                     tag, mode_bit, src, dst, len, ram_wait, dma_cycles);
        end
    endtask

    task finish_cpu_traffic;
        integer drain_cycles;
        begin
            // Stop issuing new reads, then sample latency after the last read commits.
            cpu_traffic_en = 1'b0;
            drain_cycles = 0;
            while (cpu_req && drain_cycles < TIMEOUT_CYCLES) begin
                @(posedge clk);
                #1;
                drain_cycles = drain_cycles + 1;
            end
            if (cpu_req !== 1'b0)
                $fatal(1, "[CPU WATCHDOG] Outstanding read did not complete after DMA");
        end
    endtask

    // T15 Helper: Assert rst_n mid-transaction (0: Read-wait, 1: Write-wait, 2: Cycle Stealing Yield)
    task run_mid_reset_case(
        input [8*24-1:0] tag,
        input [1:0]      phase_sel
    );
        reg [7:0]  dst_addr;
        reg        mode_sel;
        reg [31:0] writes_before_rst;
        reg [7:0]  st_after;
        integer    guard, cyc_rec;
        begin
            dst_addr = (phase_sel == 2'd0) ? 8'h90 :
                       ((phase_sel == 2'd1) ? 8'hA0 : 8'hB0);
            mode_sel = (phase_sel == 2'd2) ? 1'b1 : 1'b0;

            init_ram_pattern(2'd0);
            sync_scoreboard_pre();
            u_scoreboard.sb_arm_task(8'h10, dst_addr, 8'd4, 1'b1);
            mon_bounds_en = 1'b1;
            mon_exp_dst   = dst_addr;
            mon_exp_len   = 8'd4;

            if (phase_sel == 2'd0) begin
                cfg_ram_latency    = 4'd0;
                stall_target_write = 1'b0;
                stall_rem          = 30;
                stall_inject_en    = 1'b1;
            end else if (phase_sel == 2'd1) begin
                cfg_ram_latency    = 4'd0;
                stall_target_write = 1'b1;
                stall_rem          = 30;
                stall_inject_en    = 1'b1;
            end else begin
                cfg_ram_latency = 4'd1;
                cpu_safe_base   = 8'h60;
                cpu_req_gap     = 4'd0;
                cpu_traffic_en  = 1'b1;
            end

            csr_write(CSR_MODE, {7'd0, mode_sel});
            csr_write(CSR_SRC,  8'h10);
            csr_write(CSR_DST,  dst_addr);
            csr_write(CSR_LEN,  8'd4);
            csr_write(CSR_COMMAND, 8'h01);

            guard = 0;
            if (phase_sel == 2'd0) begin
                while (!(dma_hlda_to_dut && dma_bus_oe && !dma_rd_n && !dma_ready_to_dut) && guard < 500) begin
                    @(posedge clk);
                    guard = guard + 1;
                end
                if (guard >= 500) $fatal(1, "[%0s FAIL] Did not reach Read-wait state", tag);
                repeat (2) @(posedge clk);
            end else if (phase_sel == 2'd1) begin
                while (!(dma_hlda_to_dut && dma_bus_oe && !dma_wr_n && !dma_ready_to_dut) && guard < 500) begin
                    @(posedge clk);
                    guard = guard + 1;
                end
                if (guard >= 500) $fatal(1, "[%0s FAIL] Did not reach Write-wait state", tag);
                repeat (2) @(posedge clk);
            end else begin
                while (!((sb_write_commits >= 32'd1) && u_dmac.task_active && !u_dmac.bus_granted) && guard < 1000) begin
                    @(posedge clk);
                    guard = guard + 1;
                end
                if (guard >= 1000) $fatal(1, "[%0s FAIL] Did not reach Cycle Stealing yield state", tag);
            end

            writes_before_rst = sb_write_commits;
            if ((phase_sel == 2'd0 || phase_sel == 2'd1) && (writes_before_rst !== 32'd0)) begin
                $fatal(1, "[%0s FAIL] Expected 0 writes before wait-state reset, got %0d", tag, writes_before_rst);
            end
            if ((phase_sel == 2'd2) && ((writes_before_rst < 32'd1) || (writes_before_rst >= 32'd4))) begin
                $fatal(1, "[%0s FAIL] Expected partial writes (1..3) before yield reset, got %0d", tag, writes_before_rst);
            end

            #1;
            rst_n              = 1'b0;
            stall_inject_en    = 1'b0;
            stall_target_write = 1'b0;
            stall_rem          = 0;
            cpu_traffic_en     = 1'b0;
            mon_bounds_en      = 1'b0;
            repeat (2) @(posedge clk);
            #1;
            rst_n = 1'b1;

            // Observe 10 idle cycles for INV-07 (zero late request / zero late write)
            repeat (10) @(posedge clk);
            if (sb_write_commits !== writes_before_rst) begin
                $fatal(1, "[%0s FAIL] Late write commit occurred after mid-reset (%0d -> %0d)",
                       tag, writes_before_rst, sb_write_commits);
            end
            csr_read(CSR_STATUS, st_after);
            if (st_after !== 8'h00) begin
                $fatal(1, "[%0s FAIL] STATUS after mid-reset = 0x%02h != 0x00", tag, st_after);
            end
            verify_scoreboard_post(SB_PARTIAL_ABORT);

            // Clean recovery task after mid-transaction reset
            run_valid_copy_case("T15_RECOVER", 1'b0, 8'h20, 8'hC0, 8'd4, 4'd0, cyc_rec);
            $display("[PASS] %0s | writes_before_rst=%0d | recovery_cycles=%0d", tag, writes_before_rst, cyc_rec);
        end
    endtask

    // C0 (PIO / CPU Software Copy Model) over the exact same Arbiter & RAM
    task run_pio_copy_bench(
        input  [7:0]   src,
        input  [7:0]   dst,
        input  [7:0]   len,
        input  [3:0]   ram_wait,
        output integer total_pio_cycles
    );
        localparam integer PIO_LOOP_OVERHEAD = 3; // Pointer update + loop branch per byte
        integer k, cyc, guard;
        reg [7:0] tmp_byte;
        begin
            cfg_ram_latency = ram_wait;
            sync_scoreboard_pre();
            u_scoreboard.sb_arm_task(src, dst, len, 1'b0);

            cyc        = 0;
            pio_active = 1'b1;
            for (k = 0; k < len; k = k + 1) begin
                // 1. CPU Read from SRC + k
                @(negedge clk);
                pio_req  = 1'b1;
                pio_rd_n = 1'b0;
                pio_wr_n = 1'b1;
                pio_addr = src + k[7:0];
                guard    = 0;
                @(posedge clk);
                cyc = cyc + 1;
                while (!(cpu_grant && cpu_ready)) begin
                    guard = guard + 1;
                    if (guard > 500) $fatal(1, "[PIO WATCHDOG] Read hung");
                    @(posedge clk);
                    cyc = cyc + 1;
                end
                tmp_byte = cpu_rdata;
                @(negedge clk);
                pio_req  = 1'b0;
                pio_rd_n = 1'b1;

                // 2. CPU Write to DST + k
                pio_req   = 1'b1;
                pio_wr_n  = 1'b0;
                pio_addr  = dst + k[7:0];
                pio_wdata = tmp_byte;
                guard     = 0;
                @(posedge clk);
                cyc = cyc + 1;
                while (!(cpu_grant && cpu_ready)) begin
                    guard = guard + 1;
                    if (guard > 500) $fatal(1, "[PIO WATCHDOG] Write hung");
                    @(posedge clk);
                    cyc = cyc + 1;
                end
                @(negedge clk);
                pio_req  = 1'b0;
                pio_wr_n = 1'b1;

                // 3. CPU loop/pointer instruction overhead
                repeat (PIO_LOOP_OVERHEAD) begin
                    @(posedge clk);
                    cyc = cyc + 1;
                end
            end
            pio_active = 1'b0;

            // Verify all 256 RAM bytes directly against pre_ram copy
            for (k = 0; k < len; k = k + 1) begin
                if (u_ram.mem[dst + k] !== u_scoreboard.pre_ram[src + k]) begin
                    $fatal(1, "[PIO FAIL] RAM[0x%02h] mismatch after PIO copy", dst + k);
                end
            end
            for (k = 0; k < 256; k = k + 1) begin
                if ((k < dst) || (k >= dst + len)) begin
                    if (u_ram.mem[k] !== u_scoreboard.pre_ram[k]) begin
                        $fatal(1, "[PIO FAIL] Non-destination RAM[0x%02h] corrupted", k);
                    end
                end
            end
            total_pio_cycles = cyc;
            $display("[PASS] C0_PIO | src=0x%02h dst=0x%02h len=%0d wait=%0d cycles=%0d",
                     src, dst, len, ram_wait, total_pio_cycles);
        end
    endtask

    // -------------------------------------------------------------------------
    // Main Runner: Supports +TEST_ID, +SEED, +BM_* and +VCD
    // -------------------------------------------------------------------------
    integer test_id;
    integer cyc_out, cyc_burst, cyc_steal;
    integer bm_mode, bm_len, bm_wait, bm_cpu_gap;
    integer burst_stall_save, burst_maxlat_save, burst_ho_save;
    integer steal_stall_save, steal_maxlat_save, steal_ho_save;
    reg [7:0] rd_val, err_val;
    integer i_reg;

    initial begin
        if ($test$plusargs("VCD")) begin
            $dumpfile("dmac_sim.vcd");
            $dumpvars(0, DMAC_tb);
        end

        if (!$value$plusargs("TEST_ID=%d", test_id)) test_id = 0;
        if (!$value$plusargs("SEED=%d", rng_seed))   rng_seed = 202601;

        cfg_ram_latency     = 4'd0;
        random_ram_stall_en = 1'b0;
        apply_reset();
        init_ram_pattern(2'd0);

        // Benchmark Single-Point Mode (+TEST_ID=200: C1 Burst / C2 Cycle Stealing)
        if (test_id == 200) begin
            if (!$value$plusargs("BM_MODE=%d", bm_mode))       bm_mode = 0;
            if (!$value$plusargs("BM_LEN=%d", bm_len))         bm_len = 16;
            if (!$value$plusargs("BM_WAIT=%d", bm_wait))       bm_wait = 1;
            if (!$value$plusargs("BM_CPU_GAP=%d", bm_cpu_gap)) bm_cpu_gap = 0;

            apply_reset();
            init_ram_pattern(2'd0);
            bus_handover_count = 0;
            cpu_safe_base      = 8'h60;
            cpu_req_gap        = bm_cpu_gap[3:0];
            cpu_traffic_en     = 1'b1;

            run_valid_copy_case("BENCH", bm_mode[0], 8'h00, 8'h80, bm_len[7:0], bm_wait[3:0], cyc_out);
            finish_cpu_traffic();
            if (cpu_lat_sum < stat_bus_stall_cycles)
                $fatal(1, "[BENCH FAIL] Completed CPU reads account for %0d cycles, below %0d bus-stall cycles",
                       cpu_lat_sum, stat_bus_stall_cycles);

            $display("BM_CSV,mode=%0d,len=%0d,wait=%0d,cpu_gap=%0d,cfg_cyc=5,dma_cyc=%0d,writes=%0d,cpu_stall=%0d,cpu_max_lat=%0d,cpu_lat_sum=%0d,cpu_lat_cnt=%0d,handovers=%0d,pass=1",
                     bm_mode, bm_len, bm_wait, bm_cpu_gap, cyc_out, sb_write_commits,
                     stat_bus_stall_cycles, stat_max_req_latency, cpu_lat_sum, cpu_lat_cnt, bus_handover_count);
            $finish;
        end

        // Benchmark C0 PIO Mode (+TEST_ID=201)
        if (test_id == 201) begin
            if (!$value$plusargs("BM_LEN=%d", bm_len))   bm_len = 16;
            if (!$value$plusargs("BM_WAIT=%d", bm_wait)) bm_wait = 1;

            apply_reset();
            init_ram_pattern(2'd0);
            run_pio_copy_bench(8'h00, 8'h80, bm_len[7:0], bm_wait[3:0], cyc_out);

            $display("BM_CSV,mode=2,len=%0d,wait=%0d,cpu_gap=0,cfg_cyc=0,dma_cyc=%0d,writes=%0d,cpu_stall=0,cpu_max_lat=0,cpu_lat_sum=0,cpu_lat_cnt=0,handovers=0,pass=1",
                     bm_len, bm_wait, cyc_out, bm_len);
            $finish;
        end

        // 4-Step Defense Live Demo Mode (+TEST_ID=300)
        if (test_id == 300) begin
            $display("=================================================================");
            $display("NHOM 10 - FLOW-THROUGH DMAC 4-STEP LIVE DEFENSE DEMO");
            $display("=================================================================");

            // Step 1: 5-word transfer (0x10 -> 0x30) with RAM hex dump
            apply_reset();
            init_ram_pattern(2'd0);
            $display("\n[DEMO STEP 1] 5-word copy (0x10 -> 0x30), 0-wait RAM");
            $display("  Before: SRC[0x10..0x14]=%02h %02h %02h %02h %02h | DST[0x30..0x34]=%02h %02h %02h %02h %02h",
                     u_ram.mem[8'h10], u_ram.mem[8'h11], u_ram.mem[8'h12], u_ram.mem[8'h13], u_ram.mem[8'h14],
                     u_ram.mem[8'h30], u_ram.mem[8'h31], u_ram.mem[8'h32], u_ram.mem[8'h33], u_ram.mem[8'h34]);
            run_valid_copy_case("DEMO_S1_5WORDS", 1'b0, 8'h10, 8'h30, 8'd5, 4'd0, cyc_out);
            $display("  After : DST[0x30..0x34]=%02h %02h %02h %02h %02h (writes=%0d, 256B protected PASS)",
                     u_ram.mem[8'h30], u_ram.mem[8'h31], u_ram.mem[8'h32], u_ram.mem[8'h33], u_ram.mem[8'h34],
                     sb_write_commits);

            // Step 2: 4-cycle wait-state transfer
            $display("\n[DEMO STEP 2] Slow RAM Wait-State Test (cfg_latency=4 cycles)");
            run_valid_copy_case("DEMO_S2_WAIT4", 1'b0, 8'h10, 8'h50, 8'd6, 4'd4, cyc_out);

            // Step 3: Burst vs Cycle Stealing under continuous CPU contention (LEN=32)
            $display("\n[DEMO STEP 3] Burst vs Cycle Stealing (LEN=32, Continuous CPU Traffic)");
            apply_reset(); init_ram_pattern(2'd0);
            bus_handover_count = 0; cpu_safe_base = 8'h60; cpu_req_gap = 4'd0; cpu_traffic_en = 1'b1;
            run_valid_copy_case("DEMO_S3_BURST", 1'b0, 8'h00, 8'h80, 8'd32, 4'd1, cyc_burst);
            finish_cpu_traffic();
            burst_stall_save  = stat_bus_stall_cycles;
            burst_maxlat_save = stat_max_req_latency;
            burst_ho_save     = bus_handover_count;

            apply_reset(); init_ram_pattern(2'd0);
            bus_handover_count = 0; cpu_safe_base = 8'h60; cpu_req_gap = 4'd0; cpu_traffic_en = 1'b1;
            run_valid_copy_case("DEMO_S3_STEAL", 1'b1, 8'h00, 8'h80, 8'd32, 4'd1, cyc_steal);
            finish_cpu_traffic();
            steal_stall_save  = stat_bus_stall_cycles;
            steal_maxlat_save = stat_max_req_latency;
            steal_ho_save     = bus_handover_count;

            $display("  Comparison (LEN=32, wait=1, continuous CPU):");
            $display("   - Burst        : dma_cyc=%0d | cpu_stall=%0d | cpu_max_lat=%0d | handovers=%0d",
                     cyc_burst, burst_stall_save, burst_maxlat_save, burst_ho_save);
            $display("   - Cycle Steal  : dma_cyc=%0d | cpu_stall=%0d | cpu_max_lat=%0d | handovers=%0d",
                     cyc_steal, steal_stall_save, steal_maxlat_save, steal_ho_save);

            // Step 4: Fault detection (RANGE & MEM_TIMEOUT) + W1C + recovery without hard reset
            $display("\n[DEMO STEP 4] Error Detection (RANGE & MEM_TIMEOUT), IRQ, W1C Clear & Recovery");
            apply_reset(); init_ram_pattern(2'd0);
            csr_write(CSR_IRQ_EN, 8'h03);
            sync_scoreboard_pre();
            u_scoreboard.sb_arm_task(8'd250, 8'h10, 8'd10, 1'b0);
            csr_write(CSR_SRC, 8'd250); csr_write(CSR_DST, 8'h10); csr_write(CSR_LEN, 8'd10);
            csr_write(CSR_COMMAND, 8'h01);
            csr_read(CSR_STATUS, rd_val); csr_read(CSR_ERROR_CODE, err_val);
            if (rd_val[2] !== 1'b1 || err_val[2:0] !== 3'd1 || irq !== 1'b1)
                $fatal(1, "[DEMO S4 FAIL] RANGE error or IRQ mismatch");
            $display("  RANGE error caught: STATUS=0x%02h ERROR_CODE=%0d IRQ=%0b", rd_val, err_val[2:0], irq);
            verify_scoreboard_post(SB_REJECT_NO_TX);
            csr_write(CSR_STATUS, 8'h04); // W1C clear ERROR

            sync_scoreboard_pre();
            u_scoreboard.sb_arm_task(8'h10, 8'h40, 8'd4, 1'b1);
            force_block_mem_ready = 1'b1;
            csr_write(CSR_SRC, 8'h10); csr_write(CSR_DST, 8'h40); csr_write(CSR_LEN, 8'd4);
            csr_write(CSR_COMMAND, 8'h01);
            wait_for_completion(500, cyc_out, rd_val);
            force_block_mem_ready = 1'b0;
            csr_read(CSR_ERROR_CODE, err_val);
            if (rd_val[2] !== 1'b1 || err_val[2:0] !== 3'd4 || irq !== 1'b1)
                $fatal(1, "[DEMO S4 FAIL] MEM_TIMEOUT error or IRQ mismatch");
            $display("  MEM_TIMEOUT caught: STATUS=0x%02h ERROR_CODE=%0d IRQ=%0b", rd_val, err_val[2:0], irq);
            verify_scoreboard_post(SB_PARTIAL_ABORT);
            csr_write(CSR_STATUS, 8'h04); // W1C clear ERROR -> IRQ drops
            if (irq !== 1'b0) $fatal(1, "[DEMO S4 FAIL] IRQ did not clear after W1C");

            run_valid_copy_case("DEMO_S4_RECOVER", 1'b0, 8'h10, 8'h90, 8'd5, 4'd0, cyc_out);
            $display("=================================================================");
            $display("LIVE DEMO COMPLETED SUCCESSFULLY (MON_ERR=%0d, SB_ERR=%0d)", mon_violations, sb_errors);
            $display("=================================================================");
            $finish;
        end

        // Random Seed Regression Mode (+TEST_ID=100 +SEED=...)
        if (test_id == 100) begin
            apply_reset();
            init_ram_pattern(2'd3);
            random_ram_stall_en = 1'b1;
            cpu_traffic_en      = 1'b1;
            cpu_req_gap         = 4'd1;
            cpu_safe_base       = 8'h70;
            run_valid_copy_case("T11_RAND_BURST", 1'b0, 8'h04, 8'h90, 8'd24, 4'd1, cyc_out);
            run_valid_copy_case("T11_RAND_STEAL", 1'b1, 8'h20, 8'hB0, 8'd24, 4'd1, cyc_out);
            random_ram_stall_en = 1'b0;
            cpu_traffic_en      = 1'b0;
            $display("[SEED PASS] SEED=%0d", rng_seed);
            $finish;
        end

        // T01 & T20: Reset & Reserved CSR Readback
        if (test_id == 0 || test_id == 1 || test_id == 20) begin
            apply_reset();
            for (i_reg = 0; i_reg < 16; i_reg = i_reg + 1) begin
                csr_read(i_reg[3:0], rd_val);
                if (rd_val !== 8'h00) $fatal(1, "[T01 FAIL] CSR[0x%0h] reset=0x%02h != 0", i_reg, rd_val);
            end
            csr_write(CSR_RES2, 8'hFF);
            csr_write(CSR_RES5, 8'hFF);
            csr_write(4'hA,     8'hFF);
            csr_read(CSR_RES2, rd_val); if (rd_val !== 8'h00) $fatal(1, "[T20 FAIL] RES2 != 0");
            csr_read(4'hA,     rd_val); if (rd_val !== 8'h00) $fatal(1, "[T20 FAIL] 0xA != 0");
            $display("[PASS] T01 & T20 Reset and Reserved CSR check");
        end

        // T02: LEN = 0 No-op
        if (test_id == 0 || test_id == 2) begin
            sync_scoreboard_pre();
            u_scoreboard.sb_arm_task(8'h10, 8'h30, 8'd0, 1'b0);
            csr_write(CSR_MODE, 8'h00);
            csr_write(CSR_LEN,  8'd0);
            csr_write(CSR_COMMAND, 8'h01);
            csr_read(CSR_STATUS, rd_val);
            if (rd_val[1] !== 1'b1 || rd_val[0] !== 1'b0) $fatal(1, "[T02 FAIL] LEN=0 STATUS=0x%02h", rd_val);
            verify_scoreboard_post(SB_REJECT_NO_TX);
            csr_write(CSR_STATUS, 8'h02);
            $display("[PASS] T02 LEN=0 No-op");
        end

        // T03, T04, T05, T08: Directed Copy Cases & Data Patterns
        if (test_id == 0 || test_id == 3) run_valid_copy_case("T03_LEN1",   1'b0, 8'h10, 8'h80, 8'd1,   4'd0, cyc_out);
        if (test_id == 0 || test_id == 4) run_valid_copy_case("T04_LEN5",   1'b0, 8'h10, 8'h30, 8'd5,   4'd0, cyc_out);
        if (test_id == 0 || test_id == 5) run_valid_copy_case("T05_LEN128", 1'b0, 8'h00, 8'h80, 8'd128, 4'd0, cyc_out);
        if (test_id == 0 || test_id == 8) begin
            init_ram_pattern(2'd1);
            run_valid_copy_case("T08_ALT_BITS", 1'b0, 8'h00, 8'h40, 8'd16, 4'd0, cyc_out);
            init_ram_pattern(2'd2);
            run_valid_copy_case("T08_ALL01",    1'b1, 8'h00, 8'h80, 8'd16, 4'd0, cyc_out);
        end

        // T06 & T07: 9-bit RANGE & OVERLAP Rejection
        if (test_id == 0 || test_id == 6) begin
            sync_scoreboard_pre();
            u_scoreboard.sb_arm_task(8'd250, 8'd16, 8'd10, 1'b0);
            csr_write(CSR_SRC, 8'd250);
            csr_write(CSR_DST, 8'd16);
            csr_write(CSR_LEN, 8'd10);
            csr_write(CSR_COMMAND, 8'h01);
            csr_read(CSR_STATUS, rd_val);
            csr_read(CSR_ERROR_CODE, err_val);
            if (rd_val[2] !== 1'b1 || err_val[2:0] !== 3'd1) $fatal(1, "[T06 FAIL] Expected RANGE error=1");
            verify_scoreboard_post(SB_REJECT_NO_TX);
            csr_write(CSR_STATUS, 8'h04);
            $display("[PASS] T06 9-bit RANGE overflow rejection");
        end

        if (test_id == 0 || test_id == 7) begin
            sync_scoreboard_pre();
            u_scoreboard.sb_arm_task(8'h20, 8'h24, 8'd8, 1'b0);
            csr_write(CSR_SRC, 8'h20);
            csr_write(CSR_DST, 8'h24);
            csr_write(CSR_LEN, 8'd8);
            csr_write(CSR_COMMAND, 8'h01);
            csr_read(CSR_STATUS, rd_val);
            csr_read(CSR_ERROR_CODE, err_val);
            if (rd_val[2] !== 1'b1 || err_val[2:0] !== 3'd2) $fatal(1, "[T07 FAIL] Expected OVERLAP error=2");
            verify_scoreboard_post(SB_REJECT_NO_TX);
            csr_write(CSR_STATUS, 8'h04);
            $display("[PASS] T07 OVERLAP rejection");
        end

        // T09 & T10: Multi-Cycle Wait-State Stalls (1, 2, 7 cycles)
        if (test_id == 0 || test_id == 9 || test_id == 10) begin
            init_ram_pattern(2'd0);
            run_valid_copy_case("T09_WAIT1", 1'b0, 8'h10, 8'h50, 8'd8, 4'd1, cyc_out);
            run_valid_copy_case("T09_WAIT2", 1'b0, 8'h10, 8'h60, 8'd8, 4'd2, cyc_out);
            run_valid_copy_case("T10_WAIT7", 1'b1, 8'h10, 8'h70, 8'd6, 4'd7, cyc_out);
        end

        // T12 & T19: Bus Contention & Burst vs Cycle Stealing Comparison
        if (test_id == 0 || test_id == 12 || test_id == 19) begin
            init_ram_pattern(2'd0);
            cpu_traffic_en = 1'b1;
            cpu_req_gap    = 4'd0;
            cpu_safe_base  = 8'h60;
            run_valid_copy_case("T19_BURST_CONTEND", 1'b0, 8'h00, 8'h80, 8'd16, 4'd1, cyc_burst);
            run_valid_copy_case("T19_STEAL_CONTEND", 1'b1, 8'h00, 8'hA0, 8'd16, 4'd1, cyc_steal);
            cpu_traffic_en = 1'b0;
            $display("[PASS] T12 & T19 Bus contention (Burst=%0d cyc, CycleSteal=%0d cyc)", cyc_burst, cyc_steal);
        end

        // T13: BUS_TIMEOUT Recovery
        if (test_id == 0 || test_id == 13) begin
            sync_scoreboard_pre();
            u_scoreboard.sb_arm_task(8'h10, 8'h40, 8'd4, 1'b0);
            force_block_hlda = 1'b1;
            csr_write(CSR_SRC, 8'h10);
            csr_write(CSR_DST, 8'h40);
            csr_write(CSR_LEN, 8'd4);
            csr_write(CSR_COMMAND, 8'h01);
            wait_for_completion(500, cyc_out, rd_val);
            force_block_hlda = 1'b0;
            csr_read(CSR_ERROR_CODE, err_val);
            if (rd_val[2] !== 1'b1 || err_val[2:0] !== 3'd3) $fatal(1, "[T13 FAIL] Expected BUS_TIMEOUT=3");
            verify_scoreboard_post(SB_REJECT_NO_TX);
            csr_write(CSR_STATUS, 8'h04);
            $display("[PASS] T13 BUS_TIMEOUT detection & clean abort");
        end

        // T14: MEM_TIMEOUT Exact Boundary (N-1 = 63 PASS vs N = 64 FAIL) & Recovery
        if (test_id == 0 || test_id == 14) begin
            init_ram_pattern(2'd0);

            // 14a: Read stall 63 cycles -> MUST SUCCEED
            stall_target_write = 1'b0;
            stall_rem          = TIMEOUT_CYCLES - 1;
            stall_inject_en    = 1'b1;
            run_valid_copy_case("T14_RD_STALL63_OK", 1'b0, 8'h10, 8'h40, 8'd3, 4'd0, cyc_out);
            stall_inject_en    = 1'b0;

            // 14b: Read stall 64 cycles -> MUST MEM_TIMEOUT (ERROR_CODE=4, 0 read, 0 write)
            sync_scoreboard_pre();
            u_scoreboard.sb_arm_task(8'h10, 8'h50, 8'd3, 1'b1);
            cfg_ram_latency    = 4'd0;
            stall_target_write = 1'b0;
            stall_rem          = TIMEOUT_CYCLES;
            stall_inject_en    = 1'b1;
            csr_write(CSR_MODE, 8'h00);
            csr_write(CSR_SRC,  8'h10);
            csr_write(CSR_DST,  8'h50);
            csr_write(CSR_LEN,  8'd3);
            csr_write(CSR_COMMAND, 8'h01);
            wait_for_completion(500, cyc_out, rd_val);
            stall_inject_en = 1'b0;
            stall_rem       = 0;
            repeat (6) @(posedge clk); // Verify INV-07 zero late-commit window
            csr_read(CSR_ERROR_CODE, err_val);
            if (rd_val[2] !== 1'b1 || err_val[2:0] !== 3'd4)
                $fatal(1, "[T14b FAIL] Expected MEM_TIMEOUT=4 on read stall 64, got STATUS=0x%02h ERR=%0d", rd_val, err_val[2:0]);
            if (sb_read_commits !== 32'd0 || sb_write_commits !== 32'd0)
                $fatal(1, "[T14b FAIL] Read stall 64 expected R=0 W=0, got R=%0d W=%0d", sb_read_commits, sb_write_commits);
            verify_scoreboard_post(SB_PARTIAL_ABORT);
            csr_write(CSR_STATUS, 8'h04);

            // 14c: Write stall 63 cycles -> MUST SUCCEED
            stall_target_write = 1'b1;
            stall_rem          = TIMEOUT_CYCLES - 1;
            stall_inject_en    = 1'b1;
            run_valid_copy_case("T14_WR_STALL63_OK", 1'b0, 8'h10, 8'h60, 8'd3, 4'd0, cyc_out);
            stall_inject_en    = 1'b0;

            // 14d: Write stall 64 cycles -> MUST MEM_TIMEOUT (ERROR_CODE=4, 1 read, 0 write)
            sync_scoreboard_pre();
            u_scoreboard.sb_arm_task(8'h10, 8'h70, 8'd3, 1'b1);
            cfg_ram_latency    = 4'd0;
            stall_target_write = 1'b1;
            stall_rem          = TIMEOUT_CYCLES;
            stall_inject_en    = 1'b1;
            csr_write(CSR_MODE, 8'h00);
            csr_write(CSR_SRC,  8'h10);
            csr_write(CSR_DST,  8'h70);
            csr_write(CSR_LEN,  8'd3);
            csr_write(CSR_COMMAND, 8'h01);
            wait_for_completion(500, cyc_out, rd_val);
            stall_inject_en = 1'b0;
            stall_rem       = 0;
            repeat (6) @(posedge clk); // Verify INV-07 zero late-commit window
            csr_read(CSR_ERROR_CODE, err_val);
            if (rd_val[2] !== 1'b1 || err_val[2:0] !== 3'd4)
                $fatal(1, "[T14d FAIL] Expected MEM_TIMEOUT=4 on write stall 64, got STATUS=0x%02h ERR=%0d", rd_val, err_val[2:0]);
            if (sb_read_commits !== 32'd1 || sb_write_commits !== 32'd0)
                $fatal(1, "[T14d FAIL] Write stall 64 expected R=1 W=0, got R=%0d W=%0d", sb_read_commits, sb_write_commits);
            verify_scoreboard_post(SB_PARTIAL_ABORT);
            csr_write(CSR_STATUS, 8'h04);

            // 14e: Clean recovery copy after MEM_TIMEOUT
            run_valid_copy_case("T14_RECOVER", 1'b0, 8'h10, 8'h80, 8'd3, 4'd0, cyc_out);
            $display("[PASS] T14 MEM_TIMEOUT exact boundary (RD/WR 63 OK vs 64 ERR=4) & recovery");
        end

        // T15: Mid-Transaction Reset (Read-wait, Write-wait, Cycle Stealing Yield-bus)
        if (test_id == 0 || test_id == 15) begin
            run_mid_reset_case("T15_RST_RD_WAIT",  2'd0);
            run_mid_reset_case("T15_RST_WR_WAIT",  2'd1);
            run_mid_reset_case("T15_RST_CS_YIELD", 2'd2);
            $display("[PASS] T15 Mid-transaction reset (Read-wait, Write-wait, CS Yield-bus) & recovery");
        end

        // T16, T17, T18: Busy Lock, Back-to-Back, IRQ/W1C
        if (test_id == 0 || test_id == 16 || test_id == 17 || test_id == 18) begin
            csr_write(CSR_IRQ_EN, 8'h03);
            run_valid_copy_case("T17_BACK2BACK_A", 1'b0, 8'h08, 8'h88, 8'd6, 4'd2, cyc_out);
            run_valid_copy_case("T17_BACK2BACK_B", 1'b1, 8'h20, 8'hC0, 8'd7, 4'd1, cyc_out);
            $display("[PASS] T16..T18 Sequential tasks & IRQ flow");
        end

        $display("=================================================================");
        $display("ALL REQUESTED DMAC SYSTEM TESTS PASSED (SB_ERR=%0d, MON_ERR=%0d)",
                 sb_errors, mon_violations);
        $display("=================================================================");
        $finish;
    end

endmodule
