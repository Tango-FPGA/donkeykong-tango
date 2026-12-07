// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// donkeykong_clocks.v -- the Donkey Kong core's one clock: clk_sys, 24.576 MHz from the 50 MHz oscillator: a cascade
// of two PLLs at exactly 24.576000 MHz by default, or with DK_CLK_FREE one PLL at +11 ppm (rtl/pll_donkeykong_mod.v has
// the divider search and both settings).  PLL_INIT as every Tango core's clocks: the 138K's PLL does not
// lock reliably without it.  It is the framework's CLK_SYS.  The board's 12.288 / 6.144 MHz rates and the 3.072 MHz
// CPU clock are enables from the H counter (rtl/dk/dk_hv.v), as on the board, where 1H is an H-counter bit; the
// 8035's 6.000 MHz is a fractional enable (rtl/dk/dk_ce_frac.v).
// TANGO_SIM: clk50 is clk_sys (a testbench drives it directly), with a short lock delay.
// Copied from galaxian-tango rtl/galaxian_clocks.v (the same authors).
`default_nettype none
module donkeykong_clocks (
    input  wire clk50,
    output wire clk_sys,
    output wire locked
);
`ifdef TANGO_SIM
    assign clk_sys = clk50;
    reg [3:0] lk = 4'd0;
    always @(posedge clk50) if (!lk[3]) lk <= lk + 4'd1;
    assign locked = lk[3];
`elsif DK_CLK_FREE
    // One PLL at +11 ppm (the cascade below is exact).
    wire pll_lock, pll_rst;
    wire [5:0] icpsel; wire [2:0] lpfres;
    pll_donkeykong_MOD u_pll (.clkout0(clk_sys), .lock(pll_lock), .clkin(clk50),
        .reset(pll_rst), .icpsel(icpsel), .lpfres(lpfres), .lpfcap(2'b00));
    PLL_INIT u_pll_init (.CLKIN(clk50), .I_RST(1'b0), .O_RST(pll_rst),
        .PLLLOCK(pll_lock), .O_LOCK(locked), .ICPSEL(icpsel), .LPFRES(lpfres));
    defparam u_pll_init.CLK_PERIOD = 20;     // 50 MHz clkin
    defparam u_pll_init.MULTI_FAC  = 29;     // = MDIV_SEL (pll_donkeykong_mod.v); inside PLL_INIT's 17..34 band
`else
    // Exact 24.576000 MHz: PLL A 50 -> 48 MHz (50 x 24 / 25, integer), PLL B 48 -> 24.576 MHz (48 x 24 / 46.875),
    // i.e. 50 x 1536 / 3125, with one fractional divider.  Each PLL has its own PLL_INIT on the 50 MHz oscillator; PLL B's calibration starts once
    // PLL A is locked (I_RST) and its lock is the core's.  u_pll is the PLL whose CLKOUT0 is dk_clk (the SDC names it).
    wire       lock_a, pll_lock_a, pll_rst_a, clk_48;
    wire [5:0] icpsel_a; wire [2:0] lpfres_a;
    pll_donkeykong_MOD #(.FCLKIN("50"), .IDIV(1), .MDIV(24), .ODIV0(25), .ODIV0_FRAC(0)) u_plla (
        .clkout0(clk_48), .lock(pll_lock_a), .clkin(clk50),
        .reset(pll_rst_a), .icpsel(icpsel_a), .lpfres(lpfres_a), .lpfcap(2'b00));
    PLL_INIT u_plla_init (.CLKIN(clk50), .I_RST(1'b0), .O_RST(pll_rst_a),
        .PLLLOCK(pll_lock_a), .O_LOCK(lock_a), .ICPSEL(icpsel_a), .LPFRES(lpfres_a));
    defparam u_plla_init.CLK_PERIOD = 20;    // PLL_INIT's own clock: the 50 MHz oscillator
    defparam u_plla_init.MULTI_FAC  = 24;    // = PLL A's MDIV; inside PLL_INIT's 17..34 band
    wire pll_lock, pll_rst;
    wire [5:0] icpsel; wire [2:0] lpfres;
    pll_donkeykong_MOD #(.FCLKIN("48"), .IDIV(1), .MDIV(24), .ODIV0(46), .ODIV0_FRAC(7)) u_pll (
        .clkout0(clk_sys), .lock(pll_lock), .clkin(clk_48),
        .reset(pll_rst), .icpsel(icpsel), .lpfres(lpfres), .lpfcap(2'b00));
    PLL_INIT u_pll_init (.CLKIN(clk50), .I_RST(~lock_a), .O_RST(pll_rst),
        .PLLLOCK(pll_lock), .O_LOCK(locked), .ICPSEL(icpsel), .LPFRES(lpfres));
    defparam u_pll_init.CLK_PERIOD = 20;     // PLL_INIT's own clock: the 50 MHz oscillator
    defparam u_pll_init.MULTI_FAC  = 24;     // = PLL B's MDIV; inside PLL_INIT's 17..34 band
`endif
endmodule
`default_nettype wire
