`timescale 1ns/1ps

// ============================================================================
// mix_columns.v - AES MixColumns (spec 7.4), pure combinational
// ----------------------------------------------------------------------------
// I/O : data_in[127:0]  state in (byte 0 = data_in[127:120], column-major)
//       bypass          1 = pass data_in through unchanged (Round 10 only)
//       data_out[127:0] mixed state, or data_in when bypass = 1
// Each column {a0,a1,a2,a3} (a0 = top byte) is multiplied by the fixed
// matrix [2 3 1 1; 1 2 3 1; 1 1 2 3; 3 1 1 2] over GF(2^8) mod 0x11B.
// ============================================================================
module mix_columns (
    input  wire [127:0] data_in,
    input  wire         bypass,
    output wire [127:0] data_out
);

    // Multiply by 2 in GF(2^8). Shifting left can overflow bit 8; x^8 is
    // congruent to x^4+x^3+x+1 (0x1B) modulo the AES polynomial 0x11B, so the
    // overflow is folded back in with an XOR instead of a real division.
    function [7:0] xtime;
        input [7:0] a;
        begin
            xtime = {a[6:0], 1'b0} ^ (a[7] ? 8'h1b : 8'h00);
        end
    endfunction

    // 3*a = (2*a) XOR a, because GF(2^8) addition is XOR.
    function [7:0] mul3;
        input [7:0] a;
        begin
            mul3 = xtime(a) ^ a;
        end
    endfunction

    function [31:0] mix_col;
        input [31:0] col;
        reg [7:0] a0, a1, a2, a3;
        begin
            a0 = col[31:24];
            a1 = col[23:16];
            a2 = col[15:8];
            a3 = col[7:0];
            mix_col = { xtime(a0) ^ mul3(a1)  ^ a2        ^ a3,         // b0
                        a0        ^ xtime(a1) ^ mul3(a2)  ^ a3,         // b1
                        a0        ^ a1        ^ xtime(a2) ^ mul3(a3),   // b2
                        mul3(a0)  ^ a1        ^ a2        ^ xtime(a3) };// b3
        end
    endfunction

    wire [127:0] mixed;

    // Column c occupies bytes 4c..4c+3, i.e. data_in[127-32*c -: 32] (C2).
    genvar c;
    generate
        for (c = 0; c < 4; c = c + 1) begin : gen_col
            assign mixed[127-32*c -: 32] = mix_col(data_in[127-32*c -: 32]);
        end
    endgenerate

    // A bypass mux (instead of removing the module) keeps a single datapath
    // for all rounds; round_controller only has to drive one control bit.
    assign data_out = bypass ? data_in : mixed;

endmodule
