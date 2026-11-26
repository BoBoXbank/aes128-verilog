# 02_design_contract.md - exact interfaces, timing contract, architecture, conventions

## C1. Project layout (same as the class project that worked)
rtl/        key_expansion.v sub_bytes.v shift_rows.v mix_columns.v add_round_key.v round_controller.v aes_top.v
testbench/  tb_key_expansion.v tb_sub_bytes.v tb_shift_rows.v tb_mix_columns.v tb_add_round_key.v tb_round_controller.v tb_aes_top.v
scripts/    run_<m>_modelsim.ps1 + <m>_modelsim.do   (GUI + auto waveform)
            run_<m>_gtkwave.ps1  + <m>_gtkwave.do    (batch -> simulation/<m>.vcd -> open GTKWave)
            run_<m>_batch.ps1    + <m>_batch.do      (batch -> simulation/transcript_<m>.txt, exit code 0 only if ALL PASSED)
            run_all_batch.ps1                         (regression of all 7)
simulation/ *.vcd, transcript_*.txt
docs/       01_spec.md 02_design_contract.md 03_test_vectors.md ai_issue_log.md report_draft.md
teacher_sample/  (teacher's tb_aes_top.v, used only in the final compatibility check - never edit)
(<m> = key_expansion | sub_bytes | shift_rows | mix_columns | add_round_key | round_controller | aes_top)

## C2. Bit / byte order (the #1 AES bug source)
- 128-bit value written as hex "b0 b1 b2 ... b15": byte i = data[127-8*i -: 8]. byte 0 = data[127:120], byte 15 = data[7:0].
- State matrix column-major: byte index i = r + 4*c (row r, column c). Column c = bytes 4c..4c+3 = data[127-32*c -: 32].
- Key words: w0 = key[127:96], w1 = key[95:64], w2 = key[63:32], w3 = key[31:0]. Round key r = {w[4r], w[4r+1], w[4r+2], w[4r+3]}.
- ShiftRows: out byte[r+4c] = in byte[r + 4*((c+r) mod 4)].
- RotWord({a0,a1,a2,a3}) = {a1,a2,a3,a0}. Rcon XORs into the MOST significant byte of the 32-bit word.

## C3. Exact module ports (names/widths/directions must match exactly)
key_expansion   (input clk, input rst_n, input [127:0] key_in, input key_valid,
                 output reg [3:0] rk_index, output reg [127:0] rk_data, output reg rk_valid, output reg rk_done)
sub_bytes       (input [127:0] data_in, output [127:0] data_out)
shift_rows      (input [127:0] data_in, output [127:0] data_out)
mix_columns     (input [127:0] data_in, input bypass, output [127:0] data_out)
add_round_key   (input [127:0] data_in, input [127:0] round_key, output [127:0] data_out)
round_controller(input clk, input rst_n, input start, input key_valid, input rk_done,
                 output reg [3:0] round_num, output mc_bypass, output state_load, output busy, output reg done,
                 output key_start, output pt_capture, output round_en)
  - spec ports: start, key_valid, round_num, mc_bypass, state_load, busy, done
  - ADDED ports (allowed by 7.6 "student may design details"; document them in the file header):
    clk, rst_n; rk_done (needed for KEY_EXPAND -> IDLE); key_start (accepted key_valid, drives key_expansion);
    pt_capture (accepted start -> aes_top captures data_in); round_en (update state in rounds 1..10)
aes_top         (input clk, input rst_n, input [127:0] key_in, input key_valid, input [127:0] data_in, input start,
                 output busy, output [127:0] data_out, output done)   (data_out may be declared output reg)

## C4. Top-level TIMING CONTRACT (aes_top) - required for the teacher's testbench
All inputs are sampled on posedge clk. rst_n is asynchronous, active-low. "Accepted" = sampled at a posedge while busy=0.
T1  After reset: busy=0, done=0, data_out=0, no key loaded.
T2  key_valid accepted at posedge P -> busy=1 IMMEDIATELY after P (TB sees busy=1 at the negedge right after P).
    key_in is captured at P (changing key_in later has no effect).
T3  start accepted at posedge P (only if a key has been fully expanded) -> busy=1 IMMEDIATELY after P.
    data_in is captured at P (changing data_in later has no effect).
T4  busy stays 1 continuously (no 0-glitch) until key expansion finishes / until the done cycle. Key expansion never pulses done.
T5  *** done = exactly 1-cycle pulse. In the cycle where done=1: busy=0, data_out already = the new ciphertext,
    and the circuit ALREADY ACCEPTS key_valid/start (the FSM is back in IDLE in that same cycle; a separate DONE state that ignores
    inputs is FORBIDDEN - verified: it makes the teacher's TB fail 9/11 because load_key pulses key_valid right after done). ***
T6  Rule 7: start before any completed key expansion (after reset, or while expanding) -> ignored: busy stays 0 (or stays in
    key expansion), done never pulses, data_out unchanged, and the start is NOT queued for later.
T7  Rule 9: start or key_valid while busy=1 -> ignored completely: no restart, round keys not overwritten, result not corrupted.
    (key_expansion must only see key_valid gated by the controller: key_start = key_valid && idle.)
T8  Rule 8: after one key expansion, any number of start pulses encrypt with that key (no key_valid needed again).
    A new accepted key_valid replaces the key (key considered "not loaded" until its expansion finishes).
T9  key_valid and start in the same cycle while idle -> key_valid wins, start ignored (documented design choice).
T10 Rule 11: data_out changes ONLY at the moment done rises. It holds the last ciphertext during the next key expansion/encryption
    and forever while idle. Never expose intermediate round states on data_out (use a separate data_out register).
T11 Reset (rst_n=0) at any time, even mid key-expansion or mid-encryption: immediately busy=0, done=0, back to IDLE,
    key considered not loaded (a new key_valid is required).
T12 Latency must be constant. Measured with the final RTL: busy=1 for 13 cycles per key load, done rises 11 cycles after the
    posedge that accepted start. Measure it in simulation and report the real number.
    (Revised 2026-09-28: the first version of this contract predicted 11 cycles per key load.)

## C5. Recommended iterative architecture (verified against the teacher's TB: 11/11 PASS)
round_controller states: IDLE, KEY_EXPAND, ROUND0, ROUND (round_num 1..10). Registered state; outputs:
  busy       = (state != IDLE)                                  (combinational decode of the state register)
  key_start  = (state == IDLE) && key_valid
  pt_capture = (state == IDLE) && !key_valid && start && key_loaded
  state_load = (state == ROUND0)
  round_en   = (state == ROUND)
  mc_bypass  = (round_num == 4'd10)
  IDLE: key_start -> KEY_EXPAND, key_loaded<=0 ; else pt_capture -> ROUND0, round_num<=0
  KEY_EXPAND: rk_done -> IDLE, key_loaded<=1
  ROUND0: -> ROUND, round_num<=1
  ROUND: if round_num==10 -> IDLE, done<=1 (1-cycle registered pulse), round_num<=0 ; else round_num<=round_num+1
  reset: IDLE, round_num=0, key_loaded=0, done=0
key_expansion (cycle behavior):
  at the posedge where key_valid=1: capture key, rk_done<=0, restart from index 0 (key_valid while running = restart; aes_top never
  lets this happen). Then 11 consecutive cycles with rk_valid=1: index 0 (= key), 1, ..., 10 (one new round key per cycle,
  computed iteratively from the previous one). rk_done<=1 ONE CYCLE AFTER index 10 was presented (i.e. after every consumer has
  registered all 11 keys: "round_key[0..10] ready", spec 7.1) and stays 1 (level) until the next key_valid or reset.
  (Revised 2026-09-28: the first version raised rk_done in the same cycle as index 10; the teacher's tb_units_quickcheck.v waits for
  rk_done and then reads round_key[10], which was still X -> 14/15. Fixed in rtl/key_expansion.v.) rk_valid=0 otherwise. Contains its OWN S-box function (same table as sub_bytes, copied from 03_test_vectors.md)
  and Rcon function. rk_done must go 0 at the same edge key_valid is accepted, so the controller never sees a stale rk_done=1.
aes_top datapath:
  reg [127:0] rk_mem [0:10]; written when rk_valid: rk_mem[rk_index] <= rk_data
  reg [127:0] pt_reg;    if (pt_capture) pt_reg <= data_in
  u_ark0: add_round_key(pt_reg, rk_mem[0])                        -> ark0_out
  u_sb: sub_bytes(state_reg) -> u_sr: shift_rows -> u_mc: mix_columns(bypass = mc_bypass) -> u_ark: add_round_key(.., rk_mem[round_num]) -> ark_out
  reg [127:0] state_reg; if (state_load) state_reg <= ark0_out; else if (round_en) state_reg <= ark_out
  reg [127:0] data_out;  if (round_en && mc_bypass) data_out <= ark_out   (same edge that sets done)
  instance names: u_kexp, u_ctrl, u_ark0, u_sb, u_sr, u_mc, u_ark
  busy/done come directly from u_ctrl.

## C6. Testbench conventions (same style as the class project)
- `timescale 1ns/1ps ; module tb_<m> ; DUT instance name = DUT (same as teacher's TB) ; clock `always #5 clk = ~clk;` (10 ns).
- Drive inputs at negedge clk; sample/check after the posedge (+#1) or at the following negedge. Combinational TB: apply, #1, check.
- Reset: rst_n=0 for 2 cycles, release at negedge.
- Self-checking with a task check(...) using === ; counters pass_count, fail_count (integer, initialized in initial block).
- Each check prints ONE line:  [PASS] <case name> ...  or  [FAIL] <case name> got=<hex> expected=<hex>
- Summary at the end (exact format):
    ==================== SUMMARY ====================
    PASS = <n>, FAIL = <m>
    RESULT: ALL TESTS PASSED        (or)   RESULT: SOME TESTS FAILED
- Watchdog: initial begin #<enough>; $display("[TIMEOUT]"); fail -> print summary; finish; end
- $dumpfile("simulation/<m>.vcd") is NOT used (VCD is produced by the ModelSim gtkwave .do). Do not call $dumpvars.
- End: if ($test$plusargs("GUI")) $stop; else $finish;
- Expected values: only from docs/03_test_vectors.md / docs/01_spec.md, or from a REFERENCE MODEL written inside the TB
  (e.g. S-box computed from GF(2^8) inverse + affine, key schedule computed from that S-box). Never type new hex constants from memory.
- Random tests: use $random with a fixed seed variable (repeatable), print the seed.
- Verilog-2001 TB (tasks with input declarations, functions with loops are OK; no SystemVerilog).

## C7. Script conventions (copy the proven class pattern)
- PowerShell .ps1: $ErrorActionPreference='Stop'; $projectRoot = Split-Path -Parent $PSScriptRoot;
  $vsim = (Get-Command vsim -ErrorAction SilentlyContinue).Source ;
  if not found, fall back to 'D:\Program Files (x86)\modelsim_ase\win32aloem\vsim.exe' (check Test-Path; else throw a clear error);
  Push-Location $projectRoot ; try { ... } finally { Pop-Location }.
- GUI .do (<m>_modelsim.do): transcript on ; if {[file exists work]} { vdel -all } ; vlib work ;
  vlog <rtl files> testbench/tb_<m>.v ; vsim -gui work.tb_<m> +GUI ; view wave ; add wave (dividers, -radix hex for 128-bit) ;
  run -all ; wave zoom full
- GTKWave .do: vsim -c work.tb_<m> ; vcd file simulation/<m>.vcd ; vcd add -r /tb_<m>/* ; run -all ; quit -f
- Batch .do: same compile ; vsim -c work.tb_<m> ; run -all ; quit -f.
  Batch .ps1 runs:  & $vsim -c -do 'scripts/<m>_batch.do' 2>&1 | Tee-Object -FilePath simulation\transcript_<m>.txt
  then exit 0 only if the transcript contains "RESULT: ALL TESTS PASSED" and contains no "[FAIL]", "[TIMEOUT]", "** Error".
- Do NOT use -onfinish (unsupported in this ModelSim ASE). Paths with spaces: always quote. Scripts ASCII only.
- aes_top scripts must work unchanged when testbench/tb_aes_top.v is replaced by the teacher's file (module tb_aes_top,
  instance DUT, $finish, no +GUI handling, Thai text in $display): only reference TB-level signals
  /tb_aes_top/{clk,rst_n,key_in,key_valid,data_in,start,busy,data_out,done} and internals under /tb_aes_top/DUT/...
- Run from the VS Code PowerShell terminal: powershell -ExecutionPolicy Bypass -File scripts\run_<m>_batch.ps1