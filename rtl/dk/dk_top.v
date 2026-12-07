// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_top.v -- Donkey Kong (TKG4-13) game logic: main Z80, its bus and memories, the 8257 sprite DMA, the video
// board (tiles, sprites, colour) and the 8035 sound CPU with its bus.  Each leaf's header describes it.
//
// Clock: one clock, clk (24.576 MHz).  dk_hv's 11-bit counter c gives every video enable and the Z80's two clock
// edges (ce_cpu_p / ce_cpu_n, 3.072 MHz).  The 8035 runs from dk_ce_frac (6.000 MHz crystal enable, 125/512).
// Resets: reset is synchronous for the leaves; reset_q (one flop) feeds the two netlists' asynchronous resets and the
// 259 clears, as the wrapper's reset is a combinational decode.
//
// Main bus.  The Z80 owns it except while the 8257 asserts AEN (HRQ -> /BUSRQ, /BUSAK -> HLDA).  During DMA the
// address is dma_a, /RD = the 8257 /IOR, /WR = /IOW and /MREQ is low; /MEMR and /MEMW reach only the 2N byte latch
// (dk_dma_latch): channel 0 reads work RAM onto the bus and the latch catches it, channel 1 has the latch drive the
// bus while object RAM is written.  dk_addr_dec decodes whichever master is on the bus.
// Read data: ROM, work RAM, object RAM, video RAM, the 8257 registers, the four input bytes or the DMA latch;
// anything else reads 00.
//
// Memories (dk_dpram / dk_dpram2, one-clock registered reads):
//   CPU ROM 16K (5E/5C/5B/5A, 0000-3FFF), work RAM 3K (6000-6BFF; port B = hi-score engine),
//   object RAM 1K (6P/6R; port B address = the 6S/7S/8S mux: the bus address during OBJRQ, else dk_obj_scan's),
//   video RAM 1K (2P/2R; port B address = the 2S/3S/4S mux: the bus address during composite blank (/CMPBLK), else
//   dk_tile's, so a CPU access held by the 7F WAIT in active video never takes the tile fetch; the 2N colour-code
//   PROM sees the same mux), a 1K copy of video RAM for the hi-score engine's reads, sprite list 64 x 9 (7M), line
//   buffer 256 x 6 (2E/2H), tile ROMs 3P/3N, sprite ROMs 7C/7D/7E/7F, colour PROMs 2E (c-2k) / 2F (c-2j), 2N (v-5e),
//   sound ROMs 3H + 3F.
//
// Hi-score port (hs_*): reads and writes work RAM and video RAM by CPU address while the Z80 runs; it never holds the
// CPU and never changes what the video reads.  A block RAM must not see a read and a write of one address on its two
// ports in the same clock (Gowin UG285, DPB note [1]), so for each RAM, per clock:
//   - an engine write to the address port A presents goes through port A (write-through, so a CPU read of that
//     address returns the engine's byte), unless the bus writes it in that clock: then the bus write is the later one
//     and the engine's is dropped for that clock (hiscore.v holds a write for WRITE_HOLD + 2 clocks);
//   - any other engine write goes through port B, at a different address from port A's;
//   - an engine read of the address port A writes in that clock returns port A's data, registered like port B's q.
// Video RAM: the engine writes only in composite blank, where dk_tile does not load and port B's output is unused;
// u_vram_sh takes exactly u_vram's writes on both ports, so it holds the same bytes, and serves the engine's reads
// through its own port B at any time.  A hi-score restore starts at a vblank rise (hiscore.v T4).
// Download image (index 0, byte address dn_addr; anything at or above 0x10000 is ignored):
//   0000-3FFF CPU ROM (the copy at 4000-7FFF is ignored: 4000-4FFF is the empty test socket),
//   8000-87FF 3P (tile plane 1), 9000-97FF 3N (tile plane 0), A000 7C, B000 7D, C000 7E, D000 7F (2K each; the
//   second 2K of each 4K slot is ignored), E000-EFFF sound ROM image (3H program, 3F data), F000 c-2k, F200 c-2j,
//   F400 2N (256 x 4 each, low nibble), F800-FFFF the 3E timing PROM of the Radar Scope board (2K; Donkey Kong images
//   write zero padding there, which only the Radar Scope logic reads).
//
// Latches: 6H (7D00-7D07) Q0-Q2 the walk / jump / stomp triggers, Q3-Q5 to the 8035 (P2.5, T1, T0); on the Radar
// Scope board Q0-Q2 are SOUND0-2 (Q2 is also SOU2 to the background), Q6-Q7 SOUND6-7 to its sound board (snd_q6h_hi).
// 5H (7D80-7D87) Q0 8035 /INT, Q1 DISPLAY (Radar Scope grid), Q2 flip, Q3 sprite bank, Q4 NMI mask, Q5 DMA request,
// Q6-Q7 palette bank.  7C80 (4H LS175, Radar Scope): the grid colour latch AREF, D0-D2.
// Sound outputs: the 8035's P1 and P2, 6H Q0-Q2 (snd_trig) and 2VF (snd_vf2) feed the analog sound section, which
// the wrapper models (dk_snd_chain).
//
// Video out: r / g / b (the colour PROMs' 3-3-2 bits), hblank, vblank are registered at the clk edge after the
// colour PROM data settles (c[1:0] = 3, h odd) and ce_pix marks the clock they change on; pixel X of the 256-pixel
// window is the one sampled at h[9:1] = X + 8.  hsync / vsync are dk_hv's.
//
// Radar Scope (TRS02; rs = 1): the 3E timing-PROM dot generator (dk_rs_radar), the star-enable noise
// (dk_rs_starnz), the blue background and grid enable (dk_rs_amp_rom, dk_rs_bg, dk_rs_grid) and the pixel select
// (dk_rs_mix) give rs_pen, a 10-bit pen (0-255 the colour PROM code, 256 + the blue level, 512 + AREF, 520 a star)
// registered on the same clock as r / g / b; the wrapper converts it (dk_rs_colour_dac).  Those leaves are held in
// reset while rs = 0, and nothing else in this module depends on rs.  RS_HOFS / RS_VDLY: the dot X offset and the
// 128V delay (0 = the sheet's logic; 8 and 6 reproduce MAME's alignment for frame compares).
//
// DK_NO_WAIT (simulation only): the 7F WAIT and write gate are tied off, so the bus timing matches an emulator that
// has no VRAM wait states.
`default_nettype none
module dk_top #(
    parameter [3:0] RS_HOFS = 4'd0,
    parameter [3:0] RS_VDLY = 4'd0
) (
    input  wire        clk,
    input  wire        reset,
    input  wire [16:0] dn_addr,
    input  wire [7:0]  dn_data,
    input  wire        dn_wr,
    input  wire        p1_right,
    input  wire        p1_left,
    input  wire        p1_up,
    input  wire        p1_down,
    input  wire        p1_jump,
    input  wire        p2_right,
    input  wire        p2_left,
    input  wire        p2_up,
    input  wire        p2_down,
    input  wire        p2_jump,
    input  wire        start1,
    input  wire        start2,
    input  wire        coin,
    input  wire        service,
    input  wire [7:0]  dsw,
    input  wire        rs,             // 1 = Radar Scope (TRS02 board)
    input  wire [15:0] hs_addr,        // hi-score engine: CPU address, 6000-6BFF work RAM or 7400-77FF video RAM
    input  wire [7:0]  hs_d,
    input  wire        hs_we,
    output wire [7:0]  hs_q,
    output reg  [2:0]  r,
    output reg  [2:0]  g,
    output reg  [1:0]  b,
    output reg         ce_pix,
    output reg         hblank,
    output reg         vblank,
    output wire        hsync,
    output wire        vsync,
    output wire        vblank_rise,    // dk_hv: start of vertical blank (hi-score engine)
    output wire [7:0]  snd_p1,         // 8035 P1: the DAC code
    output wire [7:0]  snd_p2,         // 8035 P2 (bit 7: DAC decay transistor Q7)
    output wire [2:0]  snd_trig,       // 6H Q2..Q0: stomp, jump, walk
    output wire        snd_vf2,        // 2VF (dk_hv vf[1]): the clock of the stomp noise source (LS164 x3, 3J LS161)
    output wire [1:0]  snd_q6h_hi,     // 6H Q7..Q6: SOUND7, SOUND6 (Radar Scope sound board)
    output wire [9:0]  rs_pen,         // Radar Scope pen (dk_rs_mix), registered with r / g / b
    output wire        in2_rd          // the Z80 is reading IN2 (7D00)
);
    reg reset_q;
    always @(posedge clk) reset_q <= reset;

    // ---------------------------------------------------------------- timing
    wire [9:0] h;
    wire [7:0] v, vf;
    wire       hblank_hv, vblank_hv, cblank_n_hv, v_inc, ce_12m, ce_6m, ce_cpu_p, ce_cpu_n;
    wire [7:0] q5h, q6h;
    wire       flip = q5h[2];
    dk_hv u_hv (
        .clk(clk), .reset(reset), .flip(flip), .h(h), .v(v), .vf(vf), .hblank(hblank_hv), .vblank(vblank_hv),
        .cblank_n(cblank_n_hv), .hsync(hsync), .vsync(vsync), .v_inc(v_inc), .vblank_rise(vblank_rise),
        .ce_12m(ce_12m), .ce_6m(ce_6m), .ce_cpu_p(ce_cpu_p), .ce_cpu_n(ce_cpu_n)
    );

    // ---------------------------------------------------------------- main CPU
    wire [15:0] cpu_a;
    wire [7:0]  cpu_do;
    wire        cpu_m1_n, cpu_mreq_n, cpu_iorq_n, cpu_rd_n, cpu_wr_n, cpu_rfsh_n, cpu_halt_n, cpu_busak_n;
    wire [211:0] cpu_reg;
    wire        wait_n, wr_gate, nmi_n, hrq;
    reg  [7:0]  bus_rdata;
    T80pa u_cpu (
        .RESET_n(~reset_q), .CLK(clk), .CEN_p(ce_cpu_p), .CEN_n(ce_cpu_n), .WAIT_n(wait_n),
        .INT_n(1'b1), .NMI_n(nmi_n), .BUSRQ_n(~hrq), .OUT0(1'b0), .DI(bus_rdata), .R800_mode(1'b0), .DIRSet(1'b0),
        .DIR(212'd0), .M1_n(cpu_m1_n), .MREQ_n(cpu_mreq_n), .IORQ_n(cpu_iorq_n), .RD_n(cpu_rd_n), .WR_n(cpu_wr_n),
        .RFSH_n(cpu_rfsh_n), .HALT_n(cpu_halt_n), .BUSAK_n(cpu_busak_n), .A(cpu_a), .DO(cpu_do), .REG(cpu_reg)
    );

    // ---------------------------------------------------------------- 8257 DMA and the bus master mux
    wire        aen, adstb, memr_n, memw_n, ior_n, iow_n, dma_tc;
    wire [15:0] dma_a;
    wire [1:0]  dack_n;
    wire [7:0]  dma_dout;
    wire [15:0] bus_a     = aen ? dma_a  : cpu_a;
    wire        bus_mreq_n = aen ? 1'b0  : cpu_mreq_n;
    wire        bus_rd_n  = aen ? ior_n  : cpu_rd_n;
    wire        bus_wr_n  = aen ? iow_n  : cpu_wr_n;
    wire        bus_rfsh_n = aen ? 1'b1  : cpu_rfsh_n;
    wire        latch_oe;
    wire [7:0]  latch_q;
    wire [7:0]  bus_wdata = aen ? (latch_oe ? latch_q : 8'h00) : cpu_do;

    wire        rom_cs, test_rom_cs, vid_bus_en, obj_rq, vram_rq, obj_rd, vram_rd, obj_wr, vram_wr, dma_cs;
    wire [2:0]  ram_cs;
    wire        in0_oe, in1_oe, in2_oe, dsw_oe, snd_latch_we, grid_col_we, latch_6h_we, latch_5h_we;
    dk_addr_dec u_dec (
        .a(bus_a), .mreq_n(bus_mreq_n), .rd_n(bus_rd_n), .wr_n(bus_wr_n), .rfsh_n(bus_rfsh_n), .wr_gate(wr_gate),
        .rom_cs(rom_cs), .test_rom_cs(test_rom_cs), .ram_cs(ram_cs), .vid_bus_en(vid_bus_en), .obj_rq(obj_rq),
        .vram_rq(vram_rq), .obj_rd(obj_rd), .vram_rd(vram_rd), .obj_wr(obj_wr), .vram_wr(vram_wr), .dma_cs(dma_cs),
        .in0_oe(in0_oe), .in1_oe(in1_oe), .in2_oe(in2_oe), .dsw_oe(dsw_oe), .snd_latch_we(snd_latch_we),
        .grid_col_we(grid_col_we), .latch_6h_we(latch_6h_we), .latch_5h_we(latch_5h_we)
    );
    assign in2_rd = in2_oe;

    // CPU access to the 8257 registers: one-clock strobes at the end of /WR or /RD, data captured during /WR.
    wire       dma_reg_w = dma_cs & ~aen & ~bus_wr_n;
    wire       dma_reg_r = dma_cs & ~aen & ~bus_rd_n;
    reg        dma_reg_w_q, dma_reg_r_q;
    reg  [7:0] dma_din_q;
    always @(posedge clk) begin
        dma_reg_w_q <= dma_reg_w;
        dma_reg_r_q <= dma_reg_r;
        if (dma_reg_w) dma_din_q <= cpu_do;
    end
    dk_dma8257 u_dma (
        .clk(clk), .reset(reset), .ce(ce_cpu_n), .cs(dma_cs & ~aen), .a(bus_a[3:0]), .din(dma_din_q),
        .cpu_wr(dma_reg_w_q & ~dma_reg_w), .cpu_rd_end(dma_reg_r_q & ~dma_reg_r), .dout(dma_dout),
        .drq({2{q5h[5]}}), .hlda(~cpu_busak_n), .ready(wait_n), .hrq(hrq), .aen(aen), .adstb(adstb), .dma_a(dma_a),
        .dack_n(dack_n), .memr_n(memr_n), .memw_n(memw_n), .ior_n(ior_n), .iow_n(iow_n), .tc(dma_tc)
    );
    dk_dma_latch u_dlatch (
        .clk(clk), .reset(reset), .d(bus_rdata), .dack_n(dack_n), .memr_n(memr_n), .memw_n(memw_n), .q(latch_q),
        .oe(latch_oe)
    );

    // ---------------------------------------------------------------- WAIT, write gate, NMI
    wire wait_n_b, wr_gate_b, vram_busy_n;
    dk_wait_nmi u_wn (
        .clk(clk), .reset(reset), .h(h), .ce_12m(ce_12m), .ce_cpu_p(ce_cpu_p), .ce_cpu_n(ce_cpu_n),
        .vblank(vblank_hv), .vblank_rise(vblank_rise), .vram_rq(vram_rq), .nmi_mask(q5h[4]),
        .vram_busy_n(vram_busy_n), .wait_n(wait_n_b), .wr_gate(wr_gate_b), .nmi_n(nmi_n)
    );
`ifdef DK_NO_WAIT
    assign wait_n  = 1'b1;
    assign wr_gate = 1'b1;
