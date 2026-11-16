# Low-Power 16-bit ALU with Clock Gating: Design

Date: 2026-11-16. Revision 2 (as built). Items marked **[call]** were decided by Claude, not by the project owner, and are open to change.

**Changes in revision 2**
- Base paper set by the owner: Shinde et al., IRJET 2017. Section 4 and the opcode table changed to follow it.
- Opcodes 9 to 15 are no longer reserved; they carry the paper's remaining operations.
- Style 0 is defined as "every bank loads every cycle" (it was "on every `valid_i`").
- The Yosys commands live in the Makefile; there is no separate `syn/` script.
- Measured results are in `README.md`.

## 1. Intent

A self project with two purposes: a CV entry that survives interview questioning, and real learning about low-power RTL. Every CV claim must be backed by an artifact in the repository (a waveform, a log, a count).

## 2. Goals, non-goals, anti-goals

**Goals**
- A 16-bit registered ALU in synthesizable Verilog-2001 with a carry-lookahead adder and a combinational radix-4 Booth multiplier.
- Fine-grained clock gating: each functional unit has its own operand registers, clocked only when that unit is selected.
- The same RTL builds in four gating styles so they can be compared on one testbench and one stimulus.
- A self-checking testbench that proves the four styles equivalent and reports switching activity.
- A Yosys synthesis check that proves the RTL is synthesizable and shows what each clock gate becomes.

**Non-goals**
- Backend: floorplan, CTS, routing, post-layout timing or power.
- FPGA implementation. This is ASIC-style RTL.
- UVM. The testbench is plain Verilog so it runs on Icarus Verilog.
- A multi-cycle multiplier (possible extension).

**Anti-goals**
- Quoting power in mW or "X % power reduction". Without layout there is no credible power number. The evidence is toggle counts.
- Repeating the base paper's "66.7 % dynamic power" figure. It is not reproduced here.

## 3. Constraints

- Tools: Icarus Verilog (simulation), Yosys (generic synthesis). Open source only.
- Positive-edge flip-flops, single clock, asynchronous active-low reset.
- Fixed latency of 2 clock cycles from `valid_i` to `valid_o`.

## 4. Approaches considered

**Where to prove the gating:** Vivado only / Vivado + open ASIC flow / ASIC flow only. Owner chose **ASIC flow only**, then cut the backend, leaving RTL + simulation + a synthesis check.

**Gating granularity:** coarse (one enable) / fine-grained per unit / fine-grained with a multi-cycle Booth FSM. Owner chose **fine-grained per unit**.

**How the two gate styles coexist:** one parameterised wrapper building several variants / mixing both styles in one design. Owner chose **the parameterised wrapper**, because only that gives a like-for-like comparison.

**Relation to the papers:** first "reference only", then the owner supplied a base paper: K. Shinde et al., "Design & implementation of 16 bit low power ALU with clock gating", IRJET vol. 4 no. 3, 2017. The design follows that paper's structure (per-unit operand registers on gated clocks, output multiplexer, output register) and its operation list. Departures **[call]**:

| Paper | This design | Reason |
|---|---|---|
| Two units | Three units: the multiplier is separate | The paper lists `A*B` but describes no multiplier; the owner's requirement names a Booth multiplier |
| Gated clock = `clk AND s2` | Latch-free OR gate and latch-based gate | The bare AND gate glitches when the enable changes in the high phase (measured: 289 edges for 200 intended) |
| Carry-skip adder | Carry-lookahead adder | Owner's requirement |
| `s2 s1 s0` + carry in | 4-bit opcode | 16 operations |
| Output register on "either gated clock" | Own gate, enabled by `valid` | Avoids a clock multiplexer |
| `B - A` | Not included | 16 opcodes were full; swap the operands of SUB |

## 5. Architecture

```
 valid_i, op_i ──► unit decode ──► en_add / en_log / en_mul
                                      │
 a_i, b_i ──► [add operand regs] ──► operand select ─► CLA ──┐
          ──► [log operand regs] ──► logic / shift ──────────┼─► result mux ─► [output regs] ─► result_o, flags_o
          ──► [mul operand regs] ──► Booth radix-4 ──────────┘       ▲
 op_i, valid_i ──► [control regs, always clocked] ──────────────────┘──► valid_o
```

Stage 1 captures operands into the selected unit's register bank. Stage 2 captures the selected unit's result. The control registers (`op_q`, `valid_q`, `valid_o`) are 6 flip-flops and stay ungated **[call]**.

### 5.1 Interface

| Port | Dir | Width | Meaning |
|---|---|---|---|
| `clk` | in | 1 | Clock |
| `rst_n` | in | 1 | Asynchronous reset, active low |
| `test_en_i` | in | 1 | Forces all clock gates open (scan test) **[call]** |
| `valid_i` | in | 1 | Operation request |
| `op_i` | in | 4 | Opcode |
| `a_i`, `b_i` | in | 16 | Operands |
| `valid_o` | out | 1 | Result valid, 2 cycles after `valid_i` |
| `result_o` | out | 32 | Result; upper 16 bits are zero except for MUL |
| `flags_o` | out | 4 | `{Z, N, C, V}` |

