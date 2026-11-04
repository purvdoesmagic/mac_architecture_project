`default_nettype none
`timescale 1ns/1ps

// MAC architecture on the EISLER-V4 (XC7A100T-CSG324), driven over JTAG.
// Uses only board pins verified on hardware (U11, V11), because the full
// EISLER-V4 pinout (clock, 16 switches, 16 LEDs) is not yet documented.
//
//   Clock : STARTUPE2 CFGMCLK (internal ~65 MHz oscillator) / 2, no clock pin needed
//   Inputs: VIO probe_out0 = A[7:0], probe_out1 = B[7:0],
//           probe_out2 = valid (rising edge = one MAC operation), probe_out3 = reset
//   Output: VIO probe_in0 = ACC[15:0] (signed), probe_in1 = overflow flag
//   LEDs  : U11 = overflow flag, V11 = heartbeat (blinks while the design runs)

module mac_vio_top (
    output wire overflow_led,
    output wire heartbeat_led
);

    wire cfgmclk;
    wire clk;

    STARTUPE2 #(
        .PROG_USR("FALSE"),
        .SIM_CCLK_FREQ(0.0)
    ) u_startup (
        .CFGCLK   (),
        .CFGMCLK  (cfgmclk),
        .EOS      (),
        .PREQ     (),
        .CLK      (1'b0),
        .GSR      (1'b0),
        .GTS      (1'b0),
        .KEYCLEARB(1'b1),
        .PACK     (1'b0),
        .USRCCLKO (1'b0),
        .USRCCLKTS(1'b1),   // leave CCLK (config flash clock) untouched
        .USRDONEO (1'b1),
        .USRDONETS(1'b1)    // leave the DONE pin untouched
    );

    // CFGMCLK can be up to ~97.5 MHz; the MAC datapath needs ~11 ns, so divide by 2.
    wire cfgmclk_g;
    reg  clk_div = 1'b0;
    BUFG u_bufg_fast (.I(cfgmclk), .O(cfgmclk_g));
    always @(posedge cfgmclk_g) clk_div <= ~clk_div;
    BUFG u_bufg (.I(clk_div), .O(clk));

    wire [7:0]         a, b;
    wire               valid_level, rst;
    wire signed [15:0] acc_value;
    wire               overflow_status;

    vio_mac u_vio (
        .clk       (clk),
        .probe_in0 (acc_value),
        .probe_in1 (overflow_status),
        .probe_out0(a),
        .probe_out1(b),
        .probe_out2(valid_level),
        .probe_out3(rst)
    );

    // VIO outputs are levels; one MAC operation per 0->1 change of valid.
    reg valid_d = 1'b0;
    always @(posedge clk) valid_d <= valid_level;
    wire valid_pulse = valid_level & ~valid_d;

    mac_top_v2 #(
        .WIDTH(8),
        .ACC_WIDTH(16)
    ) u_mac_top_v2 (
        .clk          (clk),
        .rst          (rst),
        .valid_in     (valid_pulse),
        .a            (a),
        .b            (b),
        .acc_out      (acc_value),
        .overflow_flag(overflow_status)
    );

    reg [25:0] hb = 26'd0;
    always @(posedge clk) hb <= hb + 1'b1;

    assign overflow_led  = overflow_status;
    assign heartbeat_led = hb[24];   // ~1 Hz at 32.5 MHz

endmodule

`default_nettype wire