`else
    assign wait_n  = wait_n_b;
    assign wr_gate = wr_gate_b;
`endif

    // ---------------------------------------------------------------- latches 6H, 5H
    dk_latch_259 u_6h (.clk(clk), .clr(reset_q), .we(latch_6h_we), .addr(bus_a[2:0]), .d(bus_wdata[0]), .q(q6h));
    dk_latch_259 u_5h (.clk(clk), .clr(reset_q), .we(latch_5h_we), .addr(bus_a[2:0]), .d(bus_wdata[0]), .q(q5h));
    assign snd_trig   = q6h[2:0];
    assign snd_q6h_hi = q6h[7:6];
    assign snd_vf2    = vf[1];

    // ---------------------------------------------------------------- download decode
    wire dn_lo     = dn_wr & ~dn_addr[16];
    wire we_rom    = dn_lo & (dn_addr[15:14] == 2'b00);
    wire we_3p     = dn_lo & (dn_addr[15:11] == 5'b10000);    // 8000-87FF
    wire we_3n     = dn_lo & (dn_addr[15:11] == 5'b10010);    // 9000-97FF
    wire we_7c     = dn_lo & (dn_addr[15:11] == 5'b10100);    // A000-A7FF
    wire we_7d     = dn_lo & (dn_addr[15:11] == 5'b10110);    // B000-B7FF
    wire we_7e     = dn_lo & (dn_addr[15:11] == 5'b11000);    // C000-C7FF
    wire we_7f     = dn_lo & (dn_addr[15:11] == 5'b11010);    // D000-D7FF
    wire we_snd    = dn_lo & (dn_addr[15:12] == 4'hE);        // E000-EFFF
    wire we_c2k    = dn_lo & (dn_addr[15:8] == 8'hF0);        // F000-F0FF
    wire we_c2j    = dn_lo & (dn_addr[15:8] == 8'hF2);        // F200-F2FF
    wire we_2n     = dn_lo & (dn_addr[15:8] == 8'hF4);        // F400-F4FF
    wire we_tprom  = dn_lo & (dn_addr[15:11] == 5'b11111);    // F800-FFFF

    // ---------------------------------------------------------------- CPU memories
    wire [7:0] rom_q, ram_q, obj_qa, vram_qa;
    wire [7:0] rom_qa_unused;
    dk_dpram #(.AW(14), .DW(8)) u_rom (
        .clk(clk), .we_a(we_rom), .addr_a(dn_addr[13:0]), .d_a(dn_data), .q_a(rom_qa_unused),
        .addr_b(bus_a[13:0]), .q_b(rom_q)
    );
    wire [1:0] ram_bank = ram_cs[2] ? 2'd2 : ram_cs[1] ? 2'd1 : 2'd0;
    wire       hs_ram  = (hs_addr[15:12] == 4'h6) & (hs_addr[11:10] != 2'b11);
    wire       hs_vram = (hs_addr[15:10] == 6'b011101);
    wire [7:0] hs_ram_q, hs_vram_q;
    reg        hs_vram_q_sel;
    always @(posedge clk) hs_vram_q_sel <= hs_vram;
    assign hs_q = hs_vram_q_sel ? hs_vram_q : hs_ram_q;

    // work RAM: port A = bus, port B = hi-score engine (header: hi-score port)
    wire [11:0] ram_addr_a = {ram_bank, bus_a[9:0]};
    wire        ram_bus_we = (|ram_cs) & ~bus_wr_n;
    wire        ram_hs_we  = hs_we & hs_ram;
    wire        ram_hs_eq  = (ram_addr_a == hs_addr[11:0]);
    wire        ram_hs_a   = ram_hs_we & ram_hs_eq & ~ram_bus_we;
    wire        ram_hs_b   = ram_hs_we & ~ram_hs_eq;
    wire        ram_we_a   = ram_bus_we | ram_hs_a;
    wire [7:0]  ram_d_a    = ram_hs_a ? hs_d : bus_wdata;
    wire [7:0]  ram_q_b;
    reg         ram_fwd;
    reg  [7:0]  ram_fwd_d;
    always @(posedge clk) begin
        ram_fwd   <= ram_we_a & ram_hs_eq;
        ram_fwd_d <= ram_d_a;
    end
    dk_dpram2 #(.AW(12), .DW(8)) u_ram (
        .clk(clk), .we_a(ram_we_a), .addr_a(ram_addr_a), .d_a(ram_d_a), .q_a(ram_q),
        .we_b(ram_hs_b), .addr_b(hs_addr[11:0]), .d_b(hs_d), .q_b(ram_q_b)
    );
    assign hs_ram_q = ram_fwd ? ram_fwd_d : ram_q_b;

    // object RAM: port A = bus, port B = video through the 6S/7S/8S mux
    wire [9:0] objram_addr;
    wire [7:0] objram_q;
    dk_dpram #(.AW(10), .DW(8)) u_objram (
        .clk(clk), .we_a(obj_wr), .addr_a(bus_a[9:0]), .d_a(bus_wdata), .q_a(obj_qa),
        .addr_b(obj_rq ? bus_a[9:0] : objram_addr), .q_b(objram_q)
    );

    // video RAM: port A = bus, port B = video through the 2S/3S/4S mux.  Select = /CMPBLK (dk_hv cblank_n): the video
    // counters own the address in active video, the bus in horizontal and vertical blank, where the 7F WAIT puts every
    // CPU access (VRAM is free only in h 258..377 and in vblank).  The same select blocks dk_tile's 299 loads in blank.
    // The hi-score engine's writes take port B (or port A) in blank only; u_vram_sh is the engine's read copy.
    wire       vram_cpu = ~cblank_n_hv;
    wire [9:0] tile_vram_addr;
    wire [7:0] tile_cprom_addr;
    wire [7:0] vram_q;
    wire       vram_hs_we = hs_we & hs_vram & vram_cpu;
    wire       vram_hs_eq = (bus_a[9:0] == hs_addr[9:0]);
    wire       vram_hs_a  = vram_hs_we & vram_hs_eq & ~vram_wr;
    wire       vram_hs_b  = vram_hs_we & ~vram_hs_eq;
    wire       vram_we_a  = vram_wr | vram_hs_a;
    wire [7:0] vram_d_a   = vram_hs_a ? hs_d : bus_wdata;
    dk_dpram2 #(.AW(10), .DW(8)) u_vram (
        .clk(clk), .we_a(vram_we_a), .addr_a(bus_a[9:0]), .d_a(vram_d_a), .q_a(vram_qa),
        .we_b(vram_hs_b), .addr_b(vram_cpu ? (vram_hs_b ? hs_addr[9:0] : bus_a[9:0]) : tile_vram_addr), .d_b(hs_d),
        .q_b(vram_q)
    );
    wire [7:0] vram_sh_q, vram_sh_qa;
    reg        vram_fwd;
    reg  [7:0] vram_fwd_d;
    always @(posedge clk) begin
        vram_fwd   <= vram_we_a & vram_hs_eq;
        vram_fwd_d <= vram_d_a;
    end
    dk_dpram2 #(.AW(10), .DW(8)) u_vram_sh (
        .clk(clk), .we_a(vram_we_a), .addr_a(bus_a[9:0]), .d_a(vram_d_a), .q_a(vram_sh_qa),
        .we_b(vram_hs_b), .addr_b(hs_addr[9:0]), .d_b(hs_d), .q_b(vram_sh_q)
    );
    assign hs_vram_q = vram_fwd ? vram_fwd_d : vram_sh_q;

    // ---------------------------------------------------------------- inputs and read data
    wire [7:0] in0, in1, in2, dsw0;
    wire       in2_b6;
    dk_inputs u_in (
        .p1_right(p1_right), .p1_left(p1_left), .p1_up(p1_up), .p1_down(p1_down), .p1_jump(p1_jump),
        .p2_right(p2_right), .p2_left(p2_left), .p2_up(p2_up), .p2_down(p2_down), .p2_jump(p2_jump),
        .start1(start1), .start2(start2), .coin(coin), .service(service), .in2_b6(in2_b6), .dsw(dsw),
        .in0(in0), .in1(in1), .in2(in2), .dsw0(dsw0)
    );
    always @* begin
        if (rom_cs & ~bus_rd_n)                  bus_rdata = rom_q;
        else if ((|ram_cs) & ~bus_rd_n)          bus_rdata = ram_q;
        else if (obj_rd)                         bus_rdata = obj_qa;
        else if (vram_rd)                        bus_rdata = vram_qa;
        else if (dma_cs & ~aen & ~bus_rd_n)      bus_rdata = dma_dout;
        else if (in0_oe)                         bus_rdata = in0;
        else if (in1_oe)                         bus_rdata = in1;
        else if (in2_oe)                         bus_rdata = in2;
        else if (dsw_oe)                         bus_rdata = dsw0;
        else if (latch_oe)                       bus_rdata = latch_q;
        else                                     bus_rdata = 8'h00;
    end

    // ---------------------------------------------------------------- tiles
    wire [10:0] trom_addr;
    wire [7:0]  rom3p_q, rom3n_q, unused_3p_a, unused_3n_a;
    wire [3:0]  cprom_q, unused_2n_a;
    wire [1:0]  tile_pix;
    wire [3:0]  tile_col;
    dk_dpram #(.AW(11), .DW(8)) u_3p (
        .clk(clk), .we_a(we_3p), .addr_a(dn_addr[10:0]), .d_a(dn_data), .q_a(unused_3p_a),
        .addr_b(trom_addr), .q_b(rom3p_q)
    );
    dk_dpram #(.AW(11), .DW(8)) u_3n (
        .clk(clk), .we_a(we_3n), .addr_a(dn_addr[10:0]), .d_a(dn_data), .q_a(unused_3n_a),
        .addr_b(trom_addr), .q_b(rom3n_q)
    );
    dk_dpram #(.AW(8), .DW(4)) u_2n (
        .clk(clk), .we_a(we_2n), .addr_a(dn_addr[7:0]), .d_a(dn_data[3:0]), .q_a(unused_2n_a),
        .addr_b(vram_cpu ? {bus_a[9:7], bus_a[4:0]} : tile_cprom_addr), .q_b(cprom_q)
    );
    dk_tile u_tile (
        .clk(clk), .reset(reset), .h(h), .vf(vf), .flip(flip), .ce_12m(ce_12m), .vram_cpu(vram_cpu),
        .vram_q(vram_q), .cprom_q(cprom_q), .rom3p_q(rom3p_q), .rom3n_q(rom3n_q), .vram_addr(tile_vram_addr),
        .cprom_addr(tile_cprom_addr), .trom_addr(trom_addr), .tile_pix(tile_pix), .tile_col(tile_col)
    );

    // ---------------------------------------------------------------- sprites
    wire       lw_we;
    wire [5:0] lw_addr, lst_raddr;
    wire [8:0] lw_data, lst_q, unused_lst_a;
    dk_obj_scan u_scan (
        .clk(clk), .reset(reset), .h(h), .vf(vf), .flip(flip), .ce_12m(ce_12m), .bank(q5h[3]),
        .objram_q(objram_q), .objram_addr(objram_addr), .lw_we(lw_we), .lw_addr(lw_addr), .lw_data(lw_data)
    );
    dk_dpram #(.AW(6), .DW(9)) u_list (
        .clk(clk), .we_a(lw_we), .addr_a(lw_addr), .d_a(lw_data), .q_a(unused_lst_a),
        .addr_b(lst_raddr), .q_b(lst_q)
    );
    wire [10:0] orom_addr;
    wire        ld_ok;
    wire [7:0]  attr, x_ld;
    dk_obj_fetch u_fetch (
        .clk(clk), .reset(reset), .h(h), .vf(vf), .flip(flip), .ce_12m(ce_12m), .lst_q(lst_q),
        .lst_raddr(lst_raddr), .rom_addr(orom_addr), .ld_ok(ld_ok), .attr(attr), .x_ld(x_ld)
    );
    wire [7:0] rom7c_q, rom7d_q, rom7e_q, rom7f_q, unused_7c_a, unused_7d_a, unused_7e_a, unused_7f_a;
    dk_dpram #(.AW(11), .DW(8)) u_7c (
        .clk(clk), .we_a(we_7c), .addr_a(dn_addr[10:0]), .d_a(dn_data), .q_a(unused_7c_a),
        .addr_b(orom_addr), .q_b(rom7c_q)
    );
    dk_dpram #(.AW(11), .DW(8)) u_7d (
        .clk(clk), .we_a(we_7d), .addr_a(dn_addr[10:0]), .d_a(dn_data), .q_a(unused_7d_a),
        .addr_b(orom_addr), .q_b(rom7d_q)
    );
    dk_dpram #(.AW(11), .DW(8)) u_7e (
        .clk(clk), .we_a(we_7e), .addr_a(dn_addr[10:0]), .d_a(dn_data), .q_a(unused_7e_a),
        .addr_b(orom_addr), .q_b(rom7e_q)
    );
    dk_dpram #(.AW(11), .DW(8)) u_7f (
        .clk(clk), .we_a(we_7f), .addr_a(dn_addr[10:0]), .d_a(dn_data), .q_a(unused_7f_a),
        .addr_b(orom_addr), .q_b(rom7f_q)
    );
    wire [1:0] spx;
    wire [3:0] scol;
    wire       lb_mode, lb_xr, cblank_n_l;
    dk_obj_shift u_shift (
        .clk(clk), .reset(reset), .h(h), .ce_12m(ce_12m), .cblank_n(cblank_n_hv), .flip(flip), .ld_ok(ld_ok),
        .attr(attr), .rom7c_q(rom7c_q), .rom7d_q(rom7d_q), .rom7e_q(rom7e_q), .rom7f_q(rom7f_q), .px(spx),
        .col(scol), .mode(lb_mode), .xr(lb_xr), .cblank_n_l(cblank_n_l)
    );
    wire [7:0] lbuf_addr;
    wire       lbuf_we;
    wire [5:0] lbuf_d, lbuf_q;
    wire [5:0] unused_lbuf_b;
    wire [1:0] obj_pix;
    wire [3:0] obj_col;
    dk_obj_lbuf u_lbuf (
        .clk(clk), .reset(reset), .h(h), .ce_12m(ce_12m), .mode(lb_mode), .xr(lb_xr), .x_ld(x_ld), .px(spx),
        .col(scol), .lbuf_q(lbuf_q), .lbuf_addr(lbuf_addr), .lbuf_we(lbuf_we), .lbuf_d(lbuf_d), .obj_pix(obj_pix),
        .obj_col(obj_col)
    );
    dk_dpram #(.AW(8), .DW(6)) u_lbram (
        .clk(clk), .we_a(lbuf_we), .addr_a(lbuf_addr), .d_a(lbuf_d), .q_a(lbuf_q), .addr_b(8'd0),
        .q_b(unused_lbuf_b)
    );

    // ---------------------------------------------------------------- colour
    wire [7:0] prom_addr;
    wire [3:0] prom_k, prom_j, unused_2k_a, unused_2j_a;
    wire       pen_off, cblank_n_q;
    wire [2:0] col_r, col_g;
    wire [1:0] col_b;
    dk_dpram #(.AW(8), .DW(4)) u_c2k (
        .clk(clk), .we_a(we_c2k), .addr_a(dn_addr[7:0]), .d_a(dn_data[3:0]), .q_a(unused_2k_a),
        .addr_b(prom_addr), .q_b(prom_k)
    );
    dk_dpram #(.AW(8), .DW(4)) u_c2j (
        .clk(clk), .we_a(we_c2j), .addr_a(dn_addr[7:0]), .d_a(dn_data[3:0]), .q_a(unused_2j_a),
        .addr_b(prom_addr), .q_b(prom_j)
    );
    dk_colour u_colour (
        .clk(clk), .reset(reset), .ce_6m(ce_6m), .cblank_n(cblank_n_l), .tile_pix(tile_pix), .tile_col(tile_col),
        .obj_pix(obj_pix), .obj_col(obj_col), .pal_bank({q5h[7], q5h[6]}), .prom_k(prom_k), .prom_j(prom_j),
        .prom_addr(prom_addr), .pen_off(pen_off), .cblank_n_q(cblank_n_q), .r(col_r), .g(col_g), .b(col_b)
    );

    wire out_edge = ~ce_12m & h[0];

    // ---------------------------------------------------------------- Radar Scope video (TRS02)
    // 7C80 grid colour latch (4H LS175, /CLR = reset): loaded at the end of the write, data captured during it
    reg        aref_we_q;
    reg  [2:0] aref_d, aref;
    always @(posedge clk) begin
        aref_we_q <= grid_col_we;
        if (grid_col_we) aref_d <= bus_wdata[2:0];
        if (reset_q) aref <= 3'd0;
        else if (aref_we_q & ~grid_col_we) aref <= aref_d;
    end
    wire        rs_reset = reset | ~rs;
    wire [10:0] tp_addr;
    wire [7:0]  tp_q, unused_tp_a;
    dk_dpram #(.AW(11), .DW(8)) u_tprom (
        .clk(clk), .we_a(we_tprom), .addr_a(dn_addr[10:0]), .d_a(dn_data), .q_a(unused_tp_a),
        .addr_b(tp_addr), .q_b(tp_q)
    );
    wire        rs_radar_n, rs_star_n, rs_noise_g, rs_t30, rs_staren;
    wire [7:0]  rs_lfsr;
    dk_rs_radar #(.HOFS(RS_HOFS), .RFLIP_GATED(1'b1)) u_rsr (
        .clk(clk), .reset(rs_reset), .h(h), .ce_6m(ce_6m), .vblank(vblank_hv), .vblank_rise(vblank_rise),
        .flip(flip), .sou2(q6h[2]), .tp_q(tp_q), .tp_addr(tp_addr), .radar_n(rs_radar_n), .star_n(rs_star_n),
        .noise_g(rs_noise_g), .lfsr(rs_lfsr), .t30(rs_t30)
    );
    dk_rs_starnz u_rsn (.clk(clk), .reset(rs_reset), .staren(rs_staren));
    wire [10:0] rs_a1, rs_a2;
    wire [15:0] rs_q1, rs_q2;
    wire [7:0]  rs_blue;
    wire [27:0] rs_vg2, rs_cv1, rs_cv2, rs_vg1, rs_vg3, rs_vc17, rs_cv3, rs_cv4;
    wire        rs_upd, rs_grid;
    dk_rs_amp_rom u_rsa (.clk(clk), .a1(rs_a1), .a2(rs_a2), .q1(rs_q1), .q2(rs_q2));
    dk_rs_bg #(.V128_DLY(RS_VDLY)) u_rsb (
        .clk(clk), .reset(rs_reset), .line_stb(v_inc), .v128(v[7]), .noise_g(rs_noise_g), .a1(rs_a1), .q1(rs_q1),
        .a2(rs_a2), .q2(rs_q2), .blue_level(rs_blue), .vg2(rs_vg2), .upd(rs_upd), .cv1(rs_cv1), .cv2(rs_cv2),
        .vg1(rs_vg1), .vg3(rs_vg3), .vc17(rs_vc17)
    );
    dk_rs_grid u_rsg (
        .clk(clk), .reset(rs_reset), .upd(rs_upd), .display(q5h[1]), .vg2(rs_vg2), .grid_sig(rs_grid),
        .cv3(rs_cv3), .cv4(rs_cv4)
    );
    dk_rs_mix u_rsm (
        .clk(clk), .reset(rs_reset), .ce(out_edge), .pen_off(pen_off), .code({col_r, col_g, col_b}),
        .radar_n(rs_radar_n), .star_n(rs_star_n), .staren(rs_staren), .grid_sig(rs_grid), .aref(aref),
        .blue_level(rs_blue), .pen(rs_pen)
    );

    // Output register: sampled at c[1:0] = 3 (ce_12m = 0, h odd), two clocks after dk_colour's ce_6m edge, when
    // the PROM data for its registered address has settled.  Pixel X of the window is sampled at h[9:1] = X + 8.
    always @(posedge clk) begin
        ce_pix <= out_edge;
        if (out_edge) begin
            r      <= col_r;
            g      <= col_g;
            b      <= col_b;
            hblank <= (h[9:1] < 9'd8) | (h[9:1] > 9'd263);
            vblank <= vblank_hv;
        end
    end

    // ---------------------------------------------------------------- sound CPU (8035) and its bus
    wire       ce_snd;
    dk_ce_frac u_snd_ce (.clk(clk), .reset(reset), .ce(ce_snd));
    wire       t0, t1, snd_int_n, snd_rd_n, snd_psen_n, snd_wr_n, snd_ale, snd_xtal3;
    wire [7:0] snd_db_o, snd_db_i, snd_p2_i, snd_p1_o, snd_p2_o, dmem_addr, dmem_wdata, dmem_rdata, snd_rom_d;
    wire       dmem_we;
    wire [11:0] snd_rom_a, snd_pmem_a_unused;
    wire       snd_t0_o, snd_t0_dir, snd_db_dir, snd_p2l, snd_p2h, snd_p1_li, snd_prog_n;
    t48_core u_snd (
        .xtal_i(clk), .xtal_en_i(ce_snd), .reset_i(~reset_q), .t0_i(t0), .int_n_i(snd_int_n), .ea_i(1'b1),
        .db_i(snd_db_i), .t1_i(t1), .p2_i(snd_p2_i), .p1_i(snd_p1_o), .clk_i(clk), .en_clk_i(snd_xtal3),
        .dmem_data_i(dmem_rdata), .pmem_data_i(8'h00), .t0_o(snd_t0_o), .t0_dir_o(snd_t0_dir), .rd_n_o(snd_rd_n),
        .psen_n_o(snd_psen_n), .wr_n_o(snd_wr_n), .ale_o(snd_ale), .db_o(snd_db_o), .db_dir_o(snd_db_dir),
        .p2_o(snd_p2_o), .p2l_low_imp_o(snd_p2l), .p2h_low_imp_o(snd_p2h), .p1_o(snd_p1_o),
        .p1_low_imp_o(snd_p1_li), .prog_n_o(snd_prog_n), .xtal3_o(snd_xtal3), .dmem_addr_o(dmem_addr),
        .dmem_we_o(dmem_we), .dmem_data_o(dmem_wdata), .pmem_addr_o(snd_pmem_a_unused)
    );
    wire [7:0] unused_dmem_b, unused_snd_a;
    dk_dpram #(.AW(8), .DW(8)) u_dmem (
        .clk(clk), .we_a(dmem_we), .addr_a(dmem_addr), .d_a(dmem_wdata), .q_a(dmem_rdata), .addr_b(8'd0),
        .q_b(unused_dmem_b)
    );
    dk_dpram #(.AW(12), .DW(8)) u_snd_rom (
        .clk(clk), .we_a(we_snd), .addr_a(dn_addr[11:0]), .d_a(dn_data), .q_a(unused_snd_a),
        .addr_b(snd_rom_a), .q_b(snd_rom_d)
    );
    // sound command latch 3D: loaded at the end of the Z80's write to 7C00, data captured during the write
    reg       snd_we_q;
    reg [3:0] snd_d_q;
    always @(posedge clk) begin
        snd_we_q <= snd_latch_we;
        if (snd_latch_we) snd_d_q <= cpu_do[3:0];
    end
    wire [3:0] tune;
    wire [7:0] alat;
    dk_snd_bus u_sbus (
        .clk(clk), .reset(reset), .snd_latch_we(snd_we_q & ~snd_latch_we), .cpu_d(snd_d_q), .q6h(q6h[5:3]),
        .q5h0(q5h[0]), .ale(snd_ale), .psen_n(snd_psen_n), .rd_n(snd_rd_n), .db_o(snd_db_o), .p2_o(snd_p2_o),
        .rom_d(snd_rom_d), .rom_a(snd_rom_a), .db_i(snd_db_i), .p2_i(snd_p2_i), .t0(t0), .t1(t1),
        .int_n(snd_int_n), .in2_b6(in2_b6), .tune(tune), .alat(alat)
    );
    assign snd_p1 = snd_p1_o;
    assign snd_p2 = snd_p2_o;

    wire unused_ok = &{1'b0, v[6:0], hblank_hv, test_rom_cs, vid_bus_en, adstb, dma_tc, cpu_m1_n,
                       cpu_iorq_n, cpu_halt_n, cpu_reg, vram_busy_n, rom_qa_unused, unused_3p_a, unused_3n_a,
                       unused_2n_a, unused_lst_a, unused_7c_a, unused_7d_a, unused_7e_a, unused_7f_a, unused_lbuf_b,
                       unused_2k_a, unused_2j_a, cblank_n_q, unused_dmem_b, unused_snd_a, snd_pmem_a_unused,
                       snd_t0_o, snd_t0_dir, snd_wr_n, snd_db_dir, snd_p2l, snd_p2h, snd_p1_li, snd_prog_n, tune,
                       alat, bus_a[15:14], bus_a[12:10], dn_addr[13:12], unused_tp_a, rs_lfsr, rs_t30, rs_cv1,
                       rs_cv2, rs_vg1, rs_vg3, rs_vc17, rs_cv3, rs_cv4, vram_sh_qa};
endmodule
`default_nettype wire
