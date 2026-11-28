// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_colour.v -- Donkey Kong sprite/tile priority, colour-PROM address register, RGB decode.
`default_nettype none
module dk_colour (
    input  wire       clk,
    input  wire       reset,
    input  wire       ce_6m,
    input  wire       cblank_n,
    input  wire [1:0] tile_pix,
    input  wire [3:0] tile_col,
    input  wire [1:0] obj_pix,
    input  wire [3:0] obj_col,
    input  wire [1:0] pal_bank,
    input  wire [3:0] prom_k,
    input  wire [3:0] prom_j,
    output wire [7:0] prom_addr,
    output wire       pen_off,
    output wire       cblank_n_q,
    output wire [2:0] r,
    output wire [2:0] g,
    output wire [1:0] b
);

    // Internal combinational signals
    wire sel_obj;
    wire [1:0] mux_pix;
    wire [3:0] mux_col;

    // Register storage for outputs
    reg [7:0] prom_addr_q;
    reg       pen_off_q;
    reg       cblank_n_q_q;

    // Drive the output wires from the registers
    assign prom_addr = prom_addr_q;
    assign pen_off   = pen_off_q;
    assign cblank_n_q = cblank_n_q_q;

    // Combinational logic for muxing sprite vs tile
    assign sel_obj = (obj_pix != 2'b00);
    assign mux_pix = sel_obj ? obj_pix : tile_pix;
    assign mux_col = sel_obj ? obj_col : tile_col;

    // Register update logic
    always @(posedge clk) begin
        if (reset) begin
            prom_addr_q <= 8'h00;
            pen_off_q   <= 1'b0;
            cblank_n_q_q <= 1'b0;
        end
        else if (ce_6m) begin
            if (cblank_n) begin
                prom_addr_q <= {pal_bank[1], pal_bank[0], mux_col, mux_pix};
                pen_off_q   <= (mux_pix == 2'b00) ? 1'b1 : 1'b0;
                cblank_n_q_q <= 1'b1;
            end
            else begin
                prom_addr_q <= 8'h00;
                pen_off_q   <= 1'b0;
                cblank_n_q_q <= 1'b0;
            end
        end
    end

    // Internal PROM outputs, masked by pen_off
    wire [3:0] k = pen_off_q ? 4'hF : prom_k;
    wire [3:0] j = pen_off_q ? 4'hF : prom_j;

    // RGB intensity decoding
    assign r = ~{j[3], j[2], j[1]};
    assign g = ~{j[0], k[3], k[2]};
    assign b = ~{k[1], k[0]};

endmodule
`default_nettype wire
