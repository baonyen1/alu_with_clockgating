# Low-Power 16-bit ALU Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A 16-bit registered ALU in Verilog-2001 that builds in four clock-gating styles from one source, with a self-checking testbench that proves the styles equivalent and reports switching activity.

**Architecture:** Three functional units (CLA add/sub, logic/shift, Booth radix-4 multiply), each behind its own operand register bank. Every bank is a `gated_reg` whose clocking is chosen by `GATE_STYLE`. A 2-cycle pipeline: operand capture, then result capture.

**Tech Stack:** Verilog-2001, Icarus Verilog 12 (`iverilog -g2005`), Yosys 0.33, GNU Make.

**Spec:** Project doc `claude/2026-11-16-low-power-alu-design.md`

## Global Constraints

- Positive-edge flip-flops, one clock, asynchronous active-low reset `rst_n`.
- Latency from `valid_i` to `valid_o` is exactly 2 cycles.
- `GATE_STYLE`: 0 `NONE`, 1 `ENABLE_FF`, 2 `LATCH_FREE` (`gclk = clk | ~en`), 3 `LATCH_BASED` (low-transparent latch, then AND).
- Opcodes: 0 ADD, 1 SUB, 2 AND, 3 OR, 4 XOR, 5 SLL, 6 SRL, 7 SRA, 8 MUL; 9 to 15 reserved, result zero.
- Flags `{Z,N,C,V}`; C and V only for ADD/SUB; SUB carry is "not borrow"; Z and N use 32 bits for MUL, 16 bits otherwise.
- No `*`, `+` or `-` operators on data in `cla16.v` and `booth_mul16.v` beyond what the algorithm itself defines (the CLA must be explicit generate/propagate; the Booth multiplier may sum its partial products with `+`).
- No power figures in mW anywhere. Switching evidence is toggle counts.

## Review Focus

1. Enable changing while `clk` is high: the latch-free gate must not produce an extra edge. Test: Task 1 glitch bench.
2. Back-to-back operations on different units every cycle: a result must never come from a stale operand bank. Test: Task 5 workload W3.
3. Reset asserted while clocks are gated off: all banks must clear. Test: Task 5 reset-during-idle check.
4. Booth corner operands `0x8000 * 0x8000`, `0x8000 * 0xFFFF`, `0x7FFF * 0x7FFF`. Test: Task 3 directed vectors.
5. Reserved opcodes with `valid_i` high: no unit enabled, result zero, `valid_o` still follows. Test: Task 5 directed vectors.

---

### Task 1: Clock gate cell and gated register bank

**Files:** Create `rtl/clk_gate.v`, `rtl/gated_reg.v`, `tb/tb_clk_gate_glitch.v`

**Interfaces (produces):**
- `clk_gate #(parameter STYLE = 3) (input clk, input en, input test_en, output gclk)`. STYLE 0 and 1: `gclk = clk`. STYLE 2: OR gate. STYLE 3: latch + AND. STYLE 4: bare AND (`gclk = clk & en`), used only by the glitch bench.
- `gated_reg #(parameter WIDTH = 16, parameter GATE_STYLE = 3) (input clk, input rst_n, input test_en, input en, input [WIDTH-1:0] d, output reg [WIDTH-1:0] q)`. Internal wire named `reg_clk` is the clock that reaches the flops (the testbench counts its edges). Styles 0 and 1 use `clk` with `if (en) q <= d`; styles 2 and 3 use `gclk` with `q <= d`.

- [ ] Step 1: Write `tb_clk_gate_glitch.v`: drive `en` 0→1 and 1→0 at 1 ns after a rising edge (clock period 10 ns) into three `clk_gate` instances (STYLE 2, 3, 4). Count rising edges of each `gclk` and compare with the count of rising `clk` edges at which `en` was 1. Assertions: STYLE 2 and 3 match the expected count; STYLE 4 does not (print the surplus).
- [ ] Step 2: Run, confirm it fails to compile (modules missing).
- [ ] Step 3: Implement both modules.
- [ ] Step 4: Run, expect `PASS` and a line reporting the AND-gate surplus edges.
- [ ] Step 5: Commit.

### Task 2: Carry-lookahead adder

**Files:** Create `rtl/cla16.v`, `tb/tb_cla16.v`

**Interfaces (produces):** `cla16 (input [15:0] a, input [15:0] b, input cin, output [15:0] sum, output cout, output ovf)`; `ovf` is signed overflow (carry into bit 15 XOR carry out).

