`default_nettype none
`timescale 1ns/1ps

// Signed Radix-4 (modified) Booth multiplier.
// The multiplier b is recoded into N = ceil(WIDTH/2) Booth digits in {-2,-1,0,+1,+2},
// each chosen from the bit triplet (b[2j+1], b[2j], b[2j-1]) with b[-1] = 0.
// This halves the number of partial products (4 instead of 8 for WIDTH = 8).
//
//   triplet : 000 001 010 011 100 101 110 111
//   digit   :  0  +1  +1  +2  -2  -1  -1   0
//
// Each partial product (digit x a) is sign-extended to 2*WIDTH bits, shifted
// left by 2j, and the partial products are summed.

module multiplier_booth
#(
    parameter WIDTH = 8
)
(
    input wire signed [WIDTH-1:0] a,
    input wire signed [WIDTH-1:0] b,

    output reg signed [(2*WIDTH)-1:0] product
);

    localparam N = (WIDTH + 1) / 2;              // number of Booth digits

    wire signed [2*N-1:0] b_ext = b;             // sign-extend b to an even width
    wire        [2*N:0]   bx    = {b_ext, 1'b0}; // append b[-1] = 0

    integer                  j;
    reg [2:0]                triplet;
    reg signed [2*WIDTH-1:0] a_ext;
    reg signed [2*WIDTH-1:0] pp;
    reg signed [2*WIDTH-1:0] sum;

    always @(*) begin
        a_ext = a;                               // sign-extended multiplicand
        sum   = {(2*WIDTH){1'b0}};

        for (j = 0; j < N; j = j + 1) begin
            triplet = bx[2*j +: 3];

            // Booth recoding: select 0, +/-a or +/-2a
            case (triplet)
                3'b001, 3'b010: pp =  a_ext;
                3'b011:         pp =  a_ext <<< 1;
                3'b100:         pp = -(a_ext <<< 1);
                3'b101, 3'b110: pp = -a_ext;
                default:        pp = {(2*WIDTH){1'b0}};
            endcase

            sum = sum + (pp <<< (2*j));          // weight of digit j is 4^j
        end

        product = sum;
    end

endmodule

`default_nettype wire
