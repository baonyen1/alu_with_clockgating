// -----------------------------------------------------------------------------
// tb_alu16 : self-checking system bench for alu16_top.
//
// Run once per GATE_STYLE (0..3). The same stimulus (same seed) is applied to
// every style, so the activity numbers are directly comparable.
//
//   * Reference model built on behavioural operators, 2-cycle expected queue.
//   * Directed vectors: corner operands on all 16 opcodes, all shift amounts.
//   * Reset while the clocks are gated off.
//   * Three workloads, NOPS operations each:
//       W1 idle-heavy : about 10 % of cycles carry an operation
//       W2 bursts     : 64 operations on one unit, then the next unit
//       W3 mixed      : a random unit on every cycle
//     In W1 and W3 each of the three units is equally likely.
//   * Activity per workload:
//       clock-pin events = rising edges at the flop clock pins (edges x width)
//       register toggles = bit flips on the register bank outputs
//       unit toggles     = bit flips on the three unit outputs (zero-delay,
//                          so this counts functional transitions, not glitches)
//
// Inputs are driven with non-blocking assignments at the rising edge, i.e. they
// change while clk is high, as they would when launched by upstream flops.
// While idle the bench holds op/a/b at their last values.
// -----------------------------------------------------------------------------
`timescale 1ns/1ps

// Counts clock edges on one pin and bit flips on one bus.
module act_mon #(
    parameter WIDTH = 16
) (
    input wire             clk_pin,
    input wire [WIDTH-1:0] bus,
    input wire             counting
);
    integer clk_events;
    integer dat_toggles;
    integer k;
    reg [WIDTH-1:0] prev;
    reg [WIDTH-1:0] diff;

    initial begin
        clk_events  = 0;
        dat_toggles = 0;
        prev        = {WIDTH{1'b0}};
    end

    always @(posedge clk_pin)
        if (counting) clk_events = clk_events + WIDTH;

    always @(bus) begin
        diff = bus ^ prev;
        if (counting)
            for (k = 0; k < WIDTH; k = k + 1)
                if (diff[k] === 1'b1) dat_toggles = dat_toggles + 1;
        prev = bus;
    end

    task clear;
        begin
            clk_events  = 0;
            dat_toggles = 0;
        end
    endtask
endmodule


module tb_alu16;

    parameter GATE_STYLE = 3;
    parameter NOPS       = 20000;
    parameter TEST_EN    = 0;       // 1: scan mode, every clock gate forced open

    reg         clk = 1'b0;
    reg         rst_n = 1'b0;
    reg         valid_i = 1'b0;
    reg  [3:0]  op_i = 4'd0;
    reg  [15:0] a_i = 16'd0;
    reg  [15:0] b_i = 16'd0;
    wire        valid_o;
    wire [31:0] result_o;
    wire [3:0]  flags_o;

    alu16_top #(.GATE_STYLE(GATE_STYLE)) dut (
        .clk       (clk),
        .rst_n     (rst_n),
        .test_en_i (TEST_EN != 0),
        .valid_i   (valid_i),
        .op_i      (op_i),
        .a_i       (a_i),
        .b_i       (b_i),
        .valid_o   (valid_o),
        .result_o  (result_o),
        .flags_o   (flags_o)
    );

    always #5 clk = ~clk;

    // ------------------------------------------------------------------ model
    function [35:0] ref_model;
        input [3:0]  op;
        input [15:0] a;
        input [15:0] b;
        reg [31:0] r;
        reg [16:0] t;
        reg [15:0] s;
        reg [15:0] x, y;
        reg        ci;
        reg        arith;
        reg signed [31:0] m;
        reg z, n, c, v;
        begin
            r = 32'd0; c = 1'b0; v = 1'b0; s = 16'd0;
            x = a; y = b; ci = 1'b0; arith = 1'b1;
            case (op)
                4'd0:  begin x = a;  y = b;        ci = 1'b0; end   // ADD
                4'd1:  begin x = a;  y = ~b;       ci = 1'b1; end   // SUB
                4'd9:  begin x = a;  y = 16'h0000; ci = 1'b1; end   // INC
                4'd10: begin x = a;  y = 16'hFFFF; ci = 1'b0; end   // DEC
                4'd11: begin x = ~a; y = 16'h0000; ci = 1'b1; end   // NEG
                default: arith = 1'b0;
            endcase
            if (arith) begin
                t = {1'b0, x} + {1'b0, y} + {16'd0, ci};
                r = {16'd0, t[15:0]};
                c = t[16];
                v = (x[15] == y[15]) && (t[15] != x[15]);
            end
            case (op)
                4'd2:  begin s = a & b;                  r = {16'd0, s}; end
                4'd3:  begin s = a | b;                  r = {16'd0, s}; end
                4'd4:  begin s = a ^ b;                  r = {16'd0, s}; end
                4'd5:  begin s = a << b[3:0];            r = {16'd0, s}; end
                4'd6:  begin s = a >> b[3:0];            r = {16'd0, s}; end
                4'd7:  begin s = $signed(a) >>> b[3:0];  r = {16'd0, s}; end
                4'd8:  begin m = $signed(a) * $signed(b); r = m; end
                4'd12: begin s = ~a;                     r = {16'd0, s}; end
                4'd13: begin s = ~(a & b);               r = {16'd0, s}; end
                4'd14: begin s = ~(a | b);               r = {16'd0, s}; end
                4'd15: begin s = ~(a ^ b);               r = {16'd0, s}; end
                default: ;
            endcase
            if (op == 4'd8) begin z = (r == 32'd0);        n = r[31]; end
            else            begin z = (r[15:0] == 16'd0);  n = r[15]; end
            ref_model = {z, n, c, v, r};
        end
    endfunction

    // -------------------------------------------------------------- scoreboard
    reg [35:0] exp1, exp2;
    reg        v1, v2;
    integer    errors = 0;
    integer    checks = 0;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            v1 <= 1'b0; v2 <= 1'b0; exp1 <= 36'd0; exp2 <= 36'd0;
        end else begin
            v1   <= valid_i;
            exp1 <= ref_model(op_i, a_i, b_i);
            v2   <= v1;
            exp2 <= exp1;
        end
    end

    always @(negedge clk) begin
        if (rst_n) begin
            if (valid_o !== v2) begin
                errors = errors + 1;
                if (errors <= 10) $display("VALID MISMATCH t=%0t got=%b exp=%b", $time, valid_o, v2);
            end
            if (v2) begin
                checks = checks + 1;
                if ({flags_o, result_o} !== exp2) begin
                    errors = errors + 1;
                    if (errors <= 10)
                        $display("DATA MISMATCH t=%0t got flags=%b res=%h exp flags=%b res=%h",
                                 $time, flags_o, result_o, exp2[35:32], exp2[31:0]);
                end
            end
        end
    end

    // ---------------------------------------------------------------- activity
    reg counting = 1'b0;

    act_mon #(.WIDTH(32)) m_add (.clk_pin(dut.u_reg_add.reg_clk), .bus(dut.u_reg_add.q), .counting(counting));
    act_mon #(.WIDTH(32)) m_log (.clk_pin(dut.u_reg_log.reg_clk), .bus(dut.u_reg_log.q), .counting(counting));
    act_mon #(.WIDTH(32)) m_mul (.clk_pin(dut.u_reg_mul.reg_clk), .bus(dut.u_reg_mul.q), .counting(counting));
    act_mon #(.WIDTH(36)) m_out (.clk_pin(dut.u_reg_out.reg_clk), .bus(dut.u_reg_out.q), .counting(counting));

    // Unit outputs: only the bus counter is meaningful here.
    act_mon #(.WIDTH(17)) m_u_add (.clk_pin(1'b0), .bus({dut.add_cout, dut.add_sum}), .counting(counting));
    act_mon #(.WIDTH(16)) m_u_log (.clk_pin(1'b0), .bus(dut.log_y),                   .counting(counting));
    act_mon #(.WIDTH(32)) m_u_mul (.clk_pin(1'b0), .bus(dut.mul_p),                   .counting(counting));

    integer cyc_start;
    integer cycles = 0;
    always @(posedge clk) cycles = cycles + 1;

    task act_begin;
        begin
            m_add.clear; m_log.clear; m_mul.clear; m_out.clear;
            m_u_add.clear; m_u_log.clear; m_u_mul.clear;
            cyc_start = cycles;
            counting  = 1'b1;
        end
    endtask

    task act_report;
        input [8*2-1:0] name;
        integer dup;
        begin
            counting = 1'b0;
            // In style 0 the three operand banks load the same data on every
            // cycle, so they are one register in hardware (Yosys merges them:
            // 74 flops, not 138). Count that shared bank once.
            dup = (GATE_STYLE == 0) ? 0 : 1;
            $display("ACT style=%0d wl=%0s cycles=%0d clk_add=%0d clk_log=%0d clk_mul=%0d clk_out=%0d clk_total=%0d reg_toggles=%0d unit_add=%0d unit_log=%0d unit_mul=%0d unit_total=%0d",
                     GATE_STYLE, name, cycles - cyc_start,
                     m_add.clk_events, dup * m_log.clk_events, dup * m_mul.clk_events, m_out.clk_events,
                     m_add.clk_events + dup * (m_log.clk_events + m_mul.clk_events) + m_out.clk_events,
                     m_add.dat_toggles + dup * (m_log.dat_toggles + m_mul.dat_toggles) + m_out.dat_toggles,
                     m_u_add.dat_toggles, m_u_log.dat_toggles, m_u_mul.dat_toggles,
                     m_u_add.dat_toggles + m_u_log.dat_toggles + m_u_mul.dat_toggles);
        end
    endtask

    // ------------------------------------------------------------------ driver
    task drive;
        input        v;
        input [3:0]  op;
        input [15:0] a;
        input [15:0] b;
        begin
            @(posedge clk);
            valid_i <= v;
            if (v) begin
                op_i <= op;
                a_i  <= a;
                b_i  <= b;
            end
        end
    endtask

    task idle;
        input integer n;
        integer q;
        begin
            for (q = 0; q < n; q = q + 1) drive(1'b0, 4'd0, 16'd0, 16'd0);
        end
    endtask

    function [3:0] unit_op;   // random opcode inside one unit: 0 add, 1 log, 2 mul
        input integer unit;
        integer r;
        begin
            case (unit)
                0: begin                       // ADD SUB INC DEC NEG
                    r = $urandom % 5;
                    unit_op = (r < 2) ? r : (7 + r);
                end
                1: begin                       // 2..7 and 12..15
                    r = $urandom % 10;
                    unit_op = (r < 6) ? (2 + r) : (6 + r);
                end
                default: unit_op = 4'd8;       // MUL
            endcase
        end
    endfunction

    reg [15:0] corner [0:4];
    integer i, j, k, n, unit;
    integer seed;

    initial begin
        seed = 32'h00C0FFEE;
        i = $urandom(seed);   // same stimulus for every style

        corner[0] = 16'h0000; corner[1] = 16'h0001; corner[2] = 16'h7FFF;
        corner[3] = 16'h8000; corner[4] = 16'hFFFF;

        // Reset, released while clk is low.
        repeat (3) @(negedge clk);
        rst_n = 1'b1;
        idle(2);

        // ---- Directed: corner cross on all 16 opcodes.
        for (k = 0; k < 16; k = k + 1)
            for (i = 0; i < 5; i = i + 1)
                for (j = 0; j < 5; j = j + 1)
                    drive(1'b1, k[3:0], corner[i], corner[j]);

        // ---- Directed: every shift amount.
        for (k = 5; k <= 7; k = k + 1)
            for (i = 0; i < 5; i = i + 1)
                for (j = 0; j < 16; j = j + 1)
                    drive(1'b1, k[3:0], corner[i], j[15:0]);

        // ---- Reset while every clock gate is closed.
        drive(1'b1, 4'd8, 16'h1234, 16'h5678);
        drive(1'b1, 4'd0, 16'hAAAA, 16'h5555);
        drive(1'b1, 4'd4, 16'hF0F0, 16'h0FF0);
        idle(4);
        @(negedge clk);
        rst_n = 1'b0;
        #2;
        if (dut.u_reg_add.q !== 32'd0 || dut.u_reg_log.q !== 32'd0 ||
            dut.u_reg_mul.q !== 32'd0 || dut.u_reg_out.q !== 36'd0 || valid_o !== 1'b0) begin
            errors = errors + 1;
            $display("RESET MISMATCH: a bank did not clear while gated");
        end
        @(negedge clk);
        rst_n = 1'b1;
        idle(2);

        // ---- W1: idle-heavy, about 10 % valid.
        act_begin;
        n = 0;
        while (n < NOPS) begin
            if (($urandom % 10) == 0) begin
                drive(1'b1, unit_op($urandom % 3), $urandom, $urandom);
                n = n + 1;
            end else
                drive(1'b0, 4'd0, 16'd0, 16'd0);
        end
        idle(4);
        act_report("W1");

        // ---- W2: bursts of 64 operations per unit.
        act_begin;
        unit = 0;
        for (n = 0; n < NOPS; n = n + 1) begin
            if (n != 0 && (n % 64) == 0) unit = (unit + 1) % 3;
            drive(1'b1, unit_op(unit), $urandom, $urandom);
        end
        idle(4);
        act_report("W2");

        // ---- W3: random unit on every cycle.
        act_begin;
        for (n = 0; n < NOPS; n = n + 1)
            drive(1'b1, unit_op($urandom % 3), $urandom, $urandom);
        idle(4);
        act_report("W3");

        $display("RESULT style=%0d errors=%0d checks=%0d", GATE_STYLE, errors, checks);
        if (errors == 0 && checks > 3 * NOPS) $display("PASS tb_alu16 style=%0d", GATE_STYLE);
        else                                  $display("FAIL tb_alu16 style=%0d", GATE_STYLE);
        $finish;
    end

endmodule
