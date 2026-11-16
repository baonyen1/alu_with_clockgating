// -----------------------------------------------------------------------------
// logic_shift16 : bitwise logic and shifts. Shift amount is b[3:0].
// Opcodes outside 2..7 give zero.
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
    localparam OP_SRA = 4'd7;

    wire [3:0] shamt = b[3:0];

    always @(*) begin
        case (op)
            OP_AND:  y = a & b;
            OP_OR:   y = a | b;
            OP_XOR:  y = a ^ b;
            OP_SLL:  y = a << shamt;
            OP_SRL:  y = a >> shamt;
            OP_SRA:  y = $signed(a) >>> shamt;
            default: y = 16'h0000;
        endcase
    end

endmodule
