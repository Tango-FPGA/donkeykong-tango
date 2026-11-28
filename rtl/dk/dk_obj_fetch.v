// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_obj_fetch.v -- Donkey Kong sprite list read, row and ROM address in horizontal blank.
`default_nettype none
module dk_obj_fetch (
    input  wire        clk,
    input  wire        reset,
    input  wire [9:0]  h,
    input  wire [7:0]  vf,
    input  wire        flip,
    input  wire        ce_12m,
    input  wire [8:0]  lst_q,
    output wire [5:0]  lst_raddr,
    output wire [10:0] rom_addr,
    output wire        ld_ok,
    output wire [7:0]  attr,
    output wire [7:0]  x_ld
);
    // Internal registers
    reg  [7:0] vfc;
    reg  [7:0] row;
    reg  [7:0] code;
    reg  [7:0] attr_r;
    reg         ended;

    // Wires for combinatorial logic
    wire        pe = (!ce_12m) && h[0];
    wire [7:0]  addc = flip ? 8'hF7 : 8'hF9;

    // Output assignments
    assign lst_raddr = h[7:2];
    assign rom_addr  = {code[6:0], row[3:0] ^ {4{code[7]}}};
    assign ld_ok     = ~ended && (row[7:4] == 4'hF);
    assign attr      = attr_r;
    assign x_ld      = lst_q[7:0] + 8'hF8;

    // Sequential logic
    always @(posedge clk) begin
        if (reset) begin
            vfc    <= 8'd0;
            row    <= 8'd0;
            code   <= 8'd0;
            attr_r <= 8'd0;
            ended  <= 1'b0;
        end else begin
            // Update ended register
            if (h[9] == 1'b0)
                ended <= 1'b0;
            else if (pe && h[9] && h[3:0] == 4'b0011 && lst_q[8] == 1'b0)
                ended <= 1'b1;

            // Update vfc on end of previous line
            if (pe && h == 10'd767)
                vfc <= vf;

            // Row update on Y slot
            if (pe && h[9] && h[3:0] == 4'b0011)
                row <= (lst_q[7:0] + addc + 8'd1 + vfc) & 8'hFF;

            // Code update
            if (pe && h[9] && h[3:0] == 4'b0111)
                code <= lst_q[7:0];

            // Attribute update
            if (pe && h[9] && h[3:0] == 4'b1011)
                attr_r <= lst_q[7:0];
        end
    end
endmodule
`default_nettype wire
