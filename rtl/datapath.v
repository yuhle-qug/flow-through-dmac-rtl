`timescale 1ns/1ps
// datapath: duong du lieu Flow-Through cua loi DMAC. Chu so huu: M4.
//
//   RegA  (ADDR_WIDTH)  : dia chi nguon hien tai  -> curr_src_addr
//   RegB  (ADDR_WIDTH)  : dia chi dich hien tai   -> curr_dst_addr
//   RegT  (DATA_WIDTH)  : thanh ghi dem du lieu   -> buf_wdata
//   Cnt_i (COUNT_WIDTH) : so word da ghi xong     -> words_done
//
// Quy tac bao toan ngu canh:
//   - load_init   : nap cfg_src -> RegA, cfg_dst -> RegB, 0 -> Cnt_i, xoa RegT.
//                   Chi bat 1 lan o dau tac vu (uu tien hon commit_word).
//   - latch_rdata : chot resp_rdata vao RegT (chi khi pha doc hoan tat).
//   - commit_word : RegA+1, RegB+1, Cnt_i+1 (chi khi pha ghi hoan tat).
//   - Moi chu ky khac (stall, cho cap bus, nhuong bus): tat ca enable = 0,
//     dia chi, du lieu dem va bo dem giu nguyen tuyet doi.
module datapath #(
    parameter ADDR_WIDTH  = 8,
    parameter DATA_WIDTH  = 8,
    parameter LEN_WIDTH   = 8,
    parameter COUNT_WIDTH = 9
) (
    input  wire                   clk,
    input  wire                   rst_n,

    // Cau hinh dau vao tu CSR
    input  wire [ADDR_WIDTH-1:0]  cfg_src,
    input  wire [ADDR_WIDTH-1:0]  cfg_dst,
    input  wire [LEN_WIDTH-1:0]   cfg_len,

    // Xung dieu khien tu Controller
    input  wire                   load_init,
    input  wire                   latch_rdata,
    input  wire                   commit_word,

    // Du lieu doc tu Memory Adapter
    input  wire [DATA_WIDTH-1:0]  resp_rdata,

    // Ngo ra dia chi, du lieu dem va co so sanh
    output wire [ADDR_WIDTH-1:0]  curr_src_addr,
    output wire [ADDR_WIDTH-1:0]  curr_dst_addr,
    output wire [DATA_WIDTH-1:0]  buf_wdata,
    output wire [COUNT_WIDTH-1:0] words_done,
    output wire                   more_words,   // 1 khi words_done < cfg_len
    output wire                   last_word     // 1 khi (words_done + 1) == cfg_len
);

    // ------------------------------------------------------------------
    // RegA / RegB: nap cau hinh hoac tang +1 khi commit, con lai giu nguyen
    // ------------------------------------------------------------------
    wire                  addr_en  = load_init | commit_word;
    wire [ADDR_WIDTH-1:0] src_next = load_init ? cfg_src : (curr_src_addr + 1'b1);
    wire [ADDR_WIDTH-1:0] dst_next = load_init ? cfg_dst : (curr_dst_addr + 1'b1);

    regn #(.WIDTH(ADDR_WIDTH)) u_reg_a (
        .clk   (clk),
        .rst_n (rst_n),
        .clr   (1'b0),
        .en    (addr_en),
        .d     (src_next),
        .q     (curr_src_addr)
    );

    regn #(.WIDTH(ADDR_WIDTH)) u_reg_b (
        .clk   (clk),
        .rst_n (rst_n),
        .clr   (1'b0),
        .en    (addr_en),
        .d     (dst_next),
        .q     (curr_dst_addr)
    );

    // ------------------------------------------------------------------
    // RegT: thanh ghi dem Flow-Through (Read -> RegT -> Write)
    // ------------------------------------------------------------------
    regn #(.WIDTH(DATA_WIDTH)) u_reg_t (
        .clk   (clk),
        .rst_n (rst_n),
        .clr   (load_init),
        .en    (latch_rdata),
        .d     (resp_rdata),
        .q     (buf_wdata)
    );

    // ------------------------------------------------------------------
    // Cnt_i: bo dem word da hoan tat, rong COUNT_WIDTH (9 bit) chong tran
    // ------------------------------------------------------------------
    counter_n #(.WIDTH(COUNT_WIDTH)) u_cnt_i (
        .clk   (clk),
        .rst_n (rst_n),
        .load  (load_init),
        .en    (commit_word),
        .d     ({COUNT_WIDTH{1'b0}}),
        .count (words_done)
    );

    // ------------------------------------------------------------------
    // So sanh dieu kien ket thuc (mo rong cfg_len len COUNT_WIDTH bit)
    // ------------------------------------------------------------------
    wire [COUNT_WIDTH-1:0] len_ext = {{(COUNT_WIDTH-LEN_WIDTH){1'b0}}, cfg_len};

    assign more_words = (words_done < len_ext);
    assign last_word  = ((words_done + 1'b1) == len_ext);

endmodule
