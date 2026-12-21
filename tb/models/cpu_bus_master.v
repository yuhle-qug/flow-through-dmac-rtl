`timescale 1ns/1ps
module cpu_bus_master #(
    parameter ADDR_WIDTH = 8,
    parameter DATA_WIDTH = 8
) (
    input  wire                  clk,
    input  wire                  rst_n,
    input  wire                  enable_traffic,
    input  wire [3:0]            req_gap_cycles,
    input  wire [ADDR_WIDTH-1:0] safe_base_addr,

    output reg                   cpu_req,
    input  wire                  cpu_grant,
    output wire                  cpu_rd_n,
    output wire                  cpu_wr_n,
    output reg  [ADDR_WIDTH-1:0] cpu_addr,
    output reg  [DATA_WIDTH-1:0] cpu_wdata,
    input  wire [DATA_WIDTH-1:0] cpu_rdata,
    input  wire                  cpu_ready,


    output reg  [31:0]           stat_done_reqs,
    output reg  [31:0]           stat_bus_stall_cycles,
    output reg  [31:0]           stat_max_req_latency
);

    reg [3:0] gap;
    reg [31:0] latency;
    assign cpu_rd_n = !(cpu_req && cpu_grant);
    assign cpu_wr_n = 1'b1;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cpu_req <= 0;
            cpu_addr <= 0;
            cpu_wdata <= 0;
            gap <= 0;
            latency <= 0;
            stat_done_reqs <= 0;
            stat_bus_stall_cycles <= 0;
            stat_max_req_latency <= 0;
        end else if (cpu_req) begin
            // Finish outstanding reads even if traffic generation stops.
            if (!cpu_grant) stat_bus_stall_cycles <= stat_bus_stall_cycles + 1;
            if (cpu_grant && cpu_ready) begin
                stat_done_reqs <= stat_done_reqs + 1;
                if (latency + 1 > stat_max_req_latency)
                    stat_max_req_latency <= latency + 1;
                latency <= 0;
                cpu_req <= enable_traffic && req_gap_cycles == 0;
                cpu_addr <= safe_base_addr;
                gap <= req_gap_cycles;
            end else latency <= latency + 1;
        end else if (gap > 1) gap <= gap - 1'b1;
        else begin
            gap <= 0;
            cpu_req <= enable_traffic;
            cpu_addr <= safe_base_addr;
        end
    end
endmodule
