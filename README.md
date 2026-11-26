# AES-128 Encryption Core in Verilog — AI-Assisted Design with Independent Verification

An iterative AES-128 encryption core (FIPS-197) written in Verilog, with a self-checking testbench for every module and a full regression script. The lab assignment was to design the circuit **with generative AI tools** and prove it correct with evidence from real simulation runs, not from the AI's claims.

Course lab: *03603473 Digital Circuit Design with VHDL* (Chapter 9 lab), Computer Engineering and Informatics, Kasetsart University Sriracha Campus. Individual work.

---

## Problem & Objective

- Implement AES-128 encryption in hardware: key expansion (11 round keys), SubBytes, ShiftRows, MixColumns, AddRoundKey and a round controller.
- Meet a strict cycle-level interface (`key_valid` / `start` / `busy` / `done`) so that an independent testbench written by the instructor passes without modification.
- Use AI coding assistants (GitHub Copilot in agent mode, then Claude) to generate RTL and testbenches, while preventing the usual failure modes: invented test values, testbenches that only confirm the AI's own assumptions, and claims of "passing" without a transcript.

## System Architecture

```mermaid
flowchart LR
    KEY[key_in 128b<br/>key_valid] --> KEXP[key_expansion<br/>1 round key / cycle]
    KEXP -- rk_index, rk_data --> RKM[(rk_mem 0..10<br/>11 x 128-bit)]

    PT[data_in 128b<br/>start] --> PTR[pt_reg]
    PTR --> ARK0[AddRoundKey<br/>round 0]
    RKM -- rk 0 --> ARK0
    ARK0 --> ST[state_reg]

    ST --> SB[SubBytes] --> SR[ShiftRows] --> MC[MixColumns<br/>bypass in round 10] --> ARK[AddRoundKey]
    RKM -- rk round_num --> ARK
    ARK --> ST
    ARK -- round 10 --> OUT[data_out 128b<br/>done pulse]

    CTRL[round_controller<br/>IDLE / KEY_EXPAND / ROUND0 / ROUND] -. busy, round_num,<br/>mc_bypass, load enables .-> ST
    CTRL -. key_start .-> KEXP
    CTRL -. pt_capture .-> PTR
```

### Interface

| Port | Dir | Width | Description |
|---|---|---|---|
| `clk`, `rst_n` | in | 1 | clock; asynchronous active-low reset |
| `key_in`, `key_valid` | in | 128, 1 | cipher key and a 1-cycle load pulse |
| `data_in`, `start` | in | 128, 1 | plaintext block and a 1-cycle start pulse |
| `busy` | out | 1 | high during key expansion or encryption |
| `data_out`, `done` | out | 128, 1 | ciphertext; `done` is a 1-cycle pulse |

### Measured latency

| Operation | Cycles |
|---|---|
| Key load (`busy` high) | 13 |
| Encrypt one block (`start` → `done`) | 11 |

One key load can be reused for any number of blocks.

## Engineering Decisions

| Decision | Reason |
|---|---|
| **Iterative datapath, one round per cycle** | One set of round hardware instead of ten unrolled rounds: smaller area, constant 11-cycle latency. |
| **Written design contract before any RTL** (`docs/02_design_contract.md`) | Fixes exact ports, byte order and a cycle-by-cycle timing contract (rules T1–T12). The AI had to follow it, and every testbench checks it. |
| **Verified test vectors in a separate file** (`docs/03_test_vectors.md`) | FIPS-197 vectors and S-box values checked once, then used as the only source of expected values. The AI was not allowed to type hex values from memory. |
| **Independent reference models inside the testbenches** | S-box computed from GF(2⁸) math, key schedule and MixColumns re-implemented in the testbench, so the oracle is not a copy of the RTL. |
| **`done` returns to IDLE in the same cycle** | A separate DONE state that ignores inputs makes back-to-back `key_valid` after `done` fail (measured: 2/11 on the instructor's sample testbench). A mutation test confirms the suite catches this if the state is added back. |
| **`data_out` held in its own register** | Intermediate round states are never visible on the output; it changes only when `done` rises. |
| **`rk_done` one cycle after the last round key** | Found by the instructor's testbench (14/15 before the fix): it reads `round_key[10]` immediately after `rk_done`. The RTL was fixed; the instructor's testbench was not edited. |
| **Mutation testing** | 10 deliberate bugs were injected to confirm the tests fail when they should, i.e. the suite is not passing because it is too loose. |

All AI mistakes found during the work, with root cause and fix, are logged in `docs/ai_issue_log.md`.

### Verification results

From `simulation/transcript_all.txt` (ModelSim-Altera 10.1d, re-run for this repository):

| Module | PASS | FAIL | Coverage |
|---|---|---|---|
| key_expansion | 707 | 0 | 4 FIPS-197 keys × 11 round keys, protocol checks, 50 random keys vs. reference model |
| sub_bytes | 24 | 0 | all 256 S-box values in every byte lane |
| shift_rows | 7 | 0 | spec example, 200 random values, inverse round-trip |
| mix_columns | 10 | 0 | spec example, bypass, 200 random values |
| add_round_key | 7 | 0 | spec example, 200 random values |
| round_controller | 37 | 0 | round sequence, busy/done, ignore rules, reset |
| aes_top (integration) | 54 | 0 | FIPS-197 vectors + 16 vectors + edge cases E01–E13 |

The design also passed the instructor's two independent testbenches (11/11 and 15/15). Those files are course material and are not included here.

**Limitation:** verified in RTL simulation and Quartus Analysis & Elaboration only. The 128-bit ports need more pins than the DE0 board has, so running on the board would require a serial wrapper.

## Quick Start

Requirements: ModelSim-Altera (or any ModelSim with `vsim` on PATH), Windows PowerShell.

Run the full regression (all 7 modules, bottom-up):

```powershell
powershell -ExecutionPolicy Bypass -File scripts\run_all_batch.ps1
```

Expected last line: `==> REGRESSION: ALL 7 MODULES PASSED`. The combined log is written to `simulation\transcript_all.txt`.

Run one module (`<m>` = `key_expansion`, `sub_bytes`, `shift_rows`, `mix_columns`, `add_round_key`, `round_controller`, `aes_top`):

```powershell
powershell -ExecutionPolicy Bypass -File scripts\run_<m>_batch.ps1      # batch + transcript
powershell -ExecutionPolicy Bypass -File scripts\run_<m>_modelsim.ps1   # ModelSim GUI with waveform
powershell -ExecutionPolicy Bypass -File scripts\run_<m>_gtkwave.ps1    # VCD + GTKWave
```

If `vsim` is not on PATH, the scripts fall back to `D:\Program Files (x86)\modelsim_ase\win32aloem\vsim.exe`; edit that path in the script for your machine.

## Repository layout

```
rtl/          key_expansion.v sub_bytes.v shift_rows.v mix_columns.v add_round_key.v round_controller.v aes_top.v
testbench/    self-checking testbench per module + integration testbench
scripts/      run_<module>_{batch,modelsim,gtkwave}.ps1 + .do files, run_all_batch.ps1
simulation/   transcript_all.txt (latest regression run)
docs/         02_design_contract.md, 03_test_vectors.md, ai_issue_log.md
```
