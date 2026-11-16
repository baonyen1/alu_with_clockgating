// Unit bench for logic_shift16: opcodes 2..7 and 12..15, plus the "other opcode gives zero" rule.
`timescale 1ns/1ps

module tb_logic_shift16;

    reg  [3:0]  op;
    reg  [15:0] a, b;
    wire [15:0] y;

    logic_shift16 dut (.op(op), .a(a), .b(b), .y(y));

    reg [15:0] corner [0:4];
    integer i, j, k, errors;
    reg [15:0] exp_y;

    task check;
        begin
            #1;
            case (op)
                4'd2:    exp_y = a & b;
                4'd3:    exp_y = a | b;
                4'd4:    exp_y = a ^ b;
                4'd5:    exp_y = a << b[3:0];
                4'd6:    exp_y = a >> b[3:0];
                4'd7:    exp_y = $signed(a) >>> b[3:0];
                4'd12:   exp_y = ~a;
                4'd13:   exp_y = ~(a & b);
                4'd14:   exp_y = ~(a | b);
                4'd15:   exp_y = ~(a ^ b);
                default: exp_y = 16'h0000;
            endcase
            if (y !== exp_y) begin
                errors = errors + 1;
                if (errors <= 10)
                    $display("MISMATCH op=%0d a=%h b=%h got=%h exp=%h", op, a, b, y, exp_y);
            end
        end
    endtask

    initial begin
        errors = 0;
        corner[0] = 16'h0000; corner[1] = 16'h0001; corner[2] = 16'h7FFF;
        corner[3] = 16'h8000; corner[4] = 16'hFFFF;

        // Every opcode (including the ones this unit must ignore), all 16 shift amounts.
        for (k = 0; k < 16; k = k + 1)
            for (i = 0; i < 5; i = i + 1)
                for (j = 0; j < 16; j = j + 1) begin
                    op = k; a = corner[i]; b = j; check;
                end

        for (i = 0; i < 20000; i = i + 1) begin
            k = $urandom % 10;
            op = (k < 6) ? (2 + k) : (6 + k);   // 2..7 or 12..15
            a = $random; b = $random; check;
        end

        if (errors == 0) $display("PASS tb_logic_shift16");
        else             $display("FAIL tb_logic_shift16 errors=%0d", errors);
        $finish;
    end

endmodule
