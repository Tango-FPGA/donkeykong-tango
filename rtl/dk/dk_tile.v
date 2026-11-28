// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_tile.v -- Donkey Kong tile (background) generator.
`default_nettype none
/* verilator lint_off UNUSEDSIGNAL */
module dk_tile (
    input  wire        clk,
    input  wire        reset,
    input  wire [9:0]  h,
    input  wire [7:0]  vf,
    input  wire        flip,
    input  wire        ce_12m,
    input  wire        vram_cpu,
    input  wire [7:0]  vram_q,
    input  wire [3:0]  cprom_q,
    input  wire [7:0]  rom3p_q,
    input  wire [7:0]  rom3n_q,
    output wire [9:0]  vram_addr,
    output wire [7:0]  cprom_addr,
    output wire [10:0] trom_addr,
    output wire [1:0]  tile_pix,
    output wire [3:0]  tile_col
);
    // Combinational address logic
    wire [4:0] col5;
    assign col5 = h[8:4] ^ {5{flip}};
    assign vram_addr = {vf[7:3], col5};
    assign cprom_addr = {vf[7:5], col5};
    assign trom_addr = {vram_q, vf[2:0]};

    // Shift registers and colour latch
    reg [7:0] sp;
    reg [7:0] sn;
    reg [3:0] col;

    // Tile pixel and colour outputs
    assign tile_pix = flip ? {sp[0], sn[0]} : {sp[7], sn[7]};
    assign tile_col = col;

    // Pixel edge detection
    wire pe = (~ce_12m) & h[0];

    always @(posedge clk) begin
        if (reset) begin
            sp <= 8'd0;
            sn <= 8'd0;
            col <= 4'd0;
        end else if (pe) begin
            if ((h[3:1] == 3'b111) && !vram_cpu) begin
                // Load data into shift registers
                sp <= rom3p_q;
                sn <= rom3n_q;
            end else begin
                // Shift registers
                if (flip == 1'b0) begin
                    sp <= {sp[6:0], 1'b0};
                    sn <= {sn[6:0], 1'b0};
                end else begin
                    sp <= {1'b0, sp[7:1]};
                    sn <= {1'b0, sn[7:1]};
                end
            end
            // Colour latch: loads on every load edge regardless of vram_cpu
            if (h[3:1] == 3'b111) begin
                col <= cprom_q;
            end else begin
                col <= col;
            end
        end
    end

endmodule
/* verilator lint_on UNUSEDSIGNAL */
`default_nettype wire
