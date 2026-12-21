`timescale 1ns/1ps
// core: dong goi Controller + datapath cua loi Flow-Through DMAC. Chu so huu: M4.
//   - Pha doc : req_addr = RegA (curr_src_addr)
//   - Pha ghi : req_addr = RegB (curr_dst_addr), req_wdata = RegT (buf_wdata)
module core #(
    parameter ADDR_WIDTH     = 8,
    parameter DATA_WIDTH     = 8,
    parameter LEN_WIDTH      = 8,
    parameter COUNT_WIDTH    = 9,
    parameter TIMEOUT_CYCLES = 64
) (
    input  wire                  clk,
    input  wire                  rst_n,

    input  wire                  task_start_pulse,
    input  wire                  cfg_mode,
    input  wire [ADDR_WIDTH-1:0] cfg_src,
    input  wire [ADDR_WIDTH-1:0] cfg_dst,
    input  wire [LEN_WIDTH-1:0]  cfg_len,

    input  wire                  bus_granted,
    input  wire                  bus_timeout_abort,

    // Handshake sang Memory Adapter (M1)
    output wire                  req_valid,
    output wire                  req_write,
    output wire [ADDR_WIDTH-1:0] req_addr,
    output wire [DATA_WIDTH-1:0] req_wdata,
    input  wire                  resp_ready,
    input  wire [DATA_WIDTH-1:0] resp_rdata,

    // Xung trang thai ra ngoai
    output wire                  word_done_pulse,
    output wire                  core_done_pulse,
    output wire                  mem_timeout_pulse
);

    wire                   load_init;
    wire                   latch_rdata;
    wire                   commit_word;
    wire                   more_words;
    wire                   last_word;
    wire [ADDR_WIDTH-1:0]  curr_src_addr;
    wire [ADDR_WIDTH-1:0]  curr_dst_addr;
    wire [DATA_WIDTH-1:0]  buf_wdata;
    wire [COUNT_WIDTH-1:0] words_done;

    Controller #(
        .TIMEOUT_CYCLES (TIMEOUT_CYCLES)
    ) u_ctrl (
        .clk               (clk),
        .rst_n             (rst_n),
        .task_start_pulse  (task_start_pulse),
        .cfg_mode          (cfg_mode),
        .bus_granted       (bus_granted),
        .bus_timeout_abort (bus_timeout_abort),
        .more_words        (more_words),
        .last_word         (last_word),
        .load_init         (load_init),
        .latch_rdata       (latch_rdata),
        .commit_word       (commit_word),
        .req_valid         (req_valid),
        .req_write         (req_write),
        .resp_ready        (resp_ready),
        .word_done_pulse   (word_done_pulse),
        .core_done_pulse   (core_done_pulse),
        .mem_timeout_pulse (mem_timeout_pulse)
    );

    datapath #(
        .ADDR_WIDTH  (ADDR_WIDTH),
        .DATA_WIDTH  (DATA_WIDTH),
        .LEN_WIDTH   (LEN_WIDTH),
        .COUNT_WIDTH (COUNT_WIDTH)
    ) u_dp (
        .clk           (clk),
        .rst_n         (rst_n),
        .cfg_src       (cfg_src),
        .cfg_dst       (cfg_dst),
        .cfg_len       (cfg_len),
        .load_init     (load_init),
        .latch_rdata   (latch_rdata),
        .commit_word   (commit_word),
        .resp_rdata    (resp_rdata),
        .curr_src_addr (curr_src_addr),
        .curr_dst_addr (curr_dst_addr),
        .buf_wdata     (buf_wdata),
        .words_done    (words_done),
        .more_words    (more_words),
        .last_word     (last_word)
    );

    assign req_addr  = req_write ? curr_dst_addr : curr_src_addr;
    assign req_wdata = buf_wdata;

endmodule
