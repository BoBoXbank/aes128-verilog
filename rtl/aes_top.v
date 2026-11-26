`timescale 1ns/1ps
`default_nettype none

// ============================================================================
// aes_top.v - AES-128 encryption, iterative datapath (spec 2, 4, 7.7)
// ----------------------------------------------------------------------------
// I/O (spec section 2):
//   clk, rst_n (active-low async), key_in[127:0], key_valid (1-cycle pulse),
//   data_in[127:0], start (1-cycle pulse), busy, data_out[127:0], done
// Behaviour:
//   key_valid (idle) -> key expansion, busy = 1 until 11 round keys stored
//   start (idle, key loaded) -> ROUND0 + rounds 1..10, busy = 1 for 11 cycles,
//   then done = 1 for one cycle with data_out = ciphertext.
//   start/key_valid while busy, or start before any key, are ignored.
// Structure (data path figure):
//   u_kexp (key_expansion) -> rk_mem[0:10] register array
//   pt_reg -> u_ark0 (Round 0) -> state_reg
//   state_reg -> u_sb -> u_sr -> u_mc (bypass in round 10) -> u_ark -> state_reg
//   u_ctrl (round_controller) sequences everything and drives busy/done.
// ============================================================================
module aes_top (
    input  wire         clk,
    input  wire         rst_n,
    input  wire [127:0] key_in,
    input  wire         key_valid,
    input  wire [127:0] data_in,
    input  wire         start,
    output wire         busy,
    output reg  [127:0] data_out,
    output wire         done
);

    // ---------------- control ----------------
    wire [3:0] round_num;
    wire       mc_bypass;
    wire       state_load;
    wire       key_start;
    wire       pt_capture;
    wire       round_en;

    // ---------------- key expansion ----------------
    wire [3:0]   rk_index;
    wire [127:0] rk_data;
    wire         rk_valid;
    wire         rk_done;

    // ---------------- datapath ----------------
    reg  [127:0] rk_mem [0:10];   // 11 round keys (spec 7.7: register array)
    reg  [127:0] pt_reg;          // plaintext captured when start is accepted
    reg  [127:0] state_reg;       // AES state between rounds
    wire [127:0] ark0_out;
    wire [127:0] sb_out;
    wire [127:0] sr_out;
    wire [127:0] mc_out;
    wire [127:0] ark_out;

    round_controller u_ctrl (
        .clk        (clk),
        .rst_n      (rst_n),
        .start      (start),
        .key_valid  (key_valid),
        .rk_done    (rk_done),
        .round_num  (round_num),
        .mc_bypass  (mc_bypass),
        .state_load (state_load),
        .busy       (busy),
        .done       (done),
        .key_start  (key_start),
        .pt_capture (pt_capture),
        .round_en   (round_en)
    );

    // key_expansion sees only the ACCEPTED key_valid (key_start). Wiring the
    // raw key_valid here would let a key_valid during encryption restart the
    // expansion and overwrite round keys still in use (rule 9).
    key_expansion u_kexp (
        .clk       (clk),
        .rst_n     (rst_n),
        .key_in    (key_in),
        .key_valid (key_start),
        .rk_index  (rk_index),
        .rk_data   (rk_data),
        .rk_valid  (rk_valid),
        .rk_done   (rk_done)
    );

    // Round keys are kept after expansion so many plaintexts can reuse one
    // key without another key_valid (rule 8). No reset: a start is never
    // accepted before all 11 entries have been written (key_loaded).
    always @(posedge clk) begin
        if (rk_valid)
            rk_mem[rk_index] <= rk_data;
    end

    add_round_key u_ark0 (
        .data_in   (pt_reg),
        .round_key (rk_mem[0]),
        .data_out  (ark0_out)
    );

    sub_bytes u_sb (
        .data_in  (state_reg),
        .data_out (sb_out)
    );

    shift_rows u_sr (
        .data_in  (sb_out),
        .data_out (sr_out)
    );

    mix_columns u_mc (
        .data_in  (sr_out),
        .bypass   (mc_bypass),
        .data_out (mc_out)
    );

    add_round_key u_ark (
        .data_in   (mc_out),
        .round_key (rk_mem[round_num]),
        .data_out  (ark_out)
    );

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pt_reg    <= 128'd0;
            state_reg <= 128'd0;
            data_out  <= 128'd0;
        end else begin
            // Capture data_in at the accepting edge so a testbench (or bus)
            // may change data_in right after the start pulse.
            if (pt_capture)
                pt_reg <= data_in;

            if (state_load)
                state_reg <= ark0_out;           // Round 0: AddRoundKey only
            else if (round_en)
                state_reg <= ark_out;            // Rounds 1..10

            // data_out is a separate register written only in round 10, on the
            // same edge that raises done. It therefore never shows
            // intermediate states and holds the last ciphertext (rule 11).
            if (round_en && mc_bypass)
                data_out <= ark_out;
        end
    end

endmodule

`default_nettype wire
