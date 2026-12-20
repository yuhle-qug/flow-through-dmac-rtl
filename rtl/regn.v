`timescale 1ns/1ps
// regn: thanh ghi N-bit. Uu tien: rst_n > clr > en > giu nguyen.
// Dung cho RegA, RegB, RegT trong datapath.v. Chu so huu: M1.
module regn #(
    parameter WIDTH = 8
) (
    input  wire             clk,
    input  wire             rst_n,   // Reset bat dong bo, tich cuc muc thap
    input  wire             clr,     // Xoa dong bo
    input  wire             en,      // Cho phep nap d
    input  wire [WIDTH-1:0] d,
    output reg  [WIDTH-1:0] q
);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            q <= {WIDTH{1'b0}};
        else if (clr)
            q <= {WIDTH{1'b0}};
        else if (en)
            q <= d;
    end

endmodule
