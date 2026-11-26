`timescale 1ns/1ps

// ============================================================================
// add_round_key.v - AES AddRoundKey (spec 7.5), pure combinational
// ----------------------------------------------------------------------------
// I/O : data_in[127:0]   state in
//       round_key[127:0] round key of the current round
//       data_out[127:0]  data_in XOR round_key
// Used in every round 0..10. aes_top instantiates it twice, matching the
// data path figure: one for Round 0 (plaintext XOR rk[0]) and one at the end
// of the round datapath (Round r). Only the round_key input differs.
// ============================================================================
module add_round_key (
    input  wire [127:0] data_in,
    input  wire [127:0] round_key,
    output wire [127:0] data_out
);

    assign data_out = data_in ^ round_key;

endmodule
