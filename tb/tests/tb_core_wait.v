`timescale 1ns/1ps
// tb_core_wait: unit test tu cham diem cho loi M4 (core = Controller + datapath)
// ghep voi dmac_mem_adapter + sync_ram_wait (M1). Chu so huu: M4.
//
// Bao phu: T03, T04, T05, T09, T10, T14, T15 + Cycle Stealing context
//          + huy bang bus_timeout_abort.
//
// Mo hinh trong TB:
//   - Mo hinh cap bus don gian (thay dma_bus_interface cua M3): cap bus sau
//     grant_delay chu ky; Cycle Stealing: ha bus yield_cycles chu ky sau moi
//     word_done_pulse; ha bus khi core_done / mem_timeout.
//   - Bo chen stall: giu yeu cau dau tien cung loai (doc/ghi) them stall_left
//     chu ky bang cach che mem_rd_n/mem_wr_n truoc khi vao RAM (RAM khong ghi
//     khi bi che) -> tao duoc stall dai hon 15 chu ky cho T14.
//
// Monitor kiem tra moi canh len:
//   - req_valid chi khi bus_granted.
//   - On dinh trong wait-state (req_valid/req_write/req_addr/req_wdata).
//   - Dia chi va du lieu doc/ghi dung tung word; moi o dich chi ghi 1 lan.
//   - RegA/RegB/Cnt_i/RegT chi doi khi load_init/commit_word/latch_rdata.
//   - Khong ghi muon sau reset / mem_timeout / bus_timeout_abort.
// Loi -> $fatal (exit code khac 0).
module tb_core_wait;

    localparam AW = 8, DW = 8, LW = 8, CW = 9, TO = 64;

    // Ma trang thai Controller (dong bo voi rtl/Controller.v)
    localparam S_IDLE = 0, S_WAIT_GRANT = 1, S_READ_REQ = 2,
               S_WRITE_REQ = 3, S_YIELD_BUS = 4;

    reg clk = 1'b0;
    always #5 clk = ~clk;

    reg          rst_n;
    reg          task_start_pulse;
    reg          cfg_mode;
    reg [AW-1:0] cfg_src, cfg_dst;
    reg [LW-1:0] cfg_len;
    reg          bus_timeout_abort;
    reg          bus_granted;
    reg [3:0]    cfg_latency;

    wire          req_valid, req_write, resp_ready;
    wire [AW-1:0] req_addr;
    wire [DW-1:0] req_wdata, resp_rdata;
    wire          word_done_pulse, core_done_pulse, mem_timeout_pulse;
    wire          bus_oe, mem_rd_n, mem_wr_n, mem_ready;
    wire [AW-1:0] mem_addr;
    wire [DW-1:0] mem_wdata, mem_rdata;

    // ------------------------------------------------------------------
    // Bo chen stall
    // ------------------------------------------------------------------
    reg     stall_is_write;
    integer stall_left;
    wire hold     = req_valid && (req_write == stall_is_write) && (stall_left > 0);
    wire ram_rd_n = mem_rd_n | hold;
    wire ram_wr_n = mem_wr_n | hold;

    always @(posedge clk)
        if (hold) stall_left <= stall_left - 1;

    // ------------------------------------------------------------------
    // DUT + adapter + RAM
    // ------------------------------------------------------------------
    core #(
        .ADDR_WIDTH(AW), .DATA_WIDTH(DW), .LEN_WIDTH(LW),
        .COUNT_WIDTH(CW), .TIMEOUT_CYCLES(TO)
    ) dut (
        .clk               (clk),
        .rst_n             (rst_n),
        .task_start_pulse  (task_start_pulse),
        .cfg_mode          (cfg_mode),
        .cfg_src           (cfg_src),
        .cfg_dst           (cfg_dst),
        .cfg_len           (cfg_len),
        .bus_granted       (bus_granted),
        .bus_timeout_abort (bus_timeout_abort),
        .req_valid         (req_valid),
        .req_write         (req_write),
        .req_addr          (req_addr),
        .req_wdata         (req_wdata),
        .resp_ready        (resp_ready),
        .resp_rdata        (resp_rdata),
        .word_done_pulse   (word_done_pulse),
        .core_done_pulse   (core_done_pulse),
        .mem_timeout_pulse (mem_timeout_pulse)
    );

    dmac_mem_adapter #(.ADDR_WIDTH(AW), .DATA_WIDTH(DW)) u_adp (
        .clk         (clk),
        .rst_n       (rst_n),
        .bus_granted (bus_granted),
        .req_valid   (req_valid),
        .req_write   (req_write),
        .req_addr    (req_addr),
        .req_wdata   (req_wdata),
        .resp_ready  (resp_ready),
        .resp_rdata  (resp_rdata),
        .bus_oe      (bus_oe),
        .mem_rd_n    (mem_rd_n),
        .mem_wr_n    (mem_wr_n),
        .mem_addr    (mem_addr),
        .mem_wdata   (mem_wdata),
        .mem_rdata   (mem_rdata),
        .mem_ready   (mem_ready)
    );

    sync_ram_wait #(.ADDR_WIDTH(AW), .DATA_WIDTH(DW), .DEFAULT_LATENCY(0)) u_ram (
        .clk         (clk),
        .rst_n       (rst_n),
        .cfg_latency (cfg_latency),
        .mem_rd_n    (ram_rd_n),
        .mem_wr_n    (ram_wr_n),
        .mem_addr    (mem_addr),
        .mem_wdata   (mem_wdata),
        .mem_rdata   (mem_rdata),
        .mem_ready   (mem_ready)
    );

    // Tin hieu noi bo DUT de kiem tra
    wire [2:0]    st      = dut.u_ctrl.state;
    wire [AW-1:0] reg_a   = dut.u_dp.curr_src_addr;
    wire [AW-1:0] reg_b   = dut.u_dp.curr_dst_addr;
    wire [DW-1:0] reg_t   = dut.u_dp.buf_wdata;
    wire [CW-1:0] cnt_i   = dut.u_dp.words_done;
    wire          c_load  = dut.u_dp.load_init;
    wire          c_latch = dut.u_dp.latch_rdata;
    wire          c_comm  = dut.u_dp.commit_word;

    // ------------------------------------------------------------------
    // Mo hinh cap bus (thay M3)
    // ------------------------------------------------------------------
    integer grant_delay, yield_cycles, g_cnt;
    reg     grant_block;
    reg [1:0] g_st;
    localparam G_OFF = 0, G_WAIT = 1, G_ON = 2;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            bus_granted <= 1'b0;
            g_st        <= G_OFF;
            g_cnt       <= 0;
        end else begin
            case (g_st)
                G_OFF: if (task_start_pulse && !grant_block) begin
                    g_st  <= G_WAIT;
                    g_cnt <= grant_delay;
                end
                G_WAIT: if (g_cnt == 0) begin
                    bus_granted <= 1'b1;
                    g_st        <= G_ON;
                end else g_cnt <= g_cnt - 1;
                G_ON: if (core_done_pulse || mem_timeout_pulse) begin
                    bus_granted <= 1'b0;
                    g_st        <= G_OFF;
                end else if (cfg_mode && word_done_pulse) begin
                    bus_granted <= 1'b0;
                    g_st        <= G_WAIT;
                    g_cnt       <= yield_cycles;
                end
                default: g_st <= G_OFF;
            endcase
        end
    end

    // ------------------------------------------------------------------
    // Bo nho mong doi & monitor
    // ------------------------------------------------------------------
    reg [DW-1:0] exp_mem [0:255];
    reg [DW-1:0] orig    [0:255];
    integer      wr_hits [0:255];
    integer n_rd, n_wr, n_wd, n_cd, n_to, n_ram_wr;
    integer errors;
    reg     killed;
    reg [AW-1:0] t_src, t_dst;
    reg [LW-1:0] t_len;

    wire core_rd_acc = req_valid & ~req_write & resp_ready;
    wire core_wr_acc = req_valid &  req_write & resp_ready;
    wire ram_wr_evt  = mem_ready & ~ram_wr_n;

    // Gia tri lay mau o canh truoc
    reg          p_have, p_stall, p_write, p_load, p_latch, p_comm;
    reg [AW-1:0] p_addr, p_a, p_b;
    reg [DW-1:0] p_wdata, p_t, p_rdata;
    reg [CW-1:0] p_cnt;
    reg [AW-1:0] e_addr;

    always @(negedge rst_n) killed = 1'b1;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            p_have  <= 1'b0;
            p_stall <= 1'b0;
        end else begin
            // --- Quyen bus
            if (req_valid && !bus_granted) begin
                $display("[FAIL] %0t req_valid=1 khi bus_granted=0", $time);
                errors = errors + 1;
            end
            // --- Core va RAM phai thay cung mot su kien ghi
            if (core_wr_acc !== ram_wr_evt) begin
                $display("[FAIL] %0t core_wr_acc=%b != ram_wr_evt=%b", $time, core_wr_acc, ram_wr_evt);
                errors = errors + 1;
            end
            // --- Ghi muon
            if (ram_wr_evt && killed) begin
                $display("[FAIL] %0t LATE COMMIT: RAM ghi addr=%h sau khi huy", $time, mem_addr);
                errors = errors + 1;
            end
            // --- latch/commit chi tai canh hoan tat
            if (c_latch !== core_rd_acc || c_comm !== core_wr_acc) begin
                $display("[FAIL] %0t latch/commit lech canh hoan tat", $time);
                errors = errors + 1;
            end

            // --- On dinh trong wait-state
            if (p_stall) begin
                if (!req_valid || req_write !== p_write || req_addr !== p_addr ||
                    req_wdata !== p_wdata) begin
                    $display("[FAIL] %0t Wait-state khong on dinh: v=%b w=%b/%b a=%h/%h d=%h/%h",
                             $time, req_valid, req_write, p_write, req_addr, p_addr, req_wdata, p_wdata);
                    errors = errors + 1;
                end
            end

            // --- Bao toan ngu canh thanh ghi
            if (p_have) begin
                if (p_load) begin
                    if (reg_a !== cfg_src || reg_b !== cfg_dst || cnt_i !== 0 || reg_t !== 0) begin
                        $display("[FAIL] %0t load_init nap sai", $time);
                        errors = errors + 1;
                    end
                end else if (p_comm) begin
                    if (reg_a !== p_a + 1'b1 || reg_b !== p_b + 1'b1 || cnt_i !== p_cnt + 1'b1) begin
                        $display("[FAIL] %0t commit_word tang sai", $time);
                        errors = errors + 1;
                    end
                end else if (reg_a !== p_a || reg_b !== p_b || cnt_i !== p_cnt) begin
                    $display("[FAIL] %0t RegA/RegB/Cnt_i doi khi khong co load/commit", $time);
                    errors = errors + 1;
                end
                if (!p_load) begin
                    if (p_latch ? (reg_t !== p_rdata) : (reg_t !== p_t)) begin
                        $display("[FAIL] %0t RegT sai (latch=%b)", $time, p_latch);
                        errors = errors + 1;
                    end
                end
            end

            // --- Doc hoan tat: dung dia chi + du lieu
            if (core_rd_acc) begin
                n_rd   = n_rd + 1;
                e_addr = t_src + cnt_i[AW-1:0];
                if (cnt_i >= {1'b0, t_len} || req_addr !== e_addr || resp_rdata !== orig[e_addr]) begin
                    $display("[FAIL] %0t READ sai: addr=%h (mong %h) data=%h cnt=%0d",
                             $time, req_addr, e_addr, resp_rdata, cnt_i);
                    errors = errors + 1;
                end
            end
            // --- Ghi hoan tat: dung dia chi, du lieu, 1 lan
            if (core_wr_acc) begin
                n_wr   = n_wr + 1;
                e_addr = t_dst + cnt_i[AW-1:0];
                if (cnt_i >= {1'b0, t_len} || req_addr !== e_addr ||
                    req_wdata !== orig[(t_src + cnt_i[AW-1:0]) & 8'hFF]) begin
                    $display("[FAIL] %0t WRITE sai: addr=%h (mong %h) data=%h cnt=%0d",
                             $time, req_addr, e_addr, req_wdata, cnt_i);
                    errors = errors + 1;
                end
                wr_hits[req_addr] = wr_hits[req_addr] + 1;
                if (wr_hits[req_addr] > 1) begin
                    $display("[FAIL] %0t O nho %h bi ghi %0d lan", $time, req_addr, wr_hits[req_addr]);
                    errors = errors + 1;
                end
                exp_mem[req_addr] = req_wdata;
            end
            if (ram_wr_evt) n_ram_wr = n_ram_wr + 1;

            if (word_done_pulse)   n_wd = n_wd + 1;
            if (core_done_pulse)   n_cd = n_cd + 1;
            if (mem_timeout_pulse) n_to = n_to + 1;
            if (mem_timeout_pulse || bus_timeout_abort) killed = 1'b1;
            if (task_start_pulse)  killed = 1'b0;

            // --- Lay mau cho canh sau
            p_have  <= 1'b1;
            p_stall <= req_valid & ~resp_ready & ~mem_timeout_pulse & ~bus_timeout_abort;
            p_write <= req_write;
            p_addr  <= req_addr;
            p_wdata <= req_wdata;
            p_load  <= c_load;
            p_latch <= c_latch;
            p_comm  <= c_comm;
            p_rdata <= resp_rdata;
            p_a     <= reg_a;
            p_b     <= reg_b;
            p_t     <= reg_t;
            p_cnt   <= cnt_i;
        end
    end

    // ------------------------------------------------------------------
    // Tien ich
    // ------------------------------------------------------------------
    integer i, k, err0, t_start, t_end, n_pass, n_tests;

    task init_mem(input integer pattern);
        reg [7:0] v;
        begin
            for (i = 0; i < 256; i = i + 1) begin
                case (pattern)
                    0: v = (i * 37 + 11) ^ 8'h5A;
                    1: case (i % 4) 0: v = 8'h00; 1: v = 8'hFF; 2: v = 8'hAA; default: v = 8'h55; endcase
                    default: v = i[7:0];
                endcase
                u_ram.mem[i] = v;
                exp_mem[i]   = v;
            end
        end
    endtask

    task compare_mem;
        integer bad;
        begin
            bad = 0;
            for (i = 0; i < 256; i = i + 1)
                if (u_ram.mem[i] !== exp_mem[i]) begin
                    if (bad < 5)
                        $display("[FAIL] RAM[%h]=%h mong %h", i, u_ram.mem[i], exp_mem[i]);
                    bad = bad + 1;
                end
            if (bad) errors = errors + 1;
        end
    endtask

    task check(input cond, input [8*64-1:0] msg);
        if (!cond) begin
            $display("[FAIL] %0t %0s", $time, msg);
            errors = errors + 1;
        end
    endtask

    // Khoi dong 1 tac vu (khong cho ket thuc)
    task start_task(input [7:0] src, input [7:0] dst, input [7:0] len, input mode,
                    input [3:0] lat, input integer gdelay, input integer ycyc,
                    input swrite, input integer sn);
        begin
            @(negedge clk);
            cfg_src = src; cfg_dst = dst; cfg_len = len; cfg_mode = mode;
            cfg_latency = lat; grant_delay = gdelay; yield_cycles = ycyc;
            stall_is_write = swrite; stall_left = sn;
            t_src = src; t_dst = dst; t_len = len;
            for (i = 0; i < 256; i = i + 1) begin
                orig[i]    = exp_mem[i];
                wr_hits[i] = 0;
            end
            n_rd = 0; n_wr = 0; n_wd = 0; n_cd = 0; n_to = 0; n_ram_wr = 0;
            err0 = errors;
            task_start_pulse = 1'b1;
            @(negedge clk);
            task_start_pulse = 1'b0;
            t_start = $time;
        end
    endtask

    task finish_test(input [8*48-1:0] name);
        begin
            n_tests = n_tests + 1;
            if (errors == err0) begin
                n_pass = n_pass + 1;
                $display("[PASS] %0s | rd=%0d wr=%0d word_done=%0d core_done=%0d mem_to=%0d | %0d cycles",
                         name, n_rd, n_wr, n_wd, n_cd, n_to, (t_end - t_start) / 10);
            end else
                $display("[FAIL] %0s (%0d loi)", name, errors - err0);
        end
    endtask

    // Chay tron 1 tac vu va kiem tra ket qua
    task run_task(input [8*48-1:0] name,
                  input [7:0] src, input [7:0] dst, input [7:0] len, input mode,
                  input [3:0] lat, input integer gdelay, input integer ycyc,
                  input swrite, input integer sn, input expect_to);
        begin
            start_task(src, dst, len, mode, lat, gdelay, ycyc, swrite, sn);
            k = 0;
            while (n_cd == 0 && n_to == 0 && k < 20000) begin
                @(negedge clk);
                k = k + 1;
            end
            t_end = $time;
            check(k < 20000, "Treo: khong co core_done / mem_timeout");
            repeat (12) @(negedge clk);   // quan sat them: khong ghi muon
            check(st == S_IDLE && !req_valid, "Khong ve S_IDLE sau ket thuc");
            if (!expect_to) begin
                check(n_cd == 1 && n_to == 0, "core_done != 1 hoac co mem_timeout");
                check(n_rd == len && n_wr == len && n_ram_wr == len, "So read/write != LEN");
                check(n_wd == len - 1, "word_done_pulse != LEN-1");
                check(cnt_i == len, "Cnt_i != LEN");
                check(reg_a == ((src + len) & 8'hFF) && reg_b == ((dst + len) & 8'hFF),
                      "RegA/RegB cuoi sai");
            end else begin
                check(n_to == 1 && n_cd == 0, "Mong mem_timeout_pulse dung 1 lan");
                check(n_wr < len, "Co ghi du LEN du da timeout");
            end
            compare_mem;
            finish_test(name);
        end
    endtask

    // T15: reset giua chung roi kiem tra huy sach
    //   which = 0: Read-wait, 1: Write-wait, 2: Yield-bus (dang cho cap lai bus),
    //           3: dung chu ky S_YIELD_BUS (chi keo dai 1 chu ky ngay sau commit)
    task reset_mid(input [8*48-1:0] name, input integer which);
        integer wr_before;
        begin
            case (which)
                0: start_task(8'h20, 8'hA0, 8'd4, 1'b0, 4'd0, 0, 0, 1'b0, 30);
                1: start_task(8'h20, 8'hA0, 8'd4, 1'b0, 4'd0, 0, 0, 1'b1, 30);
                default: start_task(8'h20, 8'hA0, 8'd4, 1'b1, 4'd0, 0, 12, 1'b0, 0);
            endcase
            k = 0;
            case (which)
                0: while (!(st == S_READ_REQ  && stall_left < 25) && k < 500) begin @(negedge clk); k = k + 1; end
                1: while (!(st == S_WRITE_REQ && stall_left < 25) && k < 500) begin @(negedge clk); k = k + 1; end
                2: begin
                    while (n_wd < 1 && k < 500) begin @(negedge clk); k = k + 1; end
                    repeat (3) @(negedge clk);
                end
                default: while (st != S_YIELD_BUS && k < 500) begin @(negedge clk); k = k + 1; end
            endcase
            t_end = $time;
            check(k < 500, "Khong toi duoc diem reset mong muon");
            if (which == 2)
                check(st == S_WAIT_GRANT, "Khong o pha cho cap lai bus");
            else if (which == 3)
                check(st == S_YIELD_BUS, "Khong o dung chu ky S_YIELD_BUS");
            else
                check(req_valid && !resp_ready, "Khong o pha wait-state");
            wr_before = n_ram_wr;

            rst_n = 1'b0;
            #1;
            check(!req_valid && st == S_IDLE, "rst_n khong huy req_valid ngay");
            repeat (2) @(negedge clk);
            check(!req_valid && cnt_i == 0, "Trong reset van con req / Cnt_i");
            rst_n = 1'b1;
            stall_left = 0;
            repeat (15) @(negedge clk);
            check(n_ram_wr == wr_before, "Co ghi RAM sau reset");
            check(st == S_IDLE && !req_valid, "Khong o S_IDLE sau reset");
            check(which < 2 || n_ram_wr == 1, "Yield: word 0 phai da ghi xong truoc reset");
            compare_mem;
            finish_test(name);
        end
    endtask

    // ------------------------------------------------------------------
    // Kich ban
    // ------------------------------------------------------------------
    initial begin
        errors = 0; n_pass = 0; n_tests = 0;
        rst_n = 1'b0; task_start_pulse = 1'b0; bus_timeout_abort = 1'b0;
        cfg_mode = 1'b0; cfg_src = 0; cfg_dst = 0; cfg_len = 0; cfg_latency = 0;
        grant_delay = 0; yield_cycles = 0; grant_block = 1'b0;
        stall_is_write = 1'b0; stall_left = 0;
        t_src = 0; t_dst = 0; t_len = 0;
        n_rd = 0; n_wr = 0; n_wd = 0; n_cd = 0; n_to = 0; n_ram_wr = 0;
        init_mem(0);
        repeat (3) @(negedge clk);
        check(!req_valid && st == S_IDLE, "Reset: req_valid phai = 0");
        rst_n = 1'b1;
        repeat (2) @(negedge clk);

        // ---------------- T03 / T04 / T05 ----------------
        run_task("T03 LEN=1 Burst 0-wait",         8'h10, 8'h80, 8'd1,   1'b0, 4'd0, 0, 0, 1'b0, 0, 1'b0);
        run_task("T03 LEN=1 CycleSteal 0-wait",    8'h11, 8'h90, 8'd1,   1'b1, 4'd0, 2, 5, 1'b0, 0, 1'b0);
        run_task("T04 LEN=5 Burst 0-wait",         8'h10, 8'h30, 8'd5,   1'b0, 4'd0, 0, 0, 1'b0, 0, 1'b0);
        run_task("T04 LEN=5 Burst lat=2",          8'h40, 8'h60, 8'd5,   1'b0, 4'd2, 3, 0, 1'b0, 0, 1'b0);
        run_task("CS ctx LEN=5 yield=5",           8'h10, 8'h30, 8'd5,   1'b1, 4'd0, 1, 5, 1'b0, 0, 1'b0);
        init_mem(1);
        run_task("T05 SRC=0 DST=128 LEN=128 Burst",8'h00, 8'h80, 8'd128, 1'b0, 4'd0, 0, 0, 1'b0, 0, 1'b0);
        init_mem(2);
        run_task("T05 LEN=128 CycleSteal lat=1",   8'h00, 8'h80, 8'd128, 1'b1, 4'd1, 1, 5, 1'b0, 0, 1'b0);

        // ---------------- T09 / T10 ----------------
        init_mem(0);
        run_task("T09 Read stall 1 (LEN=4)",       8'h05, 8'hC0, 8'd4,   1'b0, 4'd0, 0, 0, 1'b0, 1, 1'b0);
        run_task("T09 Read stall 2 (LEN=4)",       8'h05, 8'hC8, 8'd4,   1'b0, 4'd0, 0, 0, 1'b0, 2, 1'b0);
        run_task("T09 Read stall 7 (LEN=4)",       8'h05, 8'hD0, 8'd4,   1'b0, 4'd0, 0, 0, 1'b0, 7, 1'b0);
        run_task("T10 Write stall 1 (LEN=4)",      8'h05, 8'hD8, 8'd4,   1'b0, 4'd0, 0, 0, 1'b1, 1, 1'b0);
        run_task("T10 Write stall 2 (LEN=4)",      8'h05, 8'hE0, 8'd4,   1'b0, 4'd0, 0, 0, 1'b1, 2, 1'b0);
        run_task("T10 Write stall 7 (LEN=4)",      8'h05, 8'hE8, 8'd4,   1'b0, 4'd0, 0, 0, 1'b1, 7, 1'b0);
        run_task("T09/T10 RAM lat=1 all (LEN=8)",  8'h00, 8'h40, 8'd8,   1'b0, 4'd1, 0, 0, 1'b0, 0, 1'b0);
        run_task("T09/T10 RAM lat=2 all (LEN=8)",  8'h08, 8'h50, 8'd8,   1'b1, 4'd2, 0, 3, 1'b0, 0, 1'b0);
        run_task("T09/T10 RAM lat=7 all (LEN=8)",  8'h10, 8'h60, 8'd8,   1'b0, 4'd7, 0, 0, 1'b0, 0, 1'b0);

        // ---------------- T14 MEM_TIMEOUT ----------------
        init_mem(0);
        run_task("T14 Read stall 63 -> OK",        8'h10, 8'h80, 8'd3,   1'b0, 4'd0, 0, 0, 1'b0, 63, 1'b0);
        run_task("T14 Read stall 64 -> MEM_TO",    8'h10, 8'h90, 8'd3,   1'b0, 4'd0, 0, 0, 1'b0, 64, 1'b1);
        check(n_rd == 0 && n_wr == 0, "T14 read TO: khong duoc co giao dich nao hoan tat");
        run_task("T14 Write stall 63 -> OK",       8'h10, 8'hA0, 8'd3,   1'b0, 4'd0, 0, 0, 1'b1, 63, 1'b0);
        run_task("T14 Write stall 64 -> MEM_TO",   8'h10, 8'hB0, 8'd3,   1'b0, 4'd0, 0, 0, 1'b1, 64, 1'b1);
        check(n_rd == 1 && n_wr == 0, "T14 write TO: 1 read, 0 write");
        run_task("T14 Write stall 64 CS -> MEM_TO",8'h10, 8'hC0, 8'd4,   1'b1, 4'd0, 0, 4, 1'b1, 64, 1'b1);
        run_task("T14 Recovery task sau TO",       8'h10, 8'hB0, 8'd3,   1'b0, 4'd0, 0, 0, 1'b0, 0, 1'b0);

        // ---------------- T15 Reset giua chung ----------------
        reset_mid("T15 rst_n trong Read-wait",  0);
        run_task("T15 Restart sau Read-wait",      8'h20, 8'hA0, 8'd4,   1'b0, 4'd0, 0, 0, 1'b0, 0, 1'b0);
        init_mem(0);
        reset_mid("T15 rst_n trong Write-wait", 1);
        run_task("T15 Restart sau Write-wait",     8'h20, 8'hA0, 8'd4,   1'b1, 4'd1, 0, 2, 1'b0, 0, 1'b0);
        init_mem(0);
        reset_mid("T15 rst_n trong Yield-bus",  2);
        init_mem(0);
        run_task("T15 Restart sau Yield-bus",      8'h20, 8'hA0, 8'd4,   1'b1, 4'd0, 0, 5, 1'b0, 0, 1'b0);
        init_mem(0);
        reset_mid("T15 rst_n dung chu ky S_YIELD_BUS", 3);
        init_mem(0);
        run_task("T15 Restart sau S_YIELD_BUS",    8'h20, 8'hA0, 8'd4,   1'b1, 4'd0, 0, 5, 1'b0, 0, 1'b0);

        // ---------------- Huy bang bus_timeout_abort ----------------
        grant_block = 1'b1;
        start_task(8'h10, 8'h80, 8'd5, 1'b0, 4'd0, 0, 0, 1'b0, 0);
        repeat (10) @(negedge clk);
        check(st == S_WAIT_GRANT && !req_valid, "Abort: phai cho grant o S_WAIT_GRANT");
        bus_timeout_abort = 1'b1;
        @(negedge clk);
        bus_timeout_abort = 1'b0;
        t_end = $time;
        check(st == S_IDLE, "Abort: khong ve S_IDLE");
        repeat (10) @(negedge clk);
        check(n_ram_wr == 0 && n_rd == 0, "Abort: khong duoc co giao dich");
        grant_block = 1'b0;
        compare_mem;
        finish_test("bus_timeout_abort khi cho grant");
        run_task("Restart sau bus_timeout_abort",  8'h10, 8'h80, 8'd5,   1'b0, 4'd0, 0, 0, 1'b0, 0, 1'b0);

        // ---------------- Tong ket ----------------
        $display("==================================================");
        if (errors == 0 && n_pass == n_tests) begin
            $display("TB_CORE_WAIT: ALL PASS (%0d/%0d tests)", n_pass, n_tests);
            $finish;
        end else begin
            $display("TB_CORE_WAIT: FAIL (%0d/%0d tests pass, %0d loi)", n_pass, n_tests, errors);
            $fatal(1, "tb_core_wait FAILED");
        end
    end

    // Watchdog chong treo
    initial begin
        #5_000_000;
        $fatal(1, "WATCHDOG: tb_core_wait treo");
    end

endmodule
