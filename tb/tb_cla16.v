// Unit bench for cla16: corner cross plus random vectors against a + b + cin.
`timescale 1ns/1ps

module tb_cla16;

    reg  [15:0] a, b;
    reg         cin;
    wire [15:0] sum;
    wire        cout, ovf;

    cla16 dut (.a(a), .b(b), .cin(cin), .sum(sum), .cout(cout), .ovf(ovf));

    reg [15:0] corner [0:4];
    integer i, j, k, errors;
    reg [16:0] exp_sum;
    reg        exp_ovf;

    task check;
        begin
            #1;
            exp_sum = {1'b0, a} + {1'b0, b} + {16'b0, cin};
            exp_ovf = (a[15] == b[15]) && (exp_sum[15] != a[15]);
            if ({cout, sum} !== exp_sum || ovf !== exp_ovf) begin
                errors = errors + 1;
                if (errors <= 10)
                    $display("MISMATCH a=%h b=%h cin=%b got=%b_%h ovf=%b exp=%h ovf=%b",
                             a, b, cin, cout, sum, ovf, exp_sum, exp_ovf);
            end
        end
    endtask

    initial begin
        errors = 0;
        corner[0] = 16'h0000; corner[1] = 16'h0001; corner[2] = 16'h7FFF;
        corner[3] = 16'h8000; corner[4] = 16'hFFFF;

        for (i = 0; i < 5; i = i + 1)
            for (j = 0; j < 5; j = j + 1)
                for (k = 0; k < 2; k = k + 1) begin
                    a = corner[i]; b = corner[j]; cin = k; check;
                end

        for (i = 0; i < 50000; i = i + 1) begin
            a = $random; b = $random; cin = $random; check;
        end

        if (errors == 0) $display("PASS tb_cla16");
        else             $display("FAIL tb_cla16 errors=%0d", errors);
        $finish;
    end

endmodule
