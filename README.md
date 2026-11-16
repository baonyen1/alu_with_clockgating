# Low-Power 16-bit ALU with Clock Gating

A 16-bit registered ALU in synthesizable Verilog-2001. Each functional unit sits behind its own operand register bank, and a bank is clocked only when its unit is selected. One parameter rebuilds the design in four clocking styles so they can be compared on the same testbench and the same stimulus.

Tools: Icarus Verilog 12 (simulation), Yosys 0.33 (generic synthesis). No backend; this is RTL-level work.

## Base paper and what was changed

Base: K. Shinde, P. Marathe, P. Kesarkar, B. Lakshmipraba, "Design & implementation of 16 bit low power ALU with clock gating", IRJET vol. 4 issue 3, March 2017 (itself based on A. Mitra, IJARCET vol. 2 issue 6, 2013).

| Paper | This design | Reason |
|---|---|---|
| Arithmetic unit and logic unit, each fed by registers on a gated clock; output multiplexer; output register | Same structure, with a third unit (multiplier) | The paper's block diagram lists `A*B` but describes no multiplier |
| Gated clock = `clk AND s2` | Latch-free (OR) and latch-based (latch + AND) gates, selectable | A bare AND gate produces extra clock edges when the enable changes while the clock is high. `tb_clk_gate_glitch` measures this: 289 edges where 200 were intended |
| Variable-block carry-skip adder | Two-level carry-lookahead adder | Project requirement |
| Select lines `s2 s1 s0` + carry in | 4-bit opcode | 16 operations |
| Output register clocked by "either gated clock" | Output register on its own gate, enabled by `valid` | Avoids a clock multiplexer |
| VHDL, Spartan-3E | Verilog-2001, technology-independent | ASIC-style RTL |
| Operations in the paper's Fig. 1 | All included except `B - A` (swap the operands of SUB) | 16 opcodes were full |

## Architecture

```
 valid_i, op_i ──► unit decode ──► en_add / en_log / en_mul
                                      │
 a_i, b_i ──► [add operand regs] ──► operand select ─► CLA ──┐
          ──► [log operand regs] ──► logic / shift ──────────┼─► result mux ─► [output regs] ─► result_o, flags_o
          ──► [mul operand regs] ──► Booth radix-4 ──────────┘       ▲
 op_i, valid_i ──► [6 control flops, always clocked] ───────────────┘──► valid_o
```

Latency is 2 cycles. Reset is asynchronous and active low, because a gated bank gets no clock edges while idle.

| Code | Op | Code | Op | Code | Op | Code | Op |
|---|---|---|---|---|---|---|---|
| 0 | ADD | 4 | XOR | 8 | MUL (signed, 32-bit) | 12 | NOT a |
| 1 | SUB | 5 | SLL | 9 | INC | 13 | NAND |
| 2 | AND | 6 | SRL | 10 | DEC | 14 | NOR |
| 3 | OR | 7 | SRA | 11 | NEG | 15 | XNOR |

Flags are `{Z, N, C, V}`. C and V come from the adder for ADD, SUB, INC, DEC, NEG and are 0 otherwise; for SUB, C means "no borrow". Z and N use 32 bits for MUL and 16 bits otherwise.

### Gating styles (`GATE_STYLE`)

| Value | Name | Flop clocking |
|---|---|---|
| 0 | `NONE` | Every bank loads every cycle. The three operand banks then hold identical data, and synthesis merges them into one shared register: the conventional ungated ALU |
| 1 | `ENABLE_FF` | Per-unit enables on the D side, free-running clock |
| 2 | `LATCH_FREE` | Per-unit enables drive `gclk = clk \| ~en` |
| 3 | `LATCH_BASED` | Per-unit enables drive a low-transparent latch, then `gclk = clk & en_lat` |

**Why the latch-free gate is an OR.** The enable is launched by rising-edge flops, so it changes while `clk` is high. An OR gate holds the gated clock high through that phase, so the change is masked. The price is that the enable must settle before the falling edge and stay stable while `clk` is low: a half-cycle path. The latch-based gate is opaque while `clk` is high and needs only ordinary full-cycle setup, which is why it is the standard library cell.

## Results

All numbers below were produced by `make all` on the committed sources.

### Function

| Bench | Result |
|---|---|
| `tb_cla16`, `tb_booth_mul16`, `tb_logic_shift16` | PASS (corner cross + 20 000 to 50 000 random vectors each) |
| `tb_alu16`, styles 0, 1, 2, 3 | 60 643 results checked per style, 0 errors |
| `tb_alu16`, styles 2 and 3 with `test_en_i = 1` | 0 errors |
| Injected bug (SUB carry-in forced to 0) | 7 783 errors reported, so the scoreboard does detect faults |

