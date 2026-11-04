`timescale 1ns/1ps

module tb_mac_top_v2;

    parameter WIDTH = 8;
    parameter ACC_WIDTH = 16;

    reg clk;
    reg rst;
    reg valid_in;

    reg signed [WIDTH-1:0] a;
    reg signed [WIDTH-1:0] b;

    wire signed [ACC_WIDTH-1:0] acc_out;
    wire overflow_flag;

    // Instantiate MAC
    mac_top_v2
    #(
        .WIDTH(WIDTH),
        .ACC_WIDTH(ACC_WIDTH)
    )
    uut
    (
        .clk(clk),
        .rst(rst),
        .valid_in(valid_in),
        .a(a),
        .b(b),
        .acc_out(acc_out),
        .overflow_flag(overflow_flag)
    );

    // Clock generation: 10 ns period
    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    // Test sequence
    initial begin

        rst = 1;
        valid_in = 0;
        a = 0;
        b = 0;

        // Reset
        #20;
        rst = 0;

        // Test 1: 5 * 3 = 15
        @(negedge clk);
        a = 5;
        b = 3;
        valid_in = 1;

        @(negedge clk);
        valid_in = 0;

        // Test 2: 2 * 4 = 8
        @(negedge clk);
        a = 2;
        b = 4;
        valid_in = 1;

        @(negedge clk);
        valid_in = 0;

        // Test 3: -5 * 2 = -10
        @(negedge clk);
        a = -5;
        b = 2;
        valid_in = 1;

        @(negedge clk);
        valid_in = 0;

        // Wait for results
        #20;

        $display("--------------------------------");
        $display("FINAL ACCUMULATOR = %0d", $signed(acc_out));
        $display("OVERFLOW FLAG     = %b", overflow_flag);
        $display("--------------------------------");

        if (acc_out == 16'sd13 && overflow_flag == 0)
            $display("TEST PASSED");
        else
            $display("TEST FAILED");

        #20;
        $finish;

    end

endmodule