### 5.2 Opcodes **[call]**

| Code | Op | Unit | Code | Op | Unit |
|---|---|---|---|---|---|
| 0 | ADD `a + b` | add | 8 | MUL signed, 32 bits | mul |
| 1 | SUB `a - b` | add | 9 | INC `a + 1` | add |
| 2 | AND | log | 10 | DEC `a - 1` | add |
| 3 | OR | log | 11 | NEG `-a` | add |
| 4 | XOR | log | 12 | NOT `~a` | log |
| 5 | SLL `a << b[3:0]` | log | 13 | NAND | log |
| 6 | SRL `a >> b[3:0]` | log | 14 | NOR | log |
| 7 | SRA | log | 15 | XNOR | log |

Every arithmetic operation is one pass through the adder as `x + y + cin`: ADD `a + b + 0`, SUB `a + ~b + 1`, INC `a + 0 + 1`, DEC `a + FFFF + 0`, NEG `~a + 0 + 1`.

### 5.3 Flags **[call]**

- `Z`: result is zero (32 bits for MUL, 16 bits otherwise).
- `N`: sign bit of the result (bit 31 for MUL, bit 15 otherwise).
- `C`, `V`: the adder's carry out and signed overflow for the five arithmetic operations, zero otherwise. For SUB, `C` is "not borrow".

### 5.4 Gating styles

| Value | Name | Operand registers | What it represents |
|---|---|---|---|
| 0 | `NONE` | Every bank loads every cycle; synthesis merges the three identical operand banks into one | The conventional ungated ALU |
| 1 | `ENABLE_FF` | Free-running clock, recirculating mux on D | What a designer writes when the tool is expected to insert gates |
| 2 | `LATCH_FREE` | `gclk = clk \| ~en` | Latch-free gate |
| 3 | `LATCH_BASED` | Low-transparent latch on `en`, then `gclk = clk & en_lat` | Standard ICG cell |

**Why the latch-free gate is an OR, not an AND [call].** The enable comes from `valid_i` and `op_i`, which are launched by positive-edge flops upstream and therefore change just after the rising edge, while `clk` is high. An AND gate passes that change straight to the gated clock and creates a late, spurious rising edge. An OR gate holds the gated clock high during the high phase, so the change is masked. The cost is a half-cycle timing constraint: the enable must settle before the falling edge and stay stable while the clock is low. The latch-based gate has no such constraint.

**Reset.** Asynchronous, because a gated register receives no clock edges while idle and so could never take a synchronous reset.

## 6. Module list

| File | Purpose |
|---|---|
| `rtl/clk_gate.v` | One clock-gate cell, style by parameter (plus a bare-AND style for the glitch demonstration) |
| `rtl/gated_reg.v` | Register bank with enable, built per `GATE_STYLE` |
| `rtl/cla16.v` | 16-bit carry-lookahead adder (4-bit CLA blocks + second-level lookahead) |
| `rtl/booth_mul16.v` | Signed 16x16 radix-4 Booth multiplier, 8 partial products |
| `rtl/logic_shift16.v` | AND, OR, XOR, NOT, NAND, NOR, XNOR, SLL, SRL, SRA |
| `rtl/alu16_top.v` | Decode, three units, result mux, flags, output stage |
| `tb/tb_alu16.v` | Self-checking testbench with activity counters |
| `tb/tb_clk_gate_glitch.v` | AND-gate glitch demonstration |
| `tb/tb_cla16.v`, `tb/tb_booth_mul16.v`, `tb/tb_logic_shift16.v` | Unit benches |
| `Makefile` | `unit`, `sim`, `synth`, `wave`, `all` |

## 7. Verification

- **Reference model:** behavioural Verilog operators in the testbench.
- **Directed tests:** corner operands (0, 1, 0x7FFF, 0x8000, 0xFFFF) crossed over all 16 opcodes; all 16 shift amounts; reset while every gate is closed.
- **Workloads, 20 000 operations each:** (W1) idle-heavy, about 10 % valid; (W2) bursts of 64 operations on one unit at a time; (W3) a random unit every cycle. Units are equally likely in W1 and W3.
- **Pass criterion:** zero mismatches on `valid_o`, `result_o` and `flags_o` for all four styles.
- **Switching metrics:** clock-pin events (rising edges at each bank's clock times the bank width), register output toggles, and toggles on the three unit outputs. For style 0 the merged operand bank is counted once.
- **Synthesis check:** Yosys generic synthesis of each style; latches must appear only in style 3, one per gate.

## 8. CV wording

Rewrite from the measured results in `README.md`. The original entry named Vivado/Xsim, "latch-free and latch-based" without a comparison, and a July to September 2026 period; the tools and dates must be replaced with the real ones.
