// Unit bench for booth_mul16: signed 16x16 against the behavioural product.
`timescale 1ns/1ps

module tb_booth_mul16;

    reg  [15:0] a, b;
    wire [31:0] p;

    booth_mul16 dut (.a(a), .b(b), .p(p));

    reg [15:0] corner [0:4];
    integer i, j, errors;
    reg signed [31:0] exp_p;

    task check;
        begin
            #1;
            exp_p = $signed(a) * $signed(b);
            if (p !== exp_p) begin
                errors = errors + 1;
                if (errors <= 10)
                    $display("MISMATCH a=%h b=%h got=%h exp=%h", a, b, p, exp_p);
            end
        end
    endtask

    initial begin
        errors = 0;
        corner[0] = 16'h0000; corner[1] = 16'h0001; corner[2] = 16'h7FFF;
        corner[3] = 16'h8000; corner[4] = 16'hFFFF;

        // Named corner products from the plan's Review Focus.
        a = 16'h8000; b = 16'h8000; check;
        a = 16'h8000; b = 16'hFFFF; check;
        a = 16'h7FFF; b = 16'h7FFF; check;

        for (i = 0; i < 5; i = i + 1)
            for (j = 0; j < 5; j = j + 1) begin
                a = corner[i]; b = corner[j]; check;
            end

        for (i = 0; i < 50000; i = i + 1) begin
            a = $random; b = $random; check;
        end

        if (errors == 0) $display("PASS tb_booth_mul16");
        else             $display("FAIL tb_booth_mul16 errors=%0d", errors);
        $finish;
    end

endmodule
