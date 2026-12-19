
`timescale 1ns/1ps

module dmac_cfg_check #(
    parameter ADDR_WIDTH = 8,
    parameter LEN_WIDTH  = 8
)(
    input  wire [ADDR_WIDTH-1:0] src_addr,
    input  wire [ADDR_WIDTH-1:0] dst_addr,
    input  wire [LEN_WIDTH-1:0]  xfer_len,

    output wire is_zero_len,
    output wire err_range,
    output wire err_overlap,
    output wire cfg_valid
);

    // 1. Extended arithmetic width
    localparam integer SUM_WIDTH =
        ((ADDR_WIDTH > LEN_WIDTH) ? ADDR_WIDTH : LEN_WIDTH) + 1;

    localparam [SUM_WIDTH-1:0] MEM_SIZE =
        {1'b1, {ADDR_WIDTH{1'b0}}};

    // 2. Zero-extension to prevent arithmetic overflow
    wire [SUM_WIDTH-1:0] src_ext;
    wire [SUM_WIDTH-1:0] dst_ext;
    wire [SUM_WIDTH-1:0] len_ext;

    assign src_ext = src_addr;
    assign dst_ext = dst_addr;
    assign len_ext = xfer_len;

    wire [SUM_WIDTH-1:0] src_end;
    wire [SUM_WIDTH-1:0] dst_end;

    assign src_end = src_ext + len_ext;
    assign dst_end = dst_ext + len_ext;

    // 3. Zero-length transfer
    assign is_zero_len = (xfer_len == 0);

    // 4. Address range validation
    assign err_range = !is_zero_len &&
                       ((src_end > MEM_SIZE) ||
                        (dst_end > MEM_SIZE));

    // 5. Source and destination overlap validation
    wire no_overlap;

    assign no_overlap = (src_end <= dst_ext) ||
                        (dst_end <= src_ext);

    assign err_overlap = !is_zero_len &&
                         !err_range &&
                         !no_overlap;

    // 6. Valid non-empty transfer
    assign cfg_valid = !is_zero_len &&
                       !err_range &&
                       !err_overlap;

endmodule
