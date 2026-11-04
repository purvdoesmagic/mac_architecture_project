`timescale 1ns/1ps

// Self-checking verification of the V2 MAC (Radix-4 Booth + two-level CLA).
//   Part 1: multiplier_booth, all 65,536 signed 8x8 products vs the '*' operator
//   Part 2: multiplier_booth WIDTH=5 (odd width), all 1,024 products
//   Part 3: adder_cla 8-bit, all 65,536 sums + overflow vs a reference
//   Part 4: adder_cla 16-bit, corner cases + 200,000 random sums + overflow
//   Part 5: adder_cla WIDTH=5 (padded block), all 1,024 sums + overflow
//   Part 6: mac_top_v2 directed tests (reset, signed, hold, overflow freeze, sticky flag)
//   Part 7: mac_top_v2 vs a behavioural reference model, 5,000 random cycles
// Prints a summary and "ALL TESTS PASSED" only if every check matches.

module tb_mac_v2_selfcheck;

    integer errors = 0;
    integer checks = 0;
    integer i, j, e0;

    // ---------------- Parts 1-2: multiplier ----------------
    reg  signed [7:0]  ma, mb;
    wire signed [15:0] mp;
    multiplier_booth #(.WIDTH(8)) u_mul8 (.a(ma), .b(mb), .product(mp));

    reg  signed [4:0] m5a, m5b;
    wire signed [9:0] m5p;
    multiplier_booth #(.WIDTH(5)) u_mul5 (.a(m5a), .b(m5b), .product(m5p));

    // ---------------- Parts 3-5: adder ----------------
    reg  signed [7:0]  c8a, c8b;
    wire signed [7:0]  c8s;
    wire               c8o;
    adder_cla #(.WIDTH(8)) u_cla8 (.a(c8a), .b(c8b), .sum(c8s), .overflow(c8o));

    reg  signed [15:0] c16a, c16b;
    wire signed [15:0] c16s;
    wire               c16o;
    adder_cla #(.WIDTH(16)) u_cla16 (.a(c16a), .b(c16b), .sum(c16s), .overflow(c16o));

    reg  signed [4:0] c5a, c5b;
    wire signed [4:0] c5s;
    wire              c5o;
    adder_cla #(.WIDTH(5)) u_cla5 (.a(c5a), .b(c5b), .sum(c5s), .overflow(c5o));

    // ---------------- Parts 6-7: MAC ----------------
    reg                clk = 0, rst = 0, valid_in = 0;
    reg  signed [7:0]  a = 0, b = 0;
    wire signed [15:0] acc_out;
    wire               overflow_flag;
    mac_top_v2 #(.WIDTH(8), .ACC_WIDTH(16)) dut (
        .clk(clk), .rst(rst), .valid_in(valid_in), .a(a), .b(b),
        .acc_out(acc_out), .overflow_flag(overflow_flag));

    always #5 clk = ~clk;   // 100 MHz simulation clock

    // Reference signed add with overflow, for widths up to 16
    task check_add(input integer x, input integer y, input integer w,
                   input integer got_sum, input got_ovf);
        integer full, wrapped, lim;
        reg     exp_ovf;
        begin
            lim     = 1 << (w - 1);
            full    = x + y;
            exp_ovf = (full >= lim) || (full < -lim);
            wrapped = ((full % (1 << w)) + (1 << w)) % (1 << w);
            if (wrapped >= lim) wrapped = wrapped - (1 << w);
            checks = checks + 1;
            if (got_sum != wrapped || got_ovf !== exp_ovf) begin
                errors = errors + 1;
                if (errors <= 10)
                    $display("  FAIL ADD%0d: %0d + %0d -> sum=%0d ovf=%b (expected %0d, %b)",
                             w, x, y, got_sum, got_ovf, wrapped, exp_ovf);
            end
        end
    endtask

    // MAC reference model (same overflow policy as accumulator_v2)
    integer ref_acc = 0;
    reg     ref_ovf = 0;

    task mac_ref_step(input do_rst, input do_valid, input integer x, input integer y);
        integer s;
        begin
            if (do_rst) begin
                ref_acc = 0; ref_ovf = 0;
            end else if (!ref_ovf && do_valid) begin
                s = ref_acc + x * y;
                if (s > 32767 || s < -32768) ref_ovf = 1;   // freeze, set sticky flag
                else                         ref_acc = s;
            end
        end
    endtask

    // Apply one clock cycle of inputs and compare DUT with the reference
    task mac_op(input do_rst, input do_valid, input integer x, input integer y);
        begin
            @(negedge clk);
            rst = do_rst; valid_in = do_valid; a = x; b = y;   // a, b keep the 8-bit signed value
            @(posedge clk);
            mac_ref_step(do_rst, do_valid, a, b);
            #1;
            checks = checks + 1;
            if (acc_out != ref_acc || overflow_flag !== ref_ovf) begin
                errors = errors + 1;
                if (errors <= 10)
                    $display("  FAIL MAC: rst=%b valid=%b a=%0d b=%0d -> acc=%0d ovf=%b (expected %0d, %b)",
                             do_rst, do_valid, a, b, acc_out, overflow_flag, ref_acc, ref_ovf);
            end
        end
    endtask

    task show(input [8*28-1:0] what);
        $display("    %-28s ACC = %6d   OVERFLOW = %b", what, acc_out, overflow_flag);
    endtask

    initial begin
        $display("==============================================================");
        $display(" V2 MAC verification: Radix-4 Booth multiplier + two-level CLA");
        $display("==============================================================");

        // Part 1
        e0 = errors;
        for (i = -128; i < 128; i = i + 1)
            for (j = -128; j < 128; j = j + 1) begin
                ma = i; mb = j; #1;
                checks = checks + 1;
                if (mp != i * j) begin
                    errors = errors + 1;
                    if (errors <= 10) $display("  FAIL MUL8: %0d x %0d = %0d", i, j, mp);
                end
            end
        $display("Part 1  Booth 8x8 exhaustive (65,536)       : %0s", (errors == e0) ? "PASS" : "FAIL");

        // Part 2
        e0 = errors;
        for (i = -16; i < 16; i = i + 1)
            for (j = -16; j < 16; j = j + 1) begin
                m5a = i; m5b = j; #1;
                checks = checks + 1;
                if (m5p != i * j) begin
                    errors = errors + 1;
                    if (errors <= 10) $display("  FAIL MUL5: %0d x %0d = %0d", i, j, m5p);
                end
            end
        $display("Part 2  Booth 5x5 odd width (1,024)         : %0s", (errors == e0) ? "PASS" : "FAIL");

        // Part 3
        e0 = errors;
        for (i = -128; i < 128; i = i + 1)
            for (j = -128; j < 128; j = j + 1) begin
                c8a = i; c8b = j; #1;
                check_add(i, j, 8, c8s, c8o);
            end
        $display("Part 3  CLA 8-bit exhaustive (65,536)       : %0s", (errors == e0) ? "PASS" : "FAIL");

        // Part 4
        e0 = errors;
        c16a = 32767;    c16b = 1;        #1; check_add(c16a, c16b, 16, c16s, c16o);
        c16a = -32768;   c16b = -1;       #1; check_add(c16a, c16b, 16, c16s, c16o);
        c16a = -1;       c16b = 1;        #1; check_add(c16a, c16b, 16, c16s, c16o);
        c16a = 16'h5555; c16b = 16'h2AAB; #1; check_add(c16a, c16b, 16, c16s, c16o);
        c16a = -32768;   c16b = 32767;    #1; check_add(c16a, c16b, 16, c16s, c16o);
        for (i = 0; i < 200000; i = i + 1) begin
            c16a = $random; c16b = $random; #1;
            check_add(c16a, c16b, 16, c16s, c16o);
        end
        $display("Part 4  CLA 16-bit corners + 200,000 random : %0s", (errors == e0) ? "PASS" : "FAIL");

        // Part 5
        e0 = errors;
        for (i = -16; i < 16; i = i + 1)
            for (j = -16; j < 16; j = j + 1) begin
                c5a = i; c5b = j; #1;
                check_add(i, j, 5, c5s, c5o);
            end
        $display("Part 5  CLA 5-bit padded block (1,024)      : %0s", (errors == e0) ? "PASS" : "FAIL");

        // Part 6: directed MAC tests (dumped to VCD for the waveform figure)
        $dumpfile("tb_mac_v2_selfcheck.vcd");
        $dumpvars(0, clk, rst, valid_in, a, b, acc_out, overflow_flag);
        e0 = errors;
        $display("Part 6  MAC directed tests:");
        mac_op(1, 0, 0, 0);       mac_op(0, 0, 0, 0);       show("Reset");
        mac_op(0, 1, 3, 4);       mac_op(0, 0, 3, 4);       show("3 x 4");
        mac_op(0, 1, 3, 4);       mac_op(0, 0, 3, 4);       show("3 x 4 again (accumulate)");
        mac_op(0, 1, -3, 4);      mac_op(0, 0, -3, 4);      show("-3 x 4 (signed)");
        mac_op(0, 0, 9, 9);       mac_op(0, 0, 9, 9);       show("9 x 9 with valid=0 (hold)");
        mac_op(0, 1, -128, -128); mac_op(0, 0, -128, -128); show("-128 x -128");
        mac_op(0, 1, -128, -128); mac_op(0, 0, -128, -128); show("-128 x -128 -> overflow");
        mac_op(0, 1, 1, 1);       mac_op(0, 0, 1, 1);       show("1 x 1 while overflowed");
        mac_op(1, 0, 0, 0);       mac_op(0, 0, 0, 0);       show("Reset after overflow");
        for (i = 0; i < 4; i = i + 1) mac_op(0, 1, -100, 100);
        mac_op(0, 0, 0, 0);                                 show("4 x (-100 x 100)");
        $dumpoff;
        $display("        MAC directed result                 : %0s", (errors == e0) ? "PASS" : "FAIL");

        // Part 7: random MAC sequence vs reference model
        e0 = errors;
        mac_op(1, 0, 0, 0);
        for (i = 0; i < 5000; i = i + 1)
            mac_op(($random % 64) == 0, $random, $random, $random);
        $display("Part 7  MAC vs reference model (5,000 cyc)  : %0s", (errors == e0) ? "PASS" : "FAIL");

        $display("--------------------------------------------------------------");
        $display(" Total checks: %0d    Failures: %0d", checks, errors);
        if (errors == 0) $display(" ALL TESTS PASSED");
        else             $display(" TESTS FAILED");
        $display("==============================================================");
        $finish;
    end

endmodule
