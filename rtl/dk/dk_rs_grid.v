// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_rs_grid.v -- the Radar Scope grid enable: DISPLAY through the R56 / R57 / D6 / C41 network and the R58 / R59 / C40 node into two CD4049UB stages (TRS02-CPU sheet; reference model: tools/dk_rs_bg.py).

`default_nettype none

module dk_rs_grid (
    input  wire               clk,
    input  wire               reset,     // synchronous, active high
    input  wire               upd,       // dk_rs_bg upd
    input  wire               display,   // 5H Q1 DISPLAY (7D81)
    input  wire signed [27:0] vg2,       // dk_rs_bg vg2
    output reg                grid_sig,  // 1: grid enabled
    output reg  signed [27:0] cv3,       // bench taps (registers)
    output reg  signed [27:0] cv4
);

    // ---------------------------------------------------------------------
    // Constants
    // ---------------------------------------------------------------------
    localparam signed [27:0] V5   = 28'sd5242880;   // 5 V
    localparam signed [27:0] UTH  = 28'sd3536352;   // 3.37253 V
    localparam [17:0] K32 = 18'd378;    // K32
    localparam [17:0] K31 = 18'd1986;   // K31
    localparam [17:0] K4  = 18'd30210;  // K4
    localparam [17:0] DIVK = 18'd53137; // DIVK

    // ---------------------------------------------------------------------
    // Internal registers
    // ---------------------------------------------------------------------
    reg  [3:0]      cycle;        // 0..10
    reg             active;        // update active
    reg signed [27:0] r_vg2;
    reg              r_display;    // 1-bit capture of display
    reg signed [27:0] cv3_next;     // value of cv3 after G1

    // Multiplier operands (wired) ----------------------------------------
    reg signed [35:0] mul_x;
    reg [17:0]       mul_k;
    reg [5:0]        mul_sh;

    // Multiplier output
    wire signed [35:0] mul_y;

    // ---------------------------------------------------------------------
    // Multiplier instance
    // ---------------------------------------------------------------------
    dk_rs_mulk u_mul (
        .clk(clk),
        .x(mul_x),
        .k(mul_k),
        .sh(mul_sh),
        .y(mul_y)
    );

    // ---------------------------------------------------------------------
    // Intermediate 36-bit sums (wires) ----------------------------------
    wire signed [35:0] cv3p = {{8{cv3[27]}}, cv3} + mul_y;
    wire signed [35:0] cv4p = {{8{cv4[27]}}, cv4} + mul_y;
    wire              grid_sig_w = $signed({{8{r_vg2[27]}}, r_vg2} - cv4p) <= $signed({{8{UTH[27]}}, UTH});

    // Avoid lint unused-signal warnings
    wire unused = &{1'b0, mul_y[35:28], cv3p[35:28], cv4p[35:28]};

    // ---------------------------------------------------------------------
    // Drive multiplier operands combinationally based on active and cycle
    // ---------------------------------------------------------------------
    always @(*) begin
        if (active && cycle==0) begin
            mul_x  = (r_display ? -{{8{cv3[27]}}, cv3} : {{8{V5[27]}}, V5} - {{8{cv3[27]}}, cv3});
            mul_k  = (r_display ? K32 : K31);
            mul_sh = 6'd24;
        end else if (active && cycle==3) begin
            mul_x  = cv3p;
            mul_k  = DIVK;
            mul_sh = 6'd16;
        end else if (active && cycle==6) begin
            mul_x  = {{8{r_vg2[27]}}, r_vg2} - mul_y - {{8{cv4[27]}}, cv4};
            mul_k  = K4;
            mul_sh = 6'd24;
        end else begin
            mul_x  = 36'sd0;
            mul_k  = 18'd0;
            mul_sh = 6'd0;
        end
    end

    // ---------------------------------------------------------------------
    // State machine and register updates
    // ---------------------------------------------------------------------
    always @(posedge clk) begin
        if (reset) begin
            cv3      <= 28'sd0;
            cv4      <= 28'sd0;
            grid_sig <= 1'b0;
            cycle    <= 4'd0;
            active   <= 1'b0;
            r_vg2    <= 28'sd0;
            r_display<= 1'b0;
            cv3_next <= 28'sd0;
        end else begin
            if (upd && !active) begin
                r_vg2     <= vg2;
                r_display <= display;
                cycle     <= 4'd0;
                active    <= 1'b1;
            end else if (active) begin
                case (cycle)
                    4'd3: begin
                        cv3_next <= cv3p[27:0];
                    end
                    4'd9: begin
                        cv4      <= cv4p[27:0];
                        grid_sig <= grid_sig_w;
                        cv3      <= cv3_next;
                        active   <= 1'b0;
                    end
                    default: ;
                endcase
                cycle <= cycle + 1;
            end
        end
    end

endmodule

`default_nettype wire
