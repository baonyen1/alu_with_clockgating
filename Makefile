# Low-power 16-bit ALU with clock gating
#   make unit   - unit benches (clock gate, CLA, Booth, logic/shift)
#   make sim    - system bench in all four gating styles
#   make synth  - Yosys generic synthesis of each style, cell statistics
#   make wave   - VCD of the clock-gate glitch bench (build/glitch.vcd)
#   make all    - everything above except wave

IVERILOG ?= iverilog
VVP      ?= vvp
YOSYS    ?= yosys

RTL    := $(wildcard rtl/*.v)
UNITS  := tb_clk_gate_glitch tb_cla16 tb_booth_mul16 tb_logic_shift16
STYLES := 0 1 2 3
BUILD  := build

.PHONY: all unit sim synth wave clean

all: unit sim synth

$(BUILD):
	mkdir -p $(BUILD)

unit: | $(BUILD)
	@for t in $(UNITS); do \
		$(IVERILOG) -g2005 -o $(BUILD)/$$t tb/$$t.v $(RTL) || exit 1; \
		$(VVP) -n $(BUILD)/$$t | grep -E "PASS|FAIL|expected=" ; \
	done

sim: | $(BUILD)
	@for s in $(STYLES); do \
		$(IVERILOG) -g2005 -P tb_alu16.GATE_STYLE=$$s -o $(BUILD)/tb_alu16_s$$s tb/tb_alu16.v $(RTL) || exit 1; \
		$(VVP) -n $(BUILD)/tb_alu16_s$$s > $(BUILD)/sim_s$$s.log; \
		grep -E "ACT|RESULT|PASS|FAIL|MISMATCH" $(BUILD)/sim_s$$s.log; \
	done

synth: | $(BUILD)
	@for s in $(STYLES); do \
		$(YOSYS) -q -l $(BUILD)/synth_s$$s.log -p "read_verilog $(RTL); hierarchy -top alu16_top -chparam GATE_STYLE $$s; synth -top alu16_top -flatten; stat" > /dev/null 2>&1 || { echo "synthesis failed for style $$s"; exit 1; }; \
		echo "== GATE_STYLE $$s =="; \
		sed -n '/Number of cells/,$$p' $(BUILD)/synth_s$$s.log | grep -E "Number of cells|DFF|DLATCH" ; \
	done

wave: | $(BUILD)
	$(IVERILOG) -g2005 -DDUMP -o $(BUILD)/tb_clk_gate_glitch tb/tb_clk_gate_glitch.v $(RTL)
	cd $(BUILD) && $(VVP) -n tb_clk_gate_glitch

clean:
	rm -rf $(BUILD)
