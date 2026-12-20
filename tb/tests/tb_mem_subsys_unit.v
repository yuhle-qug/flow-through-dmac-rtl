// Unit test tu kiem tra cua M1: regn, counter_n, dmac_mem_adapter, sync_ram_wait.
// Dong gop cap phan he cho T08, T09, T10. Loi -> $fatal (ma thoat khac 0).
`timescale 1ns/1ps
module tb_mem_subsys_unit;

    reg clk = 1'b0;
    reg rst_n = 1'b1;
    always #5 clk = ~clk;

    integer checks = 0;
    integer errors = 0;

    task check(input ok, input [8*64-1:0] name);
        begin
            checks = checks + 1;
            if (ok !== 1'b1) begin
                errors = errors + 1;
                $display("[FAIL @ %0t] %0s", $time, name);
            end
        end
    endtask

    // ---- regn / counter_n ------------------------------------------------
    reg        r_clr = 0, r_en = 0;
    reg  [7:0] r_d = 0;
    wire [7:0] r_q;
    regn #(.WIDTH(8)) u_reg (
        .clk(clk), .rst_n(rst_n), .clr(r_clr), .en(r_en), .d(r_d), .q(r_q));

    reg        c_load = 0, c_en = 0;
    reg  [8:0] c_d = 0;
    wire [8:0] c_q;
    counter_n #(.WIDTH(9)) u_cnt (
        .clk(clk), .rst_n(rst_n), .load(c_load), .en(c_en), .d(c_d), .count(c_q));

    // ---- core gia lap -> adapter -> RAM ----------------------------------
    reg        granted = 0, req_valid = 0, req_write = 0;
    reg  [7:0] req_addr = 0, req_wdata = 0;
    reg  [3:0] latency = 0;
    wire       resp_ready, bus_oe, mem_rd_n, mem_wr_n, mem_ready;
    wire [7:0] resp_rdata, mem_addr, mem_wdata, mem_rdata;

    dmac_mem_adapter u_adapter (
        .clk(clk), .rst_n(rst_n), .bus_granted(granted),
        .req_valid(req_valid), .req_write(req_write),
        .req_addr(req_addr), .req_wdata(req_wdata),
        .resp_ready(resp_ready), .resp_rdata(resp_rdata),
        .bus_oe(bus_oe), .mem_rd_n(mem_rd_n), .mem_wr_n(mem_wr_n),
        .mem_addr(mem_addr), .mem_wdata(mem_wdata),
        .mem_rdata(mem_rdata), .mem_ready(mem_ready));

    sync_ram_wait u_ram (
        .clk(clk), .rst_n(rst_n), .cfg_latency(latency),
        .mem_rd_n(mem_rd_n), .mem_wr_n(mem_wr_n),
        .mem_addr(mem_addr), .mem_wdata(mem_wdata),
        .mem_rdata(mem_rdata), .mem_ready(mem_ready));

    integer wr_commits = 0;
    always @(posedge clk)
        if (!mem_wr_n && mem_ready) wr_commits = wr_commits + 1;

    // Mot giao dich; goi ngay sau negedge. Giu req_valid = 1 khi tra ve de
    // co the noi tiep giao dich sau khong co chu ky nghi.
    task txn(input wr, input [7:0] a, input [7:0] d, output [7:0] q);
        integer stalls;
        reg [7:0] old;
        begin
            old = u_ram.mem[a];
            stalls = 0;
            req_valid = 1; req_write = wr; req_addr = a; req_wdata = d;
            #1;
            check(mem_rd_n === wr && mem_wr_n === !wr, "cuc tinh rd_n/wr_n");
            check(mem_addr === a && (!wr || mem_wdata === d), "dia chi/du lieu ra bus");
            while (resp_ready !== 1'b1 && stalls < 40) begin
                check(u_ram.mem[a] === old, "RAM khong doi trong luc stall");
                @(negedge clk); #1;
                stalls = stalls + 1;
            end
            check(stalls == latency, "so chu ky stall dung bang cfg_latency");
            check(u_ram.mem[a] === old, "RAM chua ghi truoc canh commit");
            q = resp_rdata;
            @(negedge clk);
            check(u_ram.mem[a] === (wr ? d : old), "noi dung RAM sau commit");
        end
    endtask

    task idle;
        begin
            req_valid = 0;
            @(negedge clk);
        end
    endtask

    integer i, k, commits0;
    reg [7:0] q;
    reg [7:0] pat [0:3];
    reg [3:0] lat [0:5];

    initial begin
        pat[0] = 8'h00; pat[1] = 8'hFF; pat[2] = 8'hAA; pat[3] = 8'h55;
        lat[0] = 0; lat[1] = 1; lat[2] = 2; lat[3] = 5; lat[4] = 7; lat[5] = 15;

        // 1. regn
        #1 rst_n = 0;                      // Tao canh xuong that cho reset bat dong bo
        #1 check(r_q === 8'd0 && c_q === 9'd0, "reset dau");
        @(negedge clk) rst_n = 1;
        r_d = 8'hA5; r_en = 1;             @(negedge clk) check(r_q === 8'hA5, "regn nap");
        r_d = 8'h3C; r_en = 0;             @(negedge clk) check(r_q === 8'hA5, "regn giu");
        r_en = 1; r_clr = 1;               @(negedge clk) check(r_q === 8'h00, "regn clr > en");
        r_clr = 0;                         @(negedge clk) check(r_q === 8'h3C, "regn nap lai");
        r_en = 0;

        // 2. counter_n
        c_en = 1;
        repeat (256) @(negedge clk);
        check(c_q === 9'd256, "counter dem toi 256");
        c_en = 0;                          @(negedge clk) check(c_q === 9'd256, "counter giu");
        c_en = 1; c_load = 1; c_d = 9'd7;  @(negedge clk) check(c_q === 9'd7, "counter load > en");
        c_load = 0;                        @(negedge clk) check(c_q === 9'd8, "counter dem tiep");
        c_en = 0;
        #1 rst_n = 0;
        #1 check(r_q === 8'd0 && c_q === 9'd0, "reset bat dong bo");
        @(negedge clk) rst_n = 1;

        // 3. Chua co quyen bus: khong phat lenh, khong ready, khong ghi
        latency = 0; commits0 = wr_commits;
        req_valid = 1; req_addr = 8'h20; req_wdata = 8'hEE;
        for (i = 0; i < 6; i = i + 1) begin
            req_write = i[0];
            #1 check(mem_rd_n && mem_wr_n && !resp_ready && !bus_oe, "khoa theo bus_granted");
            @(negedge clk);
        end
        check(u_ram.mem[8'h20] === 8'h00 && wr_commits == commits0, "khong ghi khi chua grant");
        idle;
        granted = 1;
        #1 check(bus_oe && mem_rd_n && mem_wr_n, "grant nhung khong co yeu cau");
        @(negedge clk);

        // 4. T08/T09/T10: mau du lieu x do tre, ghi-doc noi tiep khong nghi
        for (k = 0; k < 6; k = k + 1) begin
            latency = lat[k];
            for (i = 0; i < 4; i = i + 1) begin
                commits0 = wr_commits;
                txn(1, 8'h40 + i[7:0], pat[i], q);
                txn(0, 8'h40 + i[7:0], 8'h00, q);
                check(q === pat[i], "doc lai dung mau");
                check(wr_commits == commits0 + 1, "ghi commit dung 1 lan");
            end
            idle;
        end

        // 5. T08: mau theo dia chi tren toan bo 256 byte
        latency = 0;
        for (i = 0; i < 256; i = i + 1) txn(1, i[7:0], i[7:0] ^ 8'h5A, q);
        for (i = 0; i < 256; i = i + 1) begin
            txn(0, i[7:0], 8'h00, q);
            check(q === (i[7:0] ^ 8'h5A), "mau theo dia chi");
        end
        idle;

        // 6. Rut yeu cau o chu ky cho thu 2: khong ghi muon, bo dem cho ve 0
        latency = 5; commits0 = wr_commits;
        req_valid = 1; req_write = 1; req_addr = 8'h10; req_wdata = 8'hEE;
        repeat (2) @(negedge clk);
        req_valid = 0;
        repeat (10) @(negedge clk);
        check(u_ram.mem[8'h10] === 8'h4A && wr_commits == commits0, "huy: khong ghi muon");
        txn(0, 8'h10, 8'h00, q);           // txn kiem tra lai du 5 chu ky stall
        check(q === 8'h4A, "huy: doc lai gia tri cu");
        idle;

        // 7. Reset giua luc cho ghi: huy giao dich, giu noi dung RAM
        commits0 = wr_commits;
        req_valid = 1; req_write = 1; req_addr = 8'h11; req_wdata = 8'hEE;
        repeat (3) @(negedge clk);
        rst_n = 0;
        #1 check(!resp_ready, "reset: khong ready");
        repeat (2) @(negedge clk);
        req_valid = 0; rst_n = 1;
        repeat (10) @(negedge clk);
        check(u_ram.mem[8'h11] === 8'h4B && wr_commits == commits0, "reset: khong ghi muon");
        txn(1, 8'h11, 8'h77, q);
        idle;

        if (errors != 0)
            $fatal(1, "M1 UNIT TEST FAIL: %0d/%0d check loi", errors, checks);
        $display("M1 UNIT TEST PASS: %0d check", checks);
        $finish;
    end

    initial begin
        #1000000;
        $fatal(1, "M1 UNIT TEST FAIL: qua thoi gian mo phong");
    end

endmodule
