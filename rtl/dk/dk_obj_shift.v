// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_obj_shift.v -- Donkey Kong sprite pixel shift registers and the 6K group register.
`default_nettype none
module dk_obj_shift (
    input  wire       clk,
    input  wire       reset,
    input  wire [9:0] h,
    input  wire       ce_12m,
    input  wire       cblank_n,
    input  wire       flip,
    input  wire       ld_ok,
    input  wire [7:0] attr,
    input  wire [7:0] rom7c_q,
    input  wire [7:0] rom7d_q,
    input  wire [7:0] rom7e_q,
    input  wire [7:0] rom7f_q,
    output wire [1:0] px,
    output wire [3:0] col,
    output wire       mode,
    output wire       xr,
    output wire       cblank_n_l
);
    // Internal registers
    reg [15:0] p0, p1;
    reg fx;
    reg [3:0] col_r;
    reg mode_r, xr_r, blk_r;

    // Combinational outputs
    assign px = fx ? {p1[0], p0[0]} : {p1[15], p0[15]};
    assign col = col_r;
    assign mode = mode_r;
    assign xr = xr_r;
    assign cblank_n_l = blk_r;

    // Edge detection
    wire se = ce_12m;
    wire ge = ce_12m && h[0] && (h[3:1] == 3'b111);

    // Sequential logic
    always @(posedge clk) begin
        if (reset) begin
            p0 <= 16'd0;
            p1 <= 16'd0;
            fx <= 1'b0;
            col_r <= 4'd0;
            mode_r <= 1'b0;
            xr_r <= 1'b0;
            blk_r <= 1'b0;
        end else begin
            if (ge) begin
                // Load or shift
                if (h[9] && ld_ok) begin
                    p0 <= {rom7c_q, rom7d_q};
                    p1 <= {rom7e_q, rom7f_q};
                end else begin
                    if (fx) begin
                        p0 <= {1'b0, p0[15:1]};
                        p1 <= {1'b0, p1[15:1]};
                    end else begin
                        p0 <= {p0[14:0], 1'b0};
                        p1 <= {p1[14:0], 1'b0};
                    end
                end
                fx <= attr[7];
                col_r <= attr[3:0];
                mode_r <= ~h[9];
                xr_r <= (~h[9] & flip);
                blk_r <= cblank_n;
            end else if (se) begin
                if (fx) begin
                    p0 <= {1'b0, p0[15:1]};
                    p1 <= {1'b0, p1[15:1]};
                end else begin
                    p0 <= {p0[14:0], 1'b0};
                    p1 <= {p1[14:0], 1'b0};
                end
            end
            // else: hold registers (no assignment)
        end
    end

    // Sink unused bits to silence lint warnings
    wire unused = &{1'b0, h[8:4], attr[6:4]};

endmodule
`default_nettype wire
