`default_nettype none
`timescale 1ns/1ps

module accumulator_v2
#(
    parameter WIDTH = 8,
    parameter ACC_WIDTH = (2*WIDTH)
)
(
    input wire                         clk,
    input wire                         rst,
    input wire                         valid_in,

    input wire signed [ACC_WIDTH-1:0]  product_in,

    output reg signed [ACC_WIDTH-1:0] acc_out,
    output reg                        overflow_flag
);

    wire signed [ACC_WIDTH-1:0] next_acc;
    wire                        overflow_detected;

    // CLA Adder
    adder_cla
    #(
        .WIDTH(ACC_WIDTH)
    )
    u_adder_cla
    (
        .a(acc_out),
        .b(product_in),
        .sum(next_acc),
        .overflow(overflow_detected)
    );

    // Sequential accumulator logic
    always @(posedge clk) begin

        if (rst) begin

            acc_out       <= {ACC_WIDTH{1'b0}};
            overflow_flag <= 1'b0;

        end

        else if (overflow_flag) begin

            // Hold accumulator after overflow
            acc_out       <= acc_out;
            overflow_flag <= overflow_flag;

        end

        else if (valid_in) begin

            if (overflow_detected) begin

                // Detect overflow and freeze accumulator
                acc_out       <= acc_out;
                overflow_flag <= 1'b1;

            end

            else begin

                // Accumulate valid product
                acc_out       <= next_acc;
                overflow_flag <= 1'b0;

            end

        end

        else begin

            // Hold accumulator when input is invalid
            acc_out       <= acc_out;
            overflow_flag <= overflow_flag;

        end

    end

endmodule

`default_nettype wire