`timescale 1ns / 1ps

// =============================================================================
// Module: DMAC (Top-Level Flow-Through DMA Controller)
// Owner : M5 - Le Quang Huy (Integration & Verification Lead)
// Spec  : docs/spec/04_MODULE_INTERFACES.md (Section 5.1)
// =============================================================================

module DMAC #(
    parameter ADDR_WIDTH     = 8,
    parameter DATA_WIDTH     = 8,
    parameter LEN_WIDTH      = 8,
    parameter TIMEOUT_CYCLES = 64
) (
    input  wire                  clk,
    input  wire                  rst_n,

    // 1. CPU Slave Interface (CSR Configuration & Interrupt)
    input  wire                  cs_n,
    input  wire                  ior_n,
    input  wire                  iow_n,
    input  wire [3:0]            ain,
    inout  wire [DATA_WIDTH-1:0] dbin,
    output wire                  irq,

    // 2. Peripheral Trigger & System Bus Arbitration Handshake
    input  wire                  dreq,
    output wire                  hreq,
    input  wire                  hlda,
    output wire                  dack,

    // 3. System Memory Bus Master Interface
    output wire                  bus_oe,
    output wire                  mem_rd_n,
    output wire                  mem_wr_n,
    output wire [ADDR_WIDTH-1:0] mem_addr,
    output wire [DATA_WIDTH-1:0] mem_wdata,
    input  wire [DATA_WIDTH-1:0] mem_rdata,
    input  wire                  mem_ready
);

    localparam COUNT_WIDTH = ADDR_WIDTH + 1;

    // -------------------------------------------------------------------------
    // Bidirectional CPU Data Bus Buffer (Tristate only at Top-Level Boundary)
    // -------------------------------------------------------------------------
    wire [DATA_WIDTH-1:0] dbin_in;
    wire [DATA_WIDTH-1:0] dbin_out;
    wire                  dbin_oe;

    assign dbin_in = dbin;
    assign dbin    = dbin_oe ? dbin_out : {DATA_WIDTH{1'bz}};

    // -------------------------------------------------------------------------
    // Internal Interconnect Wires (Matching 04_MODULE_INTERFACES.md)
    // -------------------------------------------------------------------------
    // CSR <-> Bus Interface & Core
    wire                  cfg_mode;
    wire [ADDR_WIDTH-1:0] cfg_src;
    wire [ADDR_WIDTH-1:0] cfg_dst;
    wire [LEN_WIDTH-1:0]  cfg_len;
    wire                  task_start_pulse;

    // Status & Error Aggregation into CSR
    wire                  hw_done_pulse;
    wire                  hw_err_pulse;
    wire [2:0]            hw_err_code;

    wire                  status_busy;
    wire                  status_done;
    wire                  status_error;
    wire [2:0]            status_error_code;

    // Bus Interface <-> Core & Memory Adapter
    wire                  task_active;
    wire                  bus_granted;
    wire                  bus_timeout_pulse;

    // Core <-> Bus Interface & CSR
    wire                  word_done_pulse;
    wire                  core_done_pulse;
    wire                  mem_timeout_pulse;

    // Core <-> Memory Adapter
    wire                  req_valid;
    wire                  req_write;
    wire [ADDR_WIDTH-1:0] req_addr;
    wire [DATA_WIDTH-1:0] req_wdata;
    wire                  resp_ready;
    wire [DATA_WIDTH-1:0] resp_rdata;

    // Error & Completion Multiplexing (04_MODULE_INTERFACES.md Section 5.1)
    assign hw_done_pulse = core_done_pulse;
    assign hw_err_pulse  = bus_timeout_pulse | mem_timeout_pulse;
    assign hw_err_code   = bus_timeout_pulse ? 3'd3 :
                           (mem_timeout_pulse ? 3'd4 : 3'd0);

    // -------------------------------------------------------------------------
    // 1. Control & Status Register File (Owner: M2 - Thuy Duong)
    //    Internally instantiates dmac_cfg_check for 9-bit RANGE/OVERLAP checks
    // -------------------------------------------------------------------------
    Ctrl_reg_file #(
        .ADDR_WIDTH (ADDR_WIDTH),
        .DATA_WIDTH (DATA_WIDTH),
        .LEN_WIDTH  (LEN_WIDTH)
    ) u_csr (
        .clk              (clk),
        .rst_n            (rst_n),
        .cs_n             (cs_n),
        .ior_n            (ior_n),
        .iow_n            (iow_n),
        .ain              (ain),
        .dbin_in          (dbin_in),
        .dbin_out         (dbin_out),
        .dbin_oe          (dbin_oe),
        .cfg_mode         (cfg_mode),
        .cfg_src          (cfg_src),
        .cfg_dst          (cfg_dst),
        .cfg_len          (cfg_len),
        .task_start_pulse (task_start_pulse),
        .hw_done_pulse    (hw_done_pulse),
        .hw_err_pulse     (hw_err_pulse),
        .hw_err_code      (hw_err_code),
        .busy             (status_busy),
        .done             (status_done),
        .error            (status_error),
        .error_code       (status_error_code),
        .irq              (irq)
    );

    // -------------------------------------------------------------------------
    // 2. Bus Ownership & Mode Handshake FSM (Owner: M3 - Dang Hieu)
    // -------------------------------------------------------------------------
    dma_bus_interface #(
        .TIMEOUT_CYCLES (TIMEOUT_CYCLES)
    ) u_bus_if (
        .clk               (clk),
        .rst_n             (rst_n),
        .dreq              (dreq),
        .hlda              (hlda),
        .hreq              (hreq),
        .dack              (dack),
        .task_start_pulse  (task_start_pulse),
        .cfg_mode          (cfg_mode),
        .word_done_pulse   (word_done_pulse),
        .core_done_pulse   (core_done_pulse),
        .core_abort_pulse  (mem_timeout_pulse),
        .task_active       (task_active),
        .bus_granted       (bus_granted),
        .bus_timeout_pulse (bus_timeout_pulse)
    );

    // -------------------------------------------------------------------------
    // 3. Flow-Through Core: Controller + Datapath (Owner: M4 - Duc Manh)
    // -------------------------------------------------------------------------
    core #(
        .ADDR_WIDTH     (ADDR_WIDTH),
        .DATA_WIDTH     (DATA_WIDTH),
        .LEN_WIDTH      (LEN_WIDTH),
        .COUNT_WIDTH    (COUNT_WIDTH),
        .TIMEOUT_CYCLES (TIMEOUT_CYCLES)
    ) u_core (
        .clk               (clk),
        .rst_n             (rst_n),
        .task_start_pulse  (task_start_pulse),
        .cfg_mode          (cfg_mode),
        .cfg_src           (cfg_src),
        .cfg_dst           (cfg_dst),
        .cfg_len           (cfg_len),
        .bus_granted       (bus_granted),
        .bus_timeout_abort (bus_timeout_pulse),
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

    // -------------------------------------------------------------------------
    // 4. Memory Bus Adapter (Owner: M1 - Minh Thuy)
    // -------------------------------------------------------------------------
    dmac_mem_adapter #(
        .ADDR_WIDTH (ADDR_WIDTH),
        .DATA_WIDTH (DATA_WIDTH)
    ) u_mem_adapter (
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

endmodule
