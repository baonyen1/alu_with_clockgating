// -----------------------------------------------------------------------------
// gated_reg : a register bank with a load enable.
//
//   GATE_STYLE 0, 1 : free-running clock, "if (en) q <= d" (recirculating mux).
//                     The flop clock pins toggle every cycle.
//   GATE_STYLE 2, 3 : the enable drives a clock gate; the flops have no D-side
//                     mux and their clock pins are quiet while en is low.
//
// All styles load d on the same rising edge of clk for the same en, so they are
// cycle-for-cycle equivalent.
//
// Reset is asynchronous: a gated bank receives no clock edges while idle, so a
// synchronous reset could not reach it.
//
// reg_clk is the clock that reaches the flops. The testbench counts its edges.
// -----------------------------------------------------------------------------
module gated_reg #(
    parameter WIDTH      = 16,
    parameter GATE_STYLE = 3
) (
    input  wire             clk,
    input  wire             rst_n,
    input  wire             test_en,
    input  wire             en,
    input  wire [WIDTH-1:0] d,
    output reg  [WIDTH-1:0] q
);

    wire reg_clk;

    clk_gate #(.STYLE(GATE_STYLE)) u_cg (
        .clk     (clk),
        .en      (en),
        .test_en (test_en),
        .gclk    (reg_clk)
    );

    generate
        if (GATE_STYLE == 2 || GATE_STYLE == 3) begin : g_gated
            always @(posedge reg_clk or negedge rst_n) begin
                if (!rst_n)
                    q <= {WIDTH{1'b0}};
                else
                    q <= d;
            end
        end
        else begin : g_enable_ff
            always @(posedge reg_clk or negedge rst_n) begin
                if (!rst_n)
                    q <= {WIDTH{1'b0}};
                else if (en)
                    q <= d;
            end
        end
    endgenerate

endmodule
