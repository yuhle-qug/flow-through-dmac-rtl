`timescale 1ns/1ps
module bus_arbiter #(
    parameter ADDR_WIDTH = 8,
    parameter DATA_WIDTH = 8
) (
    input  wire                  clk,
    input  wire                  rst_n,


    input  wire                  cpu_req,
    output wire                  cpu_grant,
    input  wire                  cpu_rd_n,
    input  wire                  cpu_wr_n,
    input  wire [ADDR_WIDTH-1:0] cpu_addr,
    input  wire [DATA_WIDTH-1:0] cpu_wdata,
    output wire [DATA_WIDTH-1:0] cpu_rdata,
    output wire                  cpu_ready,


    input  wire                  dma_hreq,
    output wire                  dma_hlda,
    input  wire                  dma_bus_oe,
    input  wire                  dma_rd_n,
    input  wire                  dma_wr_n,
    input  wire [ADDR_WIDTH-1:0] dma_addr,
    input  wire [DATA_WIDTH-1:0] dma_wdata,
    output wire [DATA_WIDTH-1:0] dma_rdata,
    output wire                  dma_ready,


    output wire                  ram_rd_n,
    output wire                  ram_wr_n,
    output wire [ADDR_WIDTH-1:0] ram_addr,
    output wire [DATA_WIDTH-1:0] ram_wdata,
    input  wire [DATA_WIDTH-1:0] ram_rdata,
    input  wire                  ram_ready
);

    localparam IDLE=0, CPU=1, DMA=2;
    reg [1:0] owner;
    assign cpu_grant = owner == CPU;
    assign dma_hlda = owner == DMA;
    wire use_cpu = cpu_grant && cpu_req;
    wire use_dma = dma_hlda && dma_bus_oe && dma_hreq;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) owner <= IDLE;
        else case (owner)
            IDLE: if (dma_hreq) owner <= DMA;
                  else if (cpu_req) owner <= CPU;
            CPU: if (!cpu_req || (cpu_rd_n && cpu_wr_n) || ram_ready) begin
                if (dma_hreq) owner <= DMA;
                else if (!cpu_req) owner <= IDLE;
            end
            // Serve a waiting CPU before considering another DMA request.
            DMA: if (!dma_hreq) owner <= cpu_req ? CPU : IDLE;
            default: owner <= IDLE;
        endcase
    end

    assign ram_rd_n = use_dma ? dma_rd_n : use_cpu ? cpu_rd_n : 1'b1;
    assign ram_wr_n = use_dma ? dma_wr_n : use_cpu ? cpu_wr_n : 1'b1;
    assign ram_addr = use_dma ? dma_addr : use_cpu ? cpu_addr : 0;
    assign ram_wdata = use_dma ? dma_wdata : use_cpu ? cpu_wdata : 0;
    assign dma_ready = use_dma && ram_ready;
    assign cpu_ready = use_cpu && ram_ready;
    assign cpu_rdata = use_cpu ? ram_rdata : 0;
    assign dma_rdata = use_dma ? ram_rdata : 0;
endmodule
