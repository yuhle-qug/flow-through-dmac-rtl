`timescale 1ns/1ps
// dmac_mem_adapter: cau noi to hop giua core va bus bo nho he thong.
//  - Khong phat lenh doc/ghi khi chua co quyen bus (bus_granted = 0).
//  - Noi duy nhat doi cuc tinh active-high (core) sang active-low (bus).
// clk, rst_n co trong hop dong cong nhung khoi nay khong can trang thai.
// Chu so huu: M1.
module dmac_mem_adapter #(
    parameter ADDR_WIDTH = 8,
    parameter DATA_WIDTH = 8
) (
    input  wire                  clk,
    input  wire                  rst_n,
    input  wire                  bus_granted,

    // Phia core
    input  wire                  req_valid,
    input  wire                  req_write,   // 0: Read, 1: Write
    input  wire [ADDR_WIDTH-1:0] req_addr,
    input  wire [DATA_WIDTH-1:0] req_wdata,
    output wire                  resp_ready,
    output wire [DATA_WIDTH-1:0] resp_rdata,

    // Phia bus bo nho
    output wire                  bus_oe,
    output wire                  mem_rd_n,
    output wire                  mem_wr_n,
    output wire [ADDR_WIDTH-1:0] mem_addr,
    output wire [DATA_WIDTH-1:0] mem_wdata,
    input  wire [DATA_WIDTH-1:0] mem_rdata,
    input  wire                  mem_ready
);

    wire active_req = bus_granted & req_valid;

    assign bus_oe     = bus_granted;
    assign mem_rd_n   = ~(active_req & ~req_write);
    assign mem_wr_n   = ~(active_req &  req_write);
    assign mem_addr   = active_req ? req_addr  : {ADDR_WIDTH{1'b0}};
    assign mem_wdata  = active_req ? req_wdata : {DATA_WIDTH{1'b0}};

    // Bo qua mem_ready khi DMAC khong co giao dich cua chinh minh
    assign resp_ready = active_req & mem_ready;
    assign resp_rdata = mem_rdata;

endmodule
