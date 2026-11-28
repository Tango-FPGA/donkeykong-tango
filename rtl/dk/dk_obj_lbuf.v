// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_obj_lbuf.v -- Donkey Kong sprite line buffer control: draw in blank, read and clear in active video.
`default_nettype none
/* verilator lint_off UNUSEDSIGNAL */
module dk_obj_lbuf (
    input  wire       clk,
    input  wire       reset,
    input  wire [9:0] h,
    input  wire       ce_12m,
    input  wire       mode,
    input  wire       xr,
    input  wire [7:0] x_ld,
    input  wire [1:0] px,
    input  wire [3:0] col,
    input  wire [5:0] lbuf_q,
    output wire [7:0] lbuf_addr,
    output wire       lbuf_we,
    output wire [5:0] lbuf_d,
    output wire [1:0] obj_pix,
    output wire [3:0] obj_col
);
    // Edge detection signals
    wire e0 = (~ce_12m) & h[0];
    wire e1 = ce_12m & (~h[0]);
    wire e2 = (~ce_12m) & (~h[0]);
    wire e3 = ce_12m & h[0];
    wire ge = e3 & (h[3:1] == 3'b111);

    // Registers: address counter (la) and 3K latch (oq)
    reg [7:0] la;
    reg [5:0] oq;

    always @(posedge clk) begin
        if (reset) begin
            la <= 8'd0;
            oq <= 6'd0;
        end else if (ge) begin
            // GE edge: counter load or clear or increment depending on h[9] and mode
            if (h[9]) begin
                la <= x_ld;
            end else if (~mode) begin
                la <= 8'd0;
            end else begin
                la <= la + 1;
            end
            // oq holds
        end else if (e3 && !ge) begin
            la <= la + 1;
            // oq holds
        end else if (e1) begin
            if (~mode) begin
                la <= la + 1;
            end
            oq <= lbuf_q;
        end
        // e0, e2: no changes
    end

    // Combinational outputs
    assign lbuf_addr = la ^ {8{xr}};
    assign lbuf_we   = (~mode & ~ce_12m & (px != 2'b00)) | (mode & ~ce_12m & ~h[0]);
    assign lbuf_d    = mode ? 6'd0 : {col, px};
    assign obj_pix   = oq[1:0];
    assign obj_col   = oq[5:2];
endmodule
/* verilator lint_on UNUSEDSIGNAL */
`default_nettype wire
