// -----------------------------------------------------------------------------
// logic_shift16 : bitwise logic and shifts. Shift amount is b[3:0].
// Handles opcodes 2..7 and 12..15; any other opcode gives zero.
// -----------------------------------------------------------------------------
module logic_shift16 (
    input  wire [3:0]  op,
    input  wire [15:0] a,
    input  wire [15:0] b,
    output reg  [15:0] y
);

    localparam OP_AND = 4'd2;
    localparam OP_OR  = 4'd3;
    localparam OP_XOR = 4'd4;
    localparam OP_SLL = 4'd5;
    localparam OP_SRL = 4'd6;
    localparam OP_SRA  = 4'd7;
    localparam OP_NOT  = 4'd12;   // one's complement of a
    localparam OP_NAND = 4'd13;
    localparam OP_NOR  = 4'd14;
    localparam OP_XNOR = 4'd15;

    wire [3:0] shamt = b[3:0];

    always @(*) begin
        case (op)
            OP_AND:  y = a & b;
            OP_OR:   y = a | b;
            OP_XOR:  y = a ^ b;
            OP_SLL:  y = a << shamt;
            OP_SRL:  y = a >> shamt;
            OP_SRA:  y = $signed(a) >>> shamt;
            OP_NOT:  y = ~a;
            OP_NAND: y = ~(a & b);
            OP_NOR:  y = ~(a | b);
            OP_XNOR: y = ~(a ^ b);
            default: y = 16'h0000;
        endcase
    end

endmodule
