// -----------------------------------------------------------------------------
// alu16_top : 16-bit registered ALU with per-unit clock gating.
//
//   Stage 1  operands are captured into the register bank of the selected unit
//            only (add, logic/shift or multiply). The other two banks keep
//            their old contents, so the logic behind them does not switch.
//   Stage 2  the selected unit's result and flags are captured.
//
//   Latency: valid_o is valid_i delayed by 2 cycles.
//
//   GATE_STYLE 0 NONE        every bank loads on every cycle (ungated baseline)
//              1 ENABLE_FF   per-unit enables, recirculating mux, free clock
//              2 LATCH_FREE  per-unit enables drive OR-type clock gates
//              3 LATCH_BASED per-unit enables drive latch + AND clock gates
//
//   Opcodes
//     0 ADD  a + b        4 XOR             8 MUL  signed, 32-bit   12 NOT  ~a
//     1 SUB  a - b        5 SLL a << b[3:0]  9 INC  a + 1            13 NAND
//     2 AND               6 SRL a >> b[3:0] 10 DEC  a - 1            14 NOR
//     3 OR                7 SRA             11 NEG  -a               15 XNOR
//
//   Every arithmetic operation is one pass through the CLA as x + y + cin:
//     ADD a + b + 0     SUB a + ~b + 1     INC a + 0 + 1
//     DEC a + FFFF + 0  NEG ~a + 0 + 1
//
//   Flags {Z, N, C, V}. C and V are the adder's carry out and signed overflow
//   for the five arithmetic operations and 0 otherwise. For SUB, C is therefore
//   "not borrow". Z and N look at 32 bits for MUL and at 16 bits otherwise.
//
//   The 6 control flops (op_q, valid_q, valid_o) are not gated: a clock gate
//   on so few flops costs more than it saves.
// -----------------------------------------------------------------------------
module alu16_top #(
    parameter GATE_STYLE = 3
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        test_en_i,
    input  wire        valid_i,
    input  wire [3:0]  op_i,
    input  wire [15:0] a_i,
    input  wire [15:0] b_i,
    output reg         valid_o,
    output wire [31:0] result_o,
    output wire [3:0]  flags_o
);

    localparam OP_ADD = 4'd0;
    localparam OP_SUB = 4'd1;
    localparam OP_MUL = 4'd8;
    localparam OP_INC = 4'd9;
    localparam OP_DEC = 4'd10;
    localparam OP_NEG = 4'd11;

    // Which unit an opcode belongs to. Everything that is not arithmetic or
    // multiply goes to the logic/shift unit, so all 16 opcodes are used.
    function is_add_op;
        input [3:0] op;
        begin
            is_add_op = (op == OP_ADD) || (op == OP_SUB) || (op == OP_INC) ||
                        (op == OP_DEC) || (op == OP_NEG);
        end
    endfunction

    // ------------------------------------------------------------ unit decode
    wire sel_add_i = is_add_op(op_i);
    wire sel_mul_i = (op_i == OP_MUL);
    wire sel_log_i = ~sel_add_i & ~sel_mul_i;

    wire ungated = (GATE_STYLE == 0);

    wire en_add = ungated | (valid_i & sel_add_i);
    wire en_log = ungated | (valid_i & sel_log_i);
    wire en_mul = ungated | (valid_i & sel_mul_i);

    // ------------------------------------------------------- control pipeline
    reg [3:0] op_q;
    reg       valid_q;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            op_q    <= 4'd0;
            valid_q <= 1'b0;
            valid_o <= 1'b0;
        end else begin
            valid_q <= valid_i;
            valid_o <= valid_q;
            if (valid_i)
                op_q <= op_i;
        end
    end

    wire en_out = ungated | valid_q;

    // ------------------------------------------------- stage 1: operand banks
    wire [15:0] add_a, add_b, log_a, log_b, mul_a, mul_b;

    gated_reg #(.WIDTH(32), .GATE_STYLE(GATE_STYLE)) u_reg_add (
        .clk(clk), .rst_n(rst_n), .test_en(test_en_i), .en(en_add),
        .d({a_i, b_i}), .q({add_a, add_b})
    );

    gated_reg #(.WIDTH(32), .GATE_STYLE(GATE_STYLE)) u_reg_log (
        .clk(clk), .rst_n(rst_n), .test_en(test_en_i), .en(en_log),
        .d({a_i, b_i}), .q({log_a, log_b})
    );

    gated_reg #(.WIDTH(32), .GATE_STYLE(GATE_STYLE)) u_reg_mul (
        .clk(clk), .rst_n(rst_n), .test_en(test_en_i), .en(en_mul),
        .d({a_i, b_i}), .q({mul_a, mul_b})
    );

    // ------------------------------------------------------------------ units
    // Adder operand select: every arithmetic op is x + y + cin.
    reg  [15:0] add_x, add_y;
    reg         add_cin;

    always @(*) begin
        case (op_q)
            OP_SUB:  begin add_x = add_a;  add_y = ~add_b;   add_cin = 1'b1; end
            OP_INC:  begin add_x = add_a;  add_y = 16'h0000; add_cin = 1'b1; end
            OP_DEC:  begin add_x = add_a;  add_y = 16'hFFFF; add_cin = 1'b0; end
            OP_NEG:  begin add_x = ~add_a; add_y = 16'h0000; add_cin = 1'b1; end
            default: begin add_x = add_a;  add_y = add_b;    add_cin = 1'b0; end
        endcase
    end

    wire [15:0] add_sum;
    wire        add_cout, add_ovf;

    cla16 u_cla (
        .a(add_x), .b(add_y), .cin(add_cin),
        .sum(add_sum), .cout(add_cout), .ovf(add_ovf)
    );

    wire [15:0] log_y;
    logic_shift16 u_log (.op(op_q), .a(log_a), .b(log_b), .y(log_y));

    wire [31:0] mul_p;
    booth_mul16 u_mul (.a(mul_a), .b(mul_b), .p(mul_p));

    // ------------------------------------------------------ result mux, flags
    wire sel_add_q = is_add_op(op_q);
    wire sel_mul_q = (op_q == OP_MUL);

    reg [31:0] res_d;
    always @(*) begin
        if (sel_add_q)      res_d = {16'd0, add_sum};
        else if (sel_mul_q) res_d = mul_p;
        else                res_d = {16'd0, log_y};
    end

    wire flag_z = sel_mul_q ? (res_d == 32'd0) : (res_d[15:0] == 16'd0);
    wire flag_n = sel_mul_q ? res_d[31] : res_d[15];
    wire flag_c = sel_add_q & add_cout;
    wire flag_v = sel_add_q & add_ovf;

    // -------------------------------------------------- stage 2: output bank
    gated_reg #(.WIDTH(36), .GATE_STYLE(GATE_STYLE)) u_reg_out (
        .clk(clk), .rst_n(rst_n), .test_en(test_en_i), .en(en_out),
        .d({flag_z, flag_n, flag_c, flag_v, res_d}),
        .q({flags_o, result_o})
    );

endmodule