### Switching activity

Workloads, 20 000 operations each, each unit equally likely in W1 and W3:
W1 = about 10 % of cycles busy; W2 = bursts of 64 operations per unit; W3 = a different random unit every cycle.

**Clock-pin events** (rising edges at flop clock pins, summed over the four register banks):

| Workload | 0 NONE | 1 ENABLE_FF | 2 LATCH_FREE | 3 LATCH_BASED | Gated vs NONE |
|---|---|---|---|---|---|
| W1 idle-heavy | 13 679 696 | 26 554 704 | 1 360 000 | 1 360 000 | -90.1 % |
| W2 bursts | 1 360 272 | 2 640 528 | 1 360 000 | 1 360 000 | 0.0 % |
| W3 mixed | 1 360 272 | 2 640 528 | 1 360 000 | 1 360 000 | 0.0 % |

**Toggles on the three unit outputs** (adder, logic/shift, multiplier):

| Workload | 0 NONE | 1, 2, 3 | Change |
|---|---|---|---|
| W1 idle-heavy | 1 223 983 | 593 394 | -51.5 % |
| W2 bursts | 1 133 262 | 496 512 | -56.2 % |
| W3 mixed | 1 227 537 | 594 007 | -51.6 % |

Reading the tables:

- Clock gating removes clock-pin activity only for cycles in which a bank is idle. When the ALU is busy every cycle, the gated design clocks 68 flops per operation (one 32-bit operand bank and the 36-bit output bank), the same as the ungated design with its single shared operand register.
- The saving under full load comes from the separate operand banks: a unit that is not selected sees no new operands, so its logic does not switch. This is operand isolation, and style 1 gets it too.
- Style 1 has the highest clock-pin count because all 132 gated-bank flops are clocked every cycle. Adding real clock gates (styles 2, 3) is what removes that cost.
- Styles 2 and 3 are identical in every count. They differ in timing constraints and in cells, not in activity.

### Synthesis (Yosys generic gates, flattened)

| Style | Cells | Flip-flops | Latches |
|---|---|---|---|
| 0 NONE | 3 152 | 74 | 0 |
| 1 ENABLE_FF | 3 233 | 138 | 0 |
| 2 LATCH_FREE | 3 242 | 138 | 0 |
| 3 LATCH_BASED | 3 245 | 138 | 4 |

The per-unit banks cost 64 extra flops and about 3 % more cells than the ungated design. The only latches are the four in the clock gates.

### Bare AND gate

`tb_clk_gate_glitch`: with the enable changing 1 ns after the rising edge, 200 gated edges were intended. The OR gate and the latch-based gate each produced 200. The bare AND gate produced 289. Run `make wave` and open `build/glitch.vcd` to see the extra edges.

## Limits of these results

- Toggle counts are from zero-delay RTL simulation. They count functional transitions, not glitches inside the combinational logic, and they are not power in watts.
- The clock network up to the gates and the gate cells themselves are not counted.
- The generic Yosys cell counts are not area. No timing analysis was run, so "high-speed" is a property of the adder and multiplier architectures, not a measured frequency.
- The latch-free style's half-cycle constraint is described but not checked by a timing tool.
- While idle, the bench holds the inputs at their last values. If an upstream block changed them while idle, style 0 would switch more than shown here.

## Running

```
make all      # unit benches, system bench in 4 styles, synthesis of 4 styles
make wave     # VCD of the clock-gate glitch bench
```

## Files

| File | Purpose |
|---|---|
| `rtl/clk_gate.v` | Clock-gate cell, four styles plus the bare-AND demo |
| `rtl/gated_reg.v` | Register bank built on `clk_gate` |
| `rtl/cla16.v` | 16-bit two-level carry-lookahead adder |
| `rtl/booth_mul16.v` | Signed 16x16 radix-4 Booth multiplier |
| `rtl/logic_shift16.v` | Logic and shift unit |
| `rtl/alu16_top.v` | Top level |
| `tb/` | Unit benches, system bench, glitch bench |
| `docs/` | Design and plan |

## References

1. K. Shinde et al., "Design & implementation of 16 bit low power ALU with clock gating", IRJET, vol. 4, no. 3, 2017.
2. A. Mitra, "Design and implementation of low power 16 bit ALU with clock gating", IJARCET, vol. 2, no. 6, 2013.
3. B. Pandey and M. Pattanaik, "Clock Gating Aware Low Power ALU Design and Implementation on FPGA", IJFCC, vol. 2, no. 5, 2013, DOI 10.7763/IJFCC.2013.V2.206.
