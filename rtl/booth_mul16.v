// -----------------------------------------------------------------------------
// booth_mul16 : signed 16x16 -> 32 radix-4 (modified) Booth multiplier,
//               fully combinational.
//
// The multiplier b is extended with a 0 below bit 0 and read as 8 overlapping
// 3-bit groups {b[2i+1], b[2i], b[2i-1]}. Each group encodes one digit in
// {-2, -1, 0, +1, +2}, so 16 bits need 8 partial products instead of 16.
//
//   group  digit
//   000     0        100    -2
//   001    +1        101    -1
//   010    +1        110    -1
//   011    +2        111     0
//
// Each partial product is the sign-extended multiplicand times its digit,
// shifted left by 2i. The 8 partial products are summed in a balanced tree.
// -----------------------------------------------------------------------------
module booth_mul16 (
    input  wire [15:0] a,   // multiplicand, signed
    input  wire [15:0] b,   // multiplier, signed
    output wire [31:0] p    // product, signed
);

    wire [16:0] b_ext = {b, 1'b0};
    wire [31:0] a_x1  = {{16{a[15]}}, a};
    wire [31:0] a_x2  = {a_x1[30:0], 1'b0};

    wire [31:0] pp [0:7];

    genvar i;
    generate
        for (i = 0; i < 8; i = i + 1) begin : g_pp
            wire [2:0] grp = b_ext[2*i+2 : 2*i];
            reg  [31:0] sel;

            always @(*) begin
                case (grp)
                    3'b001, 3'b010: sel = a_x1;
                    3'b011:         sel = a_x2;
                    3'b100:         sel = ~a_x2 + 32'd1;   // -2a
                    3'b101, 3'b110: sel = ~a_x1 + 32'd1;   // -a
                    default:        sel = 32'd0;           // 000, 111
                endcase
            end

            assign pp[i] = sel << (2*i);
        end
    endgenerate

    wire [31:0] s01 = pp[0] + pp[1];
    wire [31:0] s23 = pp[2] + pp[3];
    wire [31:0] s45 = pp[4] + pp[5];
    wire [31:0] s67 = pp[6] + pp[7];

    assign p = (s01 + s23) + (s45 + s67);

endmodule
