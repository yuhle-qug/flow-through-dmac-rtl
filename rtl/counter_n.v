`timescale 1ns/1ps
// counter_n: bo dem len N-bit. Uu tien: rst_n > load > en > giu nguyen.
// WIDTH = 9 de Cnt_i dem duoc den 256 ma khong tran. Chu so huu: M1.
module counter_n #(
    parameter WIDTH = 9
) (
    input  wire             clk,
    input  wire             rst_n,   // Reset bat dong bo, tich cuc muc thap
    input  wire             load,    // Nap dong bo gia tri d
    input  wire             en,      // Tang 1
    input  wire [WIDTH-1:0] d,
    output reg  [WIDTH-1:0] count
);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            count <= {WIDTH{1'b0}};
        else if (load)
            count <= d;
        else if (en)
            count <= count + 1'b1;
    end

endmodule
