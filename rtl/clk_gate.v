// -----------------------------------------------------------------------------
// clk_gate : one clock-gating cell, style selected by parameter.
//
//   STYLE 0, 1 : bypass (gclk = clk). The register itself uses a D-side enable.
//   STYLE 2    : latch-free.  gclk = clk | ~en
//   STYLE 3    : latch-based. Low-transparent latch on en, then gclk = clk & en_lat
//   STYLE 4    : bare AND.    gclk = clk & en. DEMONSTRATION ONLY, see below.
//
// Why STYLE 2 is an OR and not an AND
//   The enable is launched by positive-edge flops upstream, so it changes just
//   after the rising edge, while clk is HIGH. An OR gate holds gclk high for
//   the whole high phase, so that change cannot reach gclk. The gated clock
//   idles high and the capturing edge is still the rising edge of clk.
//   Timing cost: en must be stable before clk FALLS (a half-cycle path) and
//   must not change while clk is low.
//
// Why STYLE 3 has no such constraint
//   The latch is opaque while clk is high, so en may change at any time in the
//   cycle; it only needs to meet setup to the next rising edge. This is the
//   structure of a library ICG cell.
//
// STYLE 4 passes an enable change during the high phase straight to gclk and
// creates a late extra rising edge. tb_clk_gate_glitch counts those edges.
//
// test_en forces the gate open for scan test.
// -----------------------------------------------------------------------------
module clk_gate #(
    parameter STYLE = 3
) (
    input  wire clk,
    input  wire en,
    input  wire test_en,
    output wire gclk
);

    wire en_i = en | test_en;

    generate
        if (STYLE == 2) begin : g_latch_free
            assign gclk = clk | ~en_i;
        end
        else if (STYLE == 3) begin : g_latch_based
            reg en_lat;
            // Intentional latch: transparent while clk is low.
            always @(clk or en_i) begin
                if (!clk)
                    en_lat <= en_i;
            end
            assign gclk = clk & en_lat;
        end
        else if (STYLE == 4) begin : g_bare_and
            assign gclk = clk & en_i;
        end
        else begin : g_bypass
            assign gclk = clk;
        end
    endgenerate

endmodule
