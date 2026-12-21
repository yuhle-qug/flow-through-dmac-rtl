`timescale 1ns/1ps

module Ctrl_reg_file #(
    parameter ADDR_WIDTH = 8,
    parameter DATA_WIDTH = 8,
    parameter LEN_WIDTH  = 8
)(
    input  wire clk,
    input  wire rst_n,

    // CPU Slave Interface
    input  wire cs_n,
    input  wire ior_n,
    input  wire iow_n,

    input  wire [3:0] ain,
    input  wire [DATA_WIDTH-1:0] dbin_in,
    output wire [DATA_WIDTH-1:0] dbin_out,
    output wire dbin_oe,

    // DMA Configuration
    output reg cfg_mode,
    output reg [ADDR_WIDTH-1:0] cfg_src,
    output reg [ADDR_WIDTH-1:0] cfg_dst,
    output reg [LEN_WIDTH-1:0] cfg_len,
    output reg task_start_pulse,

    // Hardware Events
    input  wire hw_done_pulse,
    input  wire hw_err_pulse,
    input  wire [2:0] hw_err_code,

    // Status and Interrupt
    output reg busy,
    output reg done,
    output reg error,
    output reg [2:0] error_code,
    output wire irq
);

    // 1. Register addresses
    localparam [3:0] REG_MODE    = 4'h0;
    localparam [3:0] REG_SRC     = 4'h1;
    localparam [3:0] REG_DST     = 4'h3;
    localparam [3:0] REG_LEN     = 4'h4;
    localparam [3:0] REG_COMMAND = 4'h6;
    localparam [3:0] REG_STATUS  = 4'h7;
    localparam [3:0] REG_IRQ_EN  = 4'h8;
    localparam [3:0] REG_ERR     = 4'h9;

    // 2. Internal signals
    reg [1:0] irq_en;
    reg [DATA_WIDTH-1:0] read_data;

    wire cpu_wr;
    wire cpu_rd;

    wire is_zero_len;
    wire err_range;
    wire err_overlap;
    wire cfg_valid;

    // 3. CPU read/write decoding
    assign cpu_wr = !cs_n && !iow_n && ior_n;
    assign cpu_rd = !cs_n && !ior_n && iow_n;

    assign dbin_oe  = cpu_rd;
    assign dbin_out = read_data;

    // 4. Configuration validator
    dmac_cfg_check #(
        .ADDR_WIDTH(ADDR_WIDTH),
        .LEN_WIDTH(LEN_WIDTH)
    ) cfg_checker (
        .src_addr(cfg_src),
        .dst_addr(cfg_dst),
        .xfer_len(cfg_len),
        .is_zero_len(is_zero_len),
        .err_range(err_range),
        .err_overlap(err_overlap),
        .cfg_valid(cfg_valid)
    );

    // 5. Combinational read logic
    always @(*) begin
        read_data = 0;

        case (ain)
            REG_MODE:
                read_data[0] = cfg_mode;

            REG_SRC:
                read_data = cfg_src;

            REG_DST:
                read_data = cfg_dst;

            REG_LEN:
                read_data = cfg_len;

            REG_STATUS: begin
                read_data[0] = busy;
                read_data[1] = done;
                read_data[2] = error;
            end

            REG_IRQ_EN:
                read_data[1:0] = irq_en;

            REG_ERR:
                read_data[2:0] = error_code;

            default:
                read_data = 0;
        endcase
    end

    // 6. Sequential register and status logic
    always @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin
            cfg_mode         <= 1'b0;
            cfg_src          <= 0;
            cfg_dst          <= 0;
            cfg_len          <= 0;
            irq_en           <= 2'b00;

            task_start_pulse <= 1'b0;

            busy             <= 1'b0;
            done             <= 1'b0;
            error            <= 1'b0;
            error_code       <= 3'd0;

        end else begin

            // START is a single-cycle pulse
            task_start_pulse <= 1'b0;

            // CPU writes are accepted only when idle
            if (cpu_wr && !busy) begin

                case (ain)

                    REG_MODE:
                        cfg_mode <= dbin_in[0];

                    REG_SRC:
                        cfg_src <= dbin_in;

                    REG_DST:
                        cfg_dst <= dbin_in;

                    REG_LEN:
                        cfg_len <= dbin_in;

                    REG_IRQ_EN:
                        irq_en <= dbin_in[1:0];

                    REG_COMMAND: begin

                        if (dbin_in[0]) begin

                            done       <= 1'b0;
                            error      <= 1'b0;
                            error_code <= 3'd0;
                            busy       <= 1'b0;

                            if (is_zero_len) begin
                                done <= 1'b1;

                            end else if (err_range) begin
                                error      <= 1'b1;
                                error_code <= 3'd1;

                            end else if (err_overlap) begin
                                error      <= 1'b1;
                                error_code <= 3'd2;

                            end else if (cfg_valid) begin
                                busy             <= 1'b1;
                                task_start_pulse <= 1'b1;
                            end
                        end
                    end

                    default: begin
                    end

                endcase
            end

                        // STATUS W1C handling
            if (cpu_wr && (ain == REG_STATUS)) begin

                if (dbin_in[1]) begin
                    done <= 1'b0;
                end

                if (dbin_in[2]) begin
                    error      <= 1'b0;
                    error_code <= 3'd0;
                end
            end

            // Hardware completion and error events
            if (hw_err_pulse) begin
                busy       <= 1'b0;
                done       <= 1'b0;
                error      <= 1'b1;
                error_code <= hw_err_code;

            end else if (hw_done_pulse) begin
                busy       <= 1'b0;
                done       <= 1'b1;
                error      <= 1'b0;
                error_code <= 3'd0;
            end

        end
    end

    // 7. Level-sensitive interrupt
    assign irq = (done & irq_en[0]) |
                 (error & irq_en[1]);

endmodule