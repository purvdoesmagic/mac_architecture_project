`default_nettype none
`timescale 1ns/1ps

// Board-level wrapper for the EISLER-A7 / Artix-7 XC7A100T.
// Switches: SW[7:0] = operand A, SW[15:8] = operand B
// Buttons:  BTN[0] = reset (active-low), BTN[1] = valid/compute (active-low)
// LEDs:     LED[15:0] = signed accumulator output (two's-complement)
//            OVERFLOW_LED = sticky overflow indication
//
// BTN[1] is synchronized, debounced, and converted into a one-clock pulse.
// This prevents a held button from accumulating the same product every clock.

module mac_eisler_a7_top #(
    parameter integer DEBOUNCE_CYCLES = 1_000_000 // 10 ms at 100 MHz
) (
    input  wire        clk,
    input  wire [15:0] sw,
    input  wire [1:0]  btn,
    output wire [15:0] led,
    output wire        overflow_led
);

    // Reset button synchronizer. Board pushbuttons are active-low.
    (* ASYNC_REG = "TRUE" *) reg rst_meta;
    (* ASYNC_REG = "TRUE" *) reg rst_sync;

    always @(posedge clk) begin
        rst_meta <= btn[0];
        rst_sync <= rst_meta;
    end

    wire rst = ~rst_sync;

    // Valid button synchronizer and debouncer.
    (* ASYNC_REG = "TRUE" *) reg valid_meta;
    (* ASYNC_REG = "TRUE" *) reg valid_sync;

    reg valid_debounced;
    reg valid_debounced_d;
    reg [20:0] debounce_count;

    always @(posedge clk) begin
        valid_meta <= btn[1];
        valid_sync <= valid_meta;
    end

    // A board pushbutton reads 1 when released and 0 when pressed.
    // valid_debounced is therefore 1 while the button is stably pressed.
    always @(posedge clk) begin
        if (rst) begin
            valid_debounced   <= 1'b0;
            valid_debounced_d <= 1'b0;
            debounce_count    <= 21'd0;
        end else begin
            valid_debounced_d <= valid_debounced;

            // Desired pressed state is the inverse of the active-low pin.
            if ((~valid_sync) != valid_debounced) begin
                if (debounce_count < DEBOUNCE_CYCLES[20:0] - 1'b1)
                    debounce_count <= debounce_count + 1'b1;
                else begin
                    valid_debounced <= ~valid_sync;
                    debounce_count  <= 21'd0;
                end
            end else begin
                debounce_count <= 21'd0;
            end
        end
    end

    wire valid_pulse = valid_debounced & ~valid_debounced_d;

    wire signed [15:0] acc_value;
    wire overflow_status;

    mac_top_v2 #(
        .WIDTH(8),
        .ACC_WIDTH(16)
    ) u_mac_top_v2 (
        .clk          (clk),
        .rst          (rst),
        .valid_in     (valid_pulse),
        .a            (sw[7:0]),
        .b            (sw[15:8]),
        .acc_out      (acc_value),
        .overflow_flag(overflow_status)
    );

    assign led          = acc_value;
    assign overflow_led = overflow_status;

endmodule

`default_nettype wire
