`default_nettype none
`timescale 1ns/1ps

// EISLER-V4 pin finder: every general-purpose package pin is an INPUT only
// (electrically safe), read over JTAG through VIO. Clocked by the internal
// CFGMCLK so no board clock pin is needed.
//   probe_in0 state[i] : current synchronized level of pin i
//   probe_in1 act[i]   : pin i changed since the last clear (sticky)
//   probe_in2 fast[i]  : pin i made 255+ transitions in the last ~1 ms window (oscillator)
//   probe_out0 clear   : clears act[]
// Pin index -> package pin map is in pinmap.csv (written by the build script).

module pin_finder_top #(
    parameter integer N = 210
) (
    input wire [N-1:0] p
);

    wire cfgmclk, clk;

    STARTUPE2 #(.PROG_USR("FALSE"), .SIM_CCLK_FREQ(0.0)) u_startup (
        .CFGCLK(), .CFGMCLK(cfgmclk), .EOS(), .PREQ(),
        .CLK(1'b0), .GSR(1'b0), .GTS(1'b0), .KEYCLEARB(1'b1), .PACK(1'b0),
        .USRCCLKO(1'b0), .USRCCLKTS(1'b1), .USRDONEO(1'b1), .USRDONETS(1'b1)
    );
    BUFG u_bufg (.I(cfgmclk), .O(clk));

    (* ASYNC_REG = "TRUE" *) reg [N-1:0] s1, s2;
    reg  [N-1:0] s3, act, fast;
    reg  [15:0]  window = 16'd0;
    wire         clear;

    always @(posedge clk) begin
        s1     <= p;
        s2     <= s1;
        s3     <= s2;
        window <= window + 1'b1;
        act    <= clear ? {N{1'b0}} : (act | (s2 ^ s3));
    end

    genvar i;
    generate for (i = 0; i < N; i = i + 1) begin : g_cnt
        reg [7:0] cnt = 8'd0;
        always @(posedge clk) begin
            if (window == 16'hFFFF) begin
                fast[i] <= (cnt == 8'hFF);
                cnt     <= 8'd0;
            end else if ((s2[i] ^ s3[i]) && cnt != 8'hFF)
                cnt <= cnt + 1'b1;
        end
    end endgenerate

    vio_pins u_vio (
        .clk       (clk),
        .probe_in0 (s2),
        .probe_in1 (act),
        .probe_in2 (fast),
        .probe_out0(clear)
    );

endmodule

`default_nettype wire
