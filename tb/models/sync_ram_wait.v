`timescale 1ns/1ps
// sync_ram_wait: RAM co wait-state cau hinh duoc (chi dung mo phong).
//  - Moi giao dich cho dung cfg_latency chu ky roi mem_ready = 1 trong 1 chu ky.
//  - Ghi dung 1 lan, tai posedge clk co mem_ready = 1.
//  - Rut yeu cau khi dang cho: xoa wait_cnt, khong ghi (chong ghi muon).
//  - rst_n huy giao dich dang cho nhung khong xoa noi dung RAM.
//  - DEFAULT_LATENCY chi dung khi cfg_latency khong duoc noi (X/Z).
// Testbench cap top truy cap truc tiep mang `mem`: khong doi ten. Chu so huu: M1.
module sync_ram_wait #(
    parameter ADDR_WIDTH      = 8,
    parameter DATA_WIDTH      = 8,
    parameter DEFAULT_LATENCY = 1
) (
    input  wire                  clk,
    input  wire                  rst_n,
    input  wire [3:0]            cfg_latency,
    input  wire                  mem_rd_n,
    input  wire                  mem_wr_n,
    input  wire [ADDR_WIDTH-1:0] mem_addr,
    input  wire [DATA_WIDTH-1:0] mem_wdata,
    output wire [DATA_WIDTH-1:0] mem_rdata,
    output wire                  mem_ready
);

    reg [DATA_WIDTH-1:0] mem [0:(1<<ADDR_WIDTH)-1];
    reg [3:0]            wait_cnt;

    wire [3:0] latency = (^cfg_latency === 1'bx) ? DEFAULT_LATENCY[3:0]
                                                 : cfg_latency;

    // Doc va ghi cung luc la sai giao thuc: khong phuc vu
    wire request = mem_rd_n ^ mem_wr_n;

    assign mem_ready = rst_n && request && (wait_cnt >= latency);
    assign mem_rdata = mem[mem_addr];

    integer i;
    initial begin
        for (i = 0; i < (1<<ADDR_WIDTH); i = i + 1)
            mem[i] = {DATA_WIDTH{1'b0}};
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            wait_cnt <= 4'd0;
        else if (!request || mem_ready)
            wait_cnt <= 4'd0;            // Ranh, bi huy, hoac vua hoan tat
        else
            wait_cnt <= wait_cnt + 4'd1;
    end

    always @(posedge clk) begin
        if (mem_ready && !mem_wr_n)
            mem[mem_addr] <= mem_wdata;
    end

endmodule
