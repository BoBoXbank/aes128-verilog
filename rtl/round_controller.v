`timescale 1ns/1ps

// ============================================================================
// round_controller.v - AES-128 sequencing FSM (spec 7.6)
// ----------------------------------------------------------------------------
// Ports from spec 7.6 : start, key_valid (in)
//                       round_num[3:0], mc_bypass, state_load, busy, done (out)
// Ports ADDED (spec 7.6 lets the student design datapath control details):
//   clk, rst_n  - the FSM is sequential
//   rk_done     - key_expansion finished; needed for KEY_EXPAND -> IDLE
//   key_start   - key_valid ACCEPTED (idle only). Drives key_expansion so a
//                 key_valid during busy can never overwrite round keys (rule 9)
//   pt_capture  - start ACCEPTED; aes_top captures data_in in this cycle
//   round_en    - rounds 1..10: aes_top loads the round result into state
// state_load = 1 in ROUND0: aes_top loads plaintext XOR round_key[0].
//
// States : IDLE -> (key_valid) -> KEY_EXPAND -> (rk_done) -> IDLE
//          IDLE -> (start & key loaded) -> ROUND0 -> ROUND(1..10) -> IDLE
// There is deliberately NO separate DONE state: done is a registered 1-cycle
// pulse raised on the same edge the FSM returns to IDLE, so in the done cycle
// busy = 0 and a new key_valid/start is already accepted. A DONE state that
// ignores inputs drops the key_valid pulse a testbench sends right after done
// (verified: the teacher's sample TB then fails 9/11).
// Latency : busy = 1 for 11 cycles per encryption (ROUND0 + 10 rounds);
//           done rises on the 11th posedge after the edge that accepted start.
// ============================================================================
module round_controller (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       start,
    input  wire       key_valid,
    input  wire       rk_done,
    output reg  [3:0] round_num,
    output wire       mc_bypass,
    output wire       state_load,
    output wire       busy,
    output reg        done,
    output wire       key_start,
    output wire       pt_capture,
    output wire       round_en
);

    localparam [1:0] IDLE       = 2'd0,
                     KEY_EXPAND = 2'd1,
                     ROUND0     = 2'd2,
                     ROUND      = 2'd3;

    reg [1:0] state;
    reg       key_loaded;   // 1 = a complete set of 11 round keys exists

    // busy is a pure decode of the state register: it is 1 right after the
    // posedge that accepts key_valid/start (contract T2/T3) and has no extra
    // register delay that would let a testbench's wait(busy==0) pass early.
    assign busy = (state != IDLE);

    // Inputs are only honoured in IDLE, so start/key_valid during busy are
    // dropped, not queued (rules 7 and 9). key_valid has priority over start
    // when both arrive in the same idle cycle (design choice, documented).
    assign key_start  = (state == IDLE) && key_valid;
    assign pt_capture = (state == IDLE) && !key_valid && start && key_loaded;

    assign state_load = (state == ROUND0);
    assign round_en   = (state == ROUND);
    // Round 10 skips MixColumns (rule 10). round_num returns to 0 in IDLE so
    // mc_bypass is 1 only during the real round 10.
    assign mc_bypass  = (round_num == 4'd10);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state      <= IDLE;
            round_num  <= 4'd0;
            key_loaded <= 1'b0;   // after reset a new key_valid is required
            done       <= 1'b0;
        end else begin
            done <= 1'b0;         // default: done is a 1-cycle pulse
            case (state)
                IDLE: begin
                    if (key_start) begin
                        state      <= KEY_EXPAND;
                        // Old round keys are being overwritten from now on.
                        key_loaded <= 1'b0;
                    end else if (pt_capture) begin
                        state     <= ROUND0;
                        round_num <= 4'd0;
                    end
                end
                KEY_EXPAND: begin
                    // key_expansion clears rk_done on the same edge it accepts
                    // key_start, so rk_done seen here always belongs to the
                    // new key (no stale done from the previous key).
                    if (rk_done) begin
                        state      <= IDLE;
                        key_loaded <= 1'b1;
                    end
                end
                ROUND0: begin
                    state     <= ROUND;
                    round_num <= 4'd1;
                end
                ROUND: begin
                    if (round_num == 4'd10) begin
                        state     <= IDLE;
                        round_num <= 4'd0;
                        done      <= 1'b1;
                    end else begin
                        round_num <= round_num + 4'd1;
                    end
                end
                default: begin
                    state     <= IDLE;
                    round_num <= 4'd0;
                end
            endcase
        end
    end

endmodule
