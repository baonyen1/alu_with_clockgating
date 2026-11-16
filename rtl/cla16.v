// -----------------------------------------------------------------------------
// cla16 : 16-bit two-level carry-lookahead adder.
//
// Four 4-bit CLA blocks produce block generate (gg) and block propagate (pg).
// A second-level lookahead computes the carry into each block directly from
// gg/pg and cin, so no carry ripples from block to block.
//
// ovf is signed overflow: carry into bit 15 XOR carry out of bit 15.
// -----------------------------------------------------------------------------
module cla4 (
    input  wire [3:0] a,
    input  wire [3:0] b,
    input  wire       cin,
    output wire [3:0] sum,
    output wire       pg,     // block propagate
    output wire       gg,     // block generate
    output wire       c_msb   // carry into bit 3
);

    wire [3:0] g = a & b;
    wire [3:0] p = a ^ b;

    wire c1 = g[0] | (p[0] & cin);
    wire c2 = g[1] | (p[1] & g[0]) | (p[1] & p[0] & cin);
    wire c3 = g[2] | (p[2] & g[1]) | (p[2] & p[1] & g[0]) | (p[2] & p[1] & p[0] & cin);

    assign sum   = p ^ {c3, c2, c1, cin};
    assign pg    = &p;
    assign gg    = g[3] | (p[3] & g[2]) | (p[3] & p[2] & g[1]) | (p[3] & p[2] & p[1] & g[0]);
    assign c_msb = c3;

endmodule


module cla16 (
    input  wire [15:0] a,
    input  wire [15:0] b,
    input  wire        cin,
    output wire [15:0] sum,
    output wire        cout,
    output wire        ovf
);

    wire [3:0] pg, gg, c_msb;

    // Second-level lookahead: carries into blocks 1..3 and the carry out.
    wire c4  = gg[0] | (pg[0] & cin);
    wire c8  = gg[1] | (pg[1] & gg[0]) | (pg[1] & pg[0] & cin);
    wire c12 = gg[2] | (pg[2] & gg[1]) | (pg[2] & pg[1] & gg[0])
                     | (pg[2] & pg[1] & pg[0] & cin);
    wire c16 = gg[3] | (pg[3] & gg[2]) | (pg[3] & pg[2] & gg[1])
                     | (pg[3] & pg[2] & pg[1] & gg[0])
                     | (pg[3] & pg[2] & pg[1] & pg[0] & cin);

    cla4 u_b0 (.a(a[3:0]),   .b(b[3:0]),   .cin(cin), .sum(sum[3:0]),   .pg(pg[0]), .gg(gg[0]), .c_msb(c_msb[0]));
    cla4 u_b1 (.a(a[7:4]),   .b(b[7:4]),   .cin(c4),  .sum(sum[7:4]),   .pg(pg[1]), .gg(gg[1]), .c_msb(c_msb[1]));
    cla4 u_b2 (.a(a[11:8]),  .b(b[11:8]),  .cin(c8),  .sum(sum[11:8]),  .pg(pg[2]), .gg(gg[2]), .c_msb(c_msb[2]));
    cla4 u_b3 (.a(a[15:12]), .b(b[15:12]), .cin(c12), .sum(sum[15:12]), .pg(pg[3]), .gg(gg[3]), .c_msb(c_msb[3]));

    assign cout = c16;
    assign ovf  = c16 ^ c_msb[3];

endmodule
