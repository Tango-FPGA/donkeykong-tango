// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_rs_radar.v -- the Radar Scope radar and star dots: the TRS02-VIDEO 3E timing-PROM dot generator (2E / 1G address counter, 1F / 2F compare, 1E edge detector, 1D decode), the 30 Hz toggle and the 4P LFSR (reference model: tools/dk_rs_radar.py).
`default_nettype none
module dk_rs_radar #(
    parameter [3:0] HOFS        = 4'd0,   // compare offset in pixels (0 = the sheet; 8 = MAME's dot position)
    parameter       RFLIP_GATED = 1'b1    // 1: rflip = QF & SOU2; 0: rflip = QF
) (
    input  wire        clk,
    input  wire        reset,       // synchronous, active high (the game reset: 4P /CLR = RES)
    input  wire [9:0]  h,           // dk_hv
    input  wire        ce_6m,       // dk_hv
    input  wire        vblank,      // dk_hv (VBLK)
    input  wire        vblank_rise, // dk_hv
    input  wire        flip,        // dk_top flip (5H Q2, 7D82)
    input  wire        sou2,        // 6H Q2 (7D02)
    input  wire [7:0]  tp_q,        // timing PROM data
    output wire [10:0] tp_addr,     // timing PROM address {a10, cnt}
    output wire        radar_n,     // 1D RADAR/: 0 for one pixel at a radar dot
    output wire        star_n,      // 1D STAR/: 0 for one pixel at a star dot
    output wire        noise_g,     // QF & SOU2 (3J inputs) for dk_rs_bg
    output wire [7:0]  lfsr,        // bench tap: 4P {QH..QA}
    output wire        t30          // bench tap: the 30 Hz toggle
);

// Internal registers
reg  [9:0] cnt;
reg        q4, q3, q2;
reg        t30_reg;
reg  [7:0] lfsr_reg;

// Dummy usage to avoid unused bit warnings
wire unused_h0 = h[0];

// Combinational signals
wire qf = lfsr_reg[5];
wire rflip = RFLIP_GATED ? (qf & sou2) : qf;
assign tp_addr = {~(flip ^ rflip), cnt};
assign noise_g = qf & sou2;

// pp calculation: (h[9:1] + 384 - HOFS) mod 384
wire [9:0] sum = h[9:1] + 10'd384 - {6'b0, HOFS};
wire [8:0] pp;
assign pp = (sum[9] | sum[8]) ? (sum[8:0] - 9'd384) : sum[8:0];
wire unused_pp0 = pp[0];

wire match;
assign match = (~pp[1]) & (pp[8:2] == tp_q[6:0]);
wire pulse;
assign pulse = q4 & ~q3;
assign radar_n = ~(pulse & ~q2);
assign star_n  = ~(pulse &  q2);

always @(posedge clk) begin
    if (reset) begin
        cnt  <= 10'd0;
        q4   <= 1'b0;
        q3   <= 1'b0;
        q2   <= 1'b0;
        t30_reg <= 1'b0;
        lfsr_reg <= 8'd0;
    end else begin
        // Counter
        if (vblank) begin
            cnt <= 10'd0;
        end else if (ce_6m && match && !q4) begin
            cnt <= cnt + 10'd1;
        end
        // Q registers
        if (ce_6m) begin
            q4 <= match;
            q3 <= q4;
            q2 <= tp_q[7];
        end
        // 30 Hz toggle
        if (vblank_rise) begin
            t30_reg <= ~t30_reg;
        end
        // LFSR update
        if (vblank_rise && !t30_reg) begin
            lfsr_reg <= {lfsr_reg[6:0], ~ (lfsr_reg[6] ^ lfsr_reg[7])};
        end
    end
end

// Connect internal regs to outputs
assign lfsr = lfsr_reg;
assign t30  = t30_reg;

endmodule
`default_nettype wire
