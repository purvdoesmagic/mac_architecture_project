`default_nettype none
`timescale 1ns/1ps

// Two-level signed Carry Look-Ahead Adder (CLA).
//   Level 1: the operands are split into 4-bit blocks. Inside a block, every
//            carry is computed directly from the bit generate/propagate terms
//            and the block carry-in (no carry rippling between bits).
//   Level 2: each block produces a group generate G and propagate P; the block
//            carry-ins are computed directly from G/P and c0 by a look-ahead unit.
//
//   g[i] = a[i] & b[i]          p[i] = a[i] ^ b[i]
//   c[i+1] = g[i] | p[i]g[i-1] | p[i]p[i-1]g[i-2] | ... | p[i]...p[0]c0   (expanded)
//   sum[i] = p[i] ^ c[i]
//   overflow (signed) = c[WIDTH] ^ c[WIDTH-1]
//
// WIDTH need not be a multiple of 4: the operands are zero-padded internally,
// which does not affect any carry at or below bit position WIDTH.

module adder_cla
#(
    parameter WIDTH = 8
)
(
    input wire signed [WIDTH-1:0] a,
    input wire signed [WIDTH-1:0] b,

    output wire signed [WIDTH-1:0] sum,
    output wire                    overflow
);

    localparam NB = (WIDTH + 3) / 4;   // number of 4-bit blocks
    localparam W  = 4 * NB;            // padded width

    // Look-ahead carry out of position k of a generate/propagate chain with carry-in cin,
    // as the fully expanded sum of products (each carry is computed independently).
    function lookahead;
        input [63:0]  gen;
        input [63:0]  prop;
        input         cin;
        input integer k;
        integer m, n;
        reg term, c;
        begin
            c = 1'b0;
            for (m = -1; m <= k; m = m + 1) begin
                term = (m < 0) ? cin : gen[m];
                for (n = m + 1; n <= k; n = n + 1)
                    term = term & prop[n];
                c = c | term;
            end
            lookahead = c;
        end
    endfunction

    // Zero-padded operands (one extra zero is generated and trimmed so the
    // replication count is never 0 when WIDTH is already a multiple of 4).
    wire [W-1:0] ap = {{(W-WIDTH+1){1'b0}}, a};
    wire [W-1:0] bp = {{(W-WIDTH+1){1'b0}}, b};

    wire [W-1:0]  g = ap & bp;
    wire [W-1:0]  p = ap ^ bp;
    wire [W:0]    c;               // c[i] = carry into bit i
    wire [NB-1:0] G, P;            // block group generate / propagate
    wire [NB:0]   C;               // block carry-ins (C[k] = c[4k])

    assign C[0] = 1'b0;

    genvar k, i;
    generate
        for (k = 0; k < NB; k = k + 1) begin : block
            wire [3:0] gb = g[4*k +: 4];
            wire [3:0] pb = p[4*k +: 4];

            // Level 1: group generate/propagate of this block
            assign G[k] = gb[3] | (pb[3] & gb[2]) | (pb[3] & pb[2] & gb[1]) | (pb[3] & pb[2] & pb[1] & gb[0]);
            assign P[k] = &pb;

            // Level 2: block carry-in computed directly from the lower blocks' G/P
            if (k > 0) begin : lau
                assign C[k] = lookahead(G[k-1:0], P[k-1:0], C[0], k - 1);
            end

            // Bit carries inside the block, computed directly from the block carry-in
            assign c[4*k] = C[k];
            for (i = 1; i < 4; i = i + 1) begin : bitc
                assign c[4*k + i] = lookahead(gb, pb, C[k], i - 1);
            end
        end
    endgenerate

    assign C[NB] = lookahead(G, P, C[0], NB - 1);
    assign c[W]  = C[NB];

    assign sum      = p[WIDTH-1:0] ^ c[WIDTH-1:0];
    assign overflow = c[WIDTH] ^ c[WIDTH-1];

endmodule

`default_nettype wire
