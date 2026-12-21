`timescale 1ns/1ps
// Controller: FSM dieu khien loi Flow-Through chiu Wait-State. Chu so huu: M4.
//
// Trang thai:
//   S_IDLE       : cho task_start_pulse. load_init = 1 dung chu ky co xung start.
//   S_WAIT_GRANT : req_valid = 0, cho bus_granted.
//   S_READ_REQ   : req_valid = 1, req_write = 0 (req_addr = RegA).
//                  resp_ready = 1 -> latch_rdata, sang S_WRITE_REQ.
//   S_WRITE_REQ  : req_valid = 1, req_write = 1 (req_addr = RegB, req_wdata = RegT).
//                  resp_ready = 1 -> commit_word;
//                    last_word -> core_done_pulse, ve S_IDLE
//                    con word  -> word_done_pulse, Burst: S_READ_REQ,
//                                 Cycle Stealing: S_YIELD_BUS
//   S_YIELD_BUS  : req_valid = 0, cho bus_granted = 0 roi sang S_WAIT_GRANT
//                  (KHONG di qua load_init -> giu nguyen RegA/RegB/Cnt_i).
//
// Cac xung word_done/core_done/mem_timeout la to hop, cao dung 1 chu ky ngay
// truoc canh len commit/timeout, de dma_bus_interface (M3) chuyen trang thai
// cung canh voi Controller.
//
// MEM_TIMEOUT: mem_to_cnt dem so canh len lien tiep con stall (req_valid &&
// !resp_ready). Canh co resp_ready = 1 luon duoc chap nhan (uu tien phan hoi).
// Neu canh thu TIMEOUT_CYCLES van stall -> mem_timeout_pulse va ve S_IDLE.
//
// bus_timeout_abort (tu M3) co uu tien cao nhat: huy ve S_IDLE, xoa bo dem.
module Controller #(
    parameter TIMEOUT_CYCLES = 64
) (
    input  wire clk,
    input  wire rst_n,

    // Phoi hop tac vu & quyen Bus
    input  wire task_start_pulse,
    input  wire cfg_mode,           // 0: Burst, 1: Cycle Stealing
    input  wire bus_granted,
    input  wire bus_timeout_abort,

    // Co trang thai tu Datapath
    input  wire more_words,
    input  wire last_word,

    // Dieu khien sang Datapath
    output wire load_init,
    output wire latch_rdata,
    output wire commit_word,

    // Handshake bo nho sang Memory Adapter
    output wire req_valid,
    output wire req_write,          // 0: Read, 1: Write
    input  wire resp_ready,

    // Phan hoi ket qua sang Bus Interface & CSR
    output wire word_done_pulse,
    output wire core_done_pulse,
    output wire mem_timeout_pulse
);

    localparam [2:0] S_IDLE       = 3'd0,
                     S_WAIT_GRANT = 3'd1,
                     S_READ_REQ   = 3'd2,
                     S_WRITE_REQ  = 3'd3,
                     S_YIELD_BUS  = 3'd4;

    localparam TO_W = (TIMEOUT_CYCLES > 1) ? $clog2(TIMEOUT_CYCLES) : 1;
    localparam [TO_W-1:0] TO_LAST = TIMEOUT_CYCLES - 1;

    reg [2:0]      state;
    reg [TO_W-1:0] mem_to_cnt;

    // ------------------------------------------------------------------
    // Giai ma trang thai
    // ------------------------------------------------------------------
    wire in_read  = (state == S_READ_REQ);
    wire in_write = (state == S_WRITE_REQ);
    wire in_req   = in_read | in_write;
    wire no_abort = ~bus_timeout_abort;

    // Canh hien tai van stall va da stall du TIMEOUT_CYCLES canh
    wire to_hit = in_req & ~resp_ready & (mem_to_cnt == TO_LAST);

    // Phong ve: tac vu LEN = 0 (CSR binh thuong khong phat start) -> ket thuc ngay
    wire zero_len_done = (state == S_WAIT_GRANT) & bus_granted & ~more_words;

    // ------------------------------------------------------------------
    // Ngo ra (to hop theo trang thai + phan hoi)
    // ------------------------------------------------------------------
    assign req_valid   = in_req;
    assign req_write   = in_write;

    assign load_init   = (state == S_IDLE) & task_start_pulse & no_abort;
    // latch/commit phan anh dung giao dich da hoan tat tren bus
    assign latch_rdata = in_read  & resp_ready;
    assign commit_word = in_write & resp_ready;

    assign word_done_pulse   = commit_word & ~last_word & no_abort;
    assign core_done_pulse   = ((commit_word & last_word) | zero_len_done) & no_abort;
    assign mem_timeout_pulse = to_hit & no_abort;

    // ------------------------------------------------------------------
    // Chuyen trang thai & bo dem MEM_TIMEOUT
    // ------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state      <= S_IDLE;
            mem_to_cnt <= {TO_W{1'b0}};
        end else if (bus_timeout_abort) begin
            state      <= S_IDLE;
            mem_to_cnt <= {TO_W{1'b0}};
        end else begin
            case (state)
                S_IDLE: begin
                    mem_to_cnt <= {TO_W{1'b0}};
                    if (task_start_pulse)
                        state <= S_WAIT_GRANT;
                end

                S_WAIT_GRANT: begin
                    mem_to_cnt <= {TO_W{1'b0}};
                    if (bus_granted)
                        state <= more_words ? S_READ_REQ : S_IDLE;
                end

                S_READ_REQ: begin
                    if (resp_ready) begin
                        mem_to_cnt <= {TO_W{1'b0}};
                        state      <= S_WRITE_REQ;
                    end else if (to_hit) begin
                        mem_to_cnt <= {TO_W{1'b0}};
                        state      <= S_IDLE;
                    end else begin
                        mem_to_cnt <= mem_to_cnt + 1'b1;
                    end
                end

                S_WRITE_REQ: begin
                    if (resp_ready) begin
                        mem_to_cnt <= {TO_W{1'b0}};
                        if (last_word)
                            state <= S_IDLE;
                        else if (cfg_mode)
                            state <= S_YIELD_BUS;
                        else
                            state <= S_READ_REQ;
                    end else if (to_hit) begin
                        mem_to_cnt <= {TO_W{1'b0}};
                        state      <= S_IDLE;
                    end else begin
                        mem_to_cnt <= mem_to_cnt + 1'b1;
                    end
                end

                S_YIELD_BUS: begin
                    mem_to_cnt <= {TO_W{1'b0}};
                    if (!bus_granted)
                        state <= S_WAIT_GRANT;
                end

                default: begin
                    state      <= S_IDLE;
                    mem_to_cnt <= {TO_W{1'b0}};
                end
            endcase
        end
    end

endmodule