- [ ] Step 1: Bench: corner operands {0, 1, 0x7FFF, 0x8000, 0xFFFF} crossed, both `cin`, plus 50 000 random vectors, checked against `{cout,sum} == a + b + cin` and the textbook overflow rule.
- [ ] Step 2: Run, fails to compile.
- [ ] Step 3: Implement as four 4-bit CLA blocks with block generate/propagate and a second-level lookahead.
- [ ] Step 4: Run, expect `PASS`.
- [ ] Step 5: Commit.

### Task 3: Radix-4 Booth multiplier

**Files:** Create `rtl/booth_mul16.v`, `tb/tb_booth_mul16.v`

**Interfaces (produces):** `booth_mul16 (input [15:0] a, input [15:0] b, output [31:0] p)`, signed.

- [ ] Step 1: Bench: Review Focus item 4 vectors, the corner cross, 50 000 random vectors, checked against `$signed(a) * $signed(b)`.
- [ ] Step 2: Run, fails to compile.
- [ ] Step 3: Implement: 8 Booth digits from `{b, 1'b0}` in overlapping triplets, each selecting 0, ±a, ±2a as a sign-extended 32-bit partial product shifted by 2i, summed.
- [ ] Step 4: Run, expect `PASS`.
- [ ] Step 5: Commit.

### Task 4: Logic and shift unit

**Files:** Create `rtl/logic_shift16.v`, `tb/tb_logic_shift16.v`

**Interfaces (produces):** `logic_shift16 (input [3:0] op, input [15:0] a, input [15:0] b, output reg [15:0] y)`; opcodes outside 2 to 7 give zero.

- [ ] Step 1: Bench: every opcode 2 to 7 with all 16 shift amounts on the corner operands plus 20 000 random vectors.
- [ ] Step 2: Run, fails to compile.
- [ ] Step 3: Implement.
- [ ] Step 4: Run, expect `PASS`.
- [ ] Step 5: Commit.

### Task 5: ALU top and system testbench

**Files:** Create `rtl/alu16_top.v`, `tb/tb_alu16.v`

**Interfaces:**
- Consumes: all modules above.
- Produces: `alu16_top #(parameter GATE_STYLE = 3) (input clk, rst_n, test_en_i, valid_i, input [3:0] op_i, input [15:0] a_i, b_i, output valid_o, output [31:0] result_o, output [3:0] flags_o)`. Register bank instance names: `u_reg_add` (32 bits), `u_reg_log` (32), `u_reg_mul` (32), `u_reg_out` (36).

- [ ] Step 1: Write `tb_alu16.v` with parameter `GATE_STYLE`: reference model on behavioural operators with a 2-deep expected queue; directed vectors (corner cross on every opcode 0 to 15, all shift amounts); reset-during-idle check; workloads W1 (10 % valid), W2 (bursts of 64 per unit), W3 (random opcode, always valid), 20 000 operations each. While idle the bench holds `a_i`, `b_i`, `op_i` at their last values. Counters per bank, reset at the start of each workload: clock-pin events (`WIDTH` per rising edge of `reg_clk`) and data toggles (popcount of `q ^ q_previous`). Final lines: `RESULT style=<n> errors=<n>` and one `ACT` line per workload with the totals.
- [ ] Step 2: Run, fails to compile.
- [ ] Step 3: Implement `alu16_top.v`. In style 0 every bank's enable is tied high. In styles 1 to 3 the operand enables are `valid_i` AND unit-select, and the output bank enable is `valid_q`.
- [ ] Step 4: Run for styles 0, 1, 2, 3; expect `errors=0` four times.
- [ ] Step 5: Commit.

### Task 6: Synthesis check, Makefile, README

**Files:** Create `syn/synth.ys.in`, `Makefile`, `README.md`

- [ ] Step 1: Makefile targets `unit`, `sim` (all four styles), `synth` (Yosys `synth -top alu16_top -flatten` per style with `chparam`, then `stat`), `all`.
- [ ] Step 2: Run `make all`. Expect all benches `PASS`, and Yosys latch count 0 for styles 0 to 2 and 4 for style 3.
- [ ] Step 3: README: architecture, how to run, measured activity table per workload and style, synthesis cell counts, the AND-gate glitch result, limitations, references.
- [ ] Step 4: Commit.

---

## As-built notes (2026-11-16)

- Tasks 1 to 6 are complete; `make all` passes.
- After Task 5 the owner supplied a base paper (Shinde et al., IRJET 2017). Opcodes 9 to 15, reserved in this plan, now carry INC, DEC, NEG, NOT, NAND, NOR, XNOR. Review Focus item 5 (reserved opcodes) no longer applies.
- Style 0: the testbench counts the three identical operand banks once, because synthesis merges them.
- Task 6: the Yosys commands are in the Makefile; `syn/synth.ys.in` was not created.
