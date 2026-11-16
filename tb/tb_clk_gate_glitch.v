// -----------------------------------------------------------------------------
// tb_clk_gate_glitch
// Drives one enable into three clock gates and counts rising edges on each
// gated clock. The enable changes 1 ns after the rising clock edge, as it does
// when it is launched by a positive-edge flop upstream.
//   STYLE 2 (OR, latch-free)   : must produce exactly the expected edges
//   STYLE 3 (latch + AND)      : must produce exactly the expected edges
//   STYLE 4 (bare AND)         : produces extra edges, shown as "surplus"
// -----------------------------------------------------------------------------
`timescale 1ns/1ps

module tb_clk_gate_glitch;

    reg clk = 1'b0;
    reg en  = 1'b0;
    reg counting = 1'b0;

    wire g_or, g_lat, g_and;

    clk_gate #(.STYLE(2)) u_or  (.clk(clk), .en(en), .test_en(1'b0), .gclk(g_or));
    clk_gate #(.STYLE(3)) u_lat (.clk(clk), .en(en), .test_en(1'b0), .gclk(g_lat));
    clk_gate #(.STYLE(4)) u_and (.clk(clk), .en(en), .test_en(1'b0), .gclk(g_and));

    always #5 clk = ~clk;

    integer exp_cnt = 0;
    integer n_or = 0, n_lat = 0, n_and = 0;
    integer i;

    // Expected: one gated edge for every rising clk edge that sees en == 1.
    // en only changes 1 ns after the edge, so sampling it here is race-free.
    always @(posedge clk)   if (counting && en) exp_cnt = exp_cnt + 1;
    always @(posedge g_or)  if (counting) n_or  = n_or  + 1;
    always @(posedge g_lat) if (counting) n_lat = n_lat + 1;
    always @(posedge g_and) if (counting) n_and = n_and + 1;

`ifdef DUMP
    initial begin
        $dumpfile("glitch.vcd");
        $dumpvars(0, tb_clk_gate_glitch);
    end
`endif

    initial begin
        // Start counting in a low phase, after the gates have settled.
        #12 counting = 1'b1;
        for (i = 0; i < 400; i = i + 1) begin
            @(posedge clk);
            #1 en = $random;
        end
        @(posedge clk);
        #1 en = 1'b0;
        @(negedge clk);
        #1 counting = 1'b0;

        $display("expected=%0d  latch_free(OR)=%0d  latch_based=%0d  bare_AND=%0d (surplus %0d)",
                 exp_cnt, n_or, n_lat, n_and, n_and - exp_cnt);
        if (n_or == exp_cnt && n_lat == exp_cnt && n_and > exp_cnt)
            $display("PASS tb_clk_gate_glitch");
        else
            $display("FAIL tb_clk_gate_glitch");
        $finish;
    end

endmodule
