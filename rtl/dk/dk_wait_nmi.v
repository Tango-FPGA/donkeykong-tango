// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_wait_nmi.v -- main-CPU WAIT, VRAM write gate and NMI (TKG4-13 CPU sheet 5F, 6F, 7F, 8F; VIDEO sheet 2K, 2L).
//
// /VRAMBUSY (VIDEO 2K half 2): /CLR = 256H, CK = 2H rising, D = NAND(64H, 32H, 16H, 8H), /Q via 1J to P2-35.
//   VRAM is free for c = 1032..1511 of each line (h 258..377) and busy for the rest, on every line.
// WAIT (CPU 7F half 1): CK = CLKB (1H rising = Z80 clock rising = ce_cpu_p), D = 5F NOR(/VRAMRQ, /VRAMBUSY),
//   /R = /VBLK. /Q drives Z80 /WAIT and the 8257 READY.
// Write gate (CPU 7F half 2): CK = 6F NOT 1H rising (Z80 clock falling = ce_cpu_n), D = 7F pin 6. Q (WREN) drives
//   2C G1, which gates the OBJ and VRAM write strobes.
// NMI (CPU 8F half 1): D = GND, CK = VBLK rising, /S = 5H Q4 (7D84). Q drives Z80 /NMI: low from the start of
//   vblank until the program writes 0 to 7D84.
// The asynchronous /CLR, /R and /S inputs are modelled as output forcing plus a synchronous load, so the outputs
// change on the same clk edge as the board's.
`default_nettype none
module dk_wait_nmi (
    input  wire       clk,
    input  wire       reset,        // synchronous, active high
    /* verilator lint_off UNUSEDSIGNAL */
    input  wire [9:0] h,            // dk_hv h = c[10:1]: 2H = h[2], 8H..64H = h[4..7], 256H = h[9]; 4H, 128H unused
    /* verilator lint_on UNUSEDSIGNAL */
    input  wire       ce_12m,       // dk_hv ce_12m = ~c[0]
    input  wire       ce_cpu_p,     // Z80 clock rising edge (7F half 1)
    input  wire       ce_cpu_n,     // Z80 clock falling edge (7F half 2)
    input  wire       vblank,       // dk_hv vblank (VBLK, P2-1 inverted)
    input  wire       vblank_rise,  // dk_hv vblank_rise: the clk edge where vblank goes high (8F clock)
    input  wire       vram_rq,      // dk_addr_dec vram_rq (2A-2 Y1), active high
    input  wire       nmi_mask,     // 5H Q4 (7D84), 1 = NMI enabled
    output wire       vram_busy_n,  // P2-35 /VRAMBUSY, 0 = video owns VRAM
    output wire       wait_n,       // Z80 /WAIT and 8257 READY
    output wire       wr_gate,      // 2C G1 (WREN), 1 = OBJ/VRAM write strobes allowed
    output wire       nmi_n         // Z80 /NMI
);
    reg busy_q;     // 2K pin 9 when not cleared
    reg q1;         // 7F half 1 Q (1 = wait) when not cleared
    reg q2;         // 7F half 2 Q
    reg q8;         // 8F half 1 Q when not preset

    // 2H rises on the clk edge whose old c[3:0] = 0111, i.e. h[2:0] = 011 with c[0] = 1.
    wire edge_2h   = (h[2:0] == 3'b011) & ~ce_12m;
    wire h256      = h[9];

    assign vram_busy_n = busy_q & h256;          // /CLR = 256H holds 2K Q at 0
    wire   q1_out      = q1 & ~vblank;           // /R = /VBLK holds 7F-1 Q at 0
    assign wait_n      = ~q1_out;
    assign wr_gate     = q2;
    assign nmi_n       = q8 | ~nmi_mask;         // /S = mask holds 8F Q at 1

    always @(posedge clk) begin
        if (reset) begin
            busy_q <= 1'b0;
            q1     <= 1'b0;
            q2     <= 1'b1;
            q8     <= 1'b1;
        end else begin
            if (~h256)
                busy_q <= 1'b0;
            else if (edge_2h)
                busy_q <= ~&h[7:4];

            if (vblank | vblank_rise)
                q1 <= 1'b0;
            else if (ce_cpu_p)
                q1 <= vram_rq & ~vram_busy_n;

            if (ce_cpu_n)
                q2 <= ~q1_out;

            if (~nmi_mask)
                q8 <= 1'b1;
            else if (vblank_rise)
                q8 <= 1'b0;
        end
    end
endmodule
`default_nettype wire
