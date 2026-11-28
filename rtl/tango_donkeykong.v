// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// tango_donkeykong.v -- the Tango core wrapper (module tango_core) around dk_top, the Donkey Kong game logic.
// Its parts follow galaxian-tango's wrapper (the same authors); the download decode is rtl/tango/dk_dl_ctrl.v, and the
// sections below describe the rest.
//
// Every wire that crosses sections is declared once, at the top; each "// SECTION n" block drives only the wires its
// comment lists under "Drives".
//
// Build options: TANGO_VIDEO_ASCAL TANGO_VIDEO_DDR3 TANGO_VIDEO_OPTS TANGO_VIDEO_PROC TANGO_VIDEO_ASCAL_MAXW=256
// TANGO_IOCTL_UPLOAD TANGO_VIDEO_ROTATE TANGO_VIDEO_ROTATE_CCW.
//
// Status bits: [0] Reset, [2:1] Audio Boost; [127:118] the framework's.
`default_nettype none
module tango_core (
    `include "tango_core_ports.vh"
);
    // ---- wires that cross sections ------------------------------------------------------------------------------
    wire        clk_sys;            // S1 -> all
    wire        pll_locked;         // S1
    wire        por;                // S1 -> S3, S4: ~pll_locked through two clk_sys flops
    wire        sys_reset;          // S1 -> S4: RESET through two clk_sys flops, OR status[0]

    wire [16:0] dn_addr;            // S3 -> S7
    wire [7:0]  dn_data;            // S3 -> S7
    wire        dn_wr;              // S3 -> S7
    wire [7:0]  mod;                // S3 (the game byte: Radar Scope later; unused by dk_top)
    wire [1:0]  mod_src;            // S3
    wire [7:0]  dsw;                // S3 -> S7
    wire        dsw_seen;           // S3

    wire        game_reset;         // S4 -> S5 (hiscore.v reset), S7 (dk_top reset)
    wire [1:0]  seq_state;          // S4

    wire [15:0] hs_addr;            // S5 -> S7
    wire [7:0]  hs_d;               // S5 -> S7
    wire        hs_we;              // S5 -> S7
    wire [7:0]  hs_q;               // S7 -> S5
    wire        hs_pause;           // S5: hiscore.v pause_cpu (looped back to its own paused input)
    wire        hs_configured;      // S5
    wire        cpu_hold;           // S5 -> S7: = hs_pause

    wire        p1_up, p1_down, p1_left, p1_right, p1_jump;     // S6 -> S7
    wire        p2_up, p2_down, p2_left, p2_right, p2_jump;     // S6 -> S7
    wire        start1, start2, coin, service_pad;               // S6 -> S7 (service_pad: unconnected)

    wire [2:0]  dk_r, dk_g;         // S7 -> S8
    wire [1:0]  dk_b;               // S7 -> S8
    wire        dk_ce_pix;          // S7 -> S8
    wire        dk_hblank;          // S7 -> S8
    wire        dk_vblank;          // S7 -> S5, S8
    wire        dk_hsync;           // S7 -> S8
    wire        dk_vsync;           // S7 -> S8
    wire [7:0]  snd_p1;             // S7 -> S9
    wire [7:0]  snd_p2;             // S7 -> S9 (bit 7)
    wire [2:0]  snd_trig;           // S7 -> S9
    wire        snd_vf2;            // S7 -> S9

    // SECTION 1: clocks and resets
    // Drives: CLK_SYS, clk_sys, pll_locked, por, sys_reset.  Reads: CLK_50M, RESET, status[0].
    donkeykong_clocks u_clocks (.clk50(CLK_50M), .clk_sys(clk_sys), .locked(pll_locked));
    assign CLK_SYS = clk_sys;
    // RESET and pll_locked are asynchronous to clk_sys: each goes through two clk_sys flops, both chains starting at 1.
    reg  [1:0] rst_s = 2'b11;
    reg  [1:0] por_s = 2'b11;
    always @(posedge clk_sys) begin
        rst_s <= {rst_s[0], RESET};
        por_s <= {por_s[0], ~pll_locked};
    end
    assign por       = por_s[1];
    assign sys_reset = rst_s[1] | status[0];

    // SECTION 2: menu
    // Drives: conf_char, status_menumask.  Reads: conf_addr.
    // J1: pad bits 4-7 (dk_pad_map).  Bits 10 and 11 stay unnamed: the firmware opens the in-core menu on them.
    localparam CONF_STR = {
        "DonkeyKong;;",
        "-;",
        `TANGO_VIDEO_CONF,
        "O[2:1],Audio Boost,+15 dB,4x,2x,No;",
        "O[3],Sound Effects,Emulated,Sampled;",
        "-;",
        "T[0],Reset;",
        "R[0],Reset and close OSD;",
        "-;",
        "DIP;",
        "-;",
        "J1,Jump,Start 1P,Start 2P,Coin;",
        "V,",`BUILD_DATE
    };
    tango_conf_rom #(.CONF_STR(CONF_STR)) u_conf (.clk(CLK_PIX), .addr(conf_addr), .q(conf_char));
    assign status_menumask = 16'd0;

    // SECTION 3: downloads
    // Drives: dn_addr, dn_data, dn_wr, mod, mod_src, dsw, dsw_seen, ioctl_wait.
    dk_dl_ctrl u_dl (.clk(clk_sys), .por(por), .ioctl_download(ioctl_download), .ioctl_index(ioctl_index[7:0]),
        .ioctl_wr(ioctl_wr), .ioctl_addr(ioctl_addr), .ioctl_dout(ioctl_dout), .dn_addr(dn_addr),
        .dn_data(dn_data), .dn_wr(dn_wr), .mod(mod), .mod_src(mod_src), .dsw(dsw), .dsw_seen(dsw_seen));
    assign ioctl_wait = 1'b0;   // every byte is taken in one clk_sys clock

    // SECTION 4: reset sequencer
    // Drives: game_reset, seq_state.  Reads: clk_sys, por, sys_reset, ioctl_download, ioctl_index[7:0].
    dk_hs_seq u_seq (.clk(clk_sys), .por(por), .sys_reset(sys_reset), .ioctl_download(ioctl_download),
        .ioctl_index(ioctl_index[7:0]), .reset_out(game_reset), .seq_state(seq_state));

    // SECTION 5: hi-score
    // Drives: hs_addr, hs_d, hs_we, hs_pause, hs_configured, cpu_hold, ioctl_din, ioctl_upload_req (= 0),
    //         ioctl_upload_index (= 0).
    // hiscore.v: table on index 3, dump on index 4, written into the game's RAM after a reset falling edge (game_reset,
    // dk_top's reset); its restore check runs at the start of a vertical blank (dk_vblank).  Its pause request holds
    // the Z80 (dk_top cpu_hold) and is looped back as "paused".  RAM index = the CPU address (16 bits): the table has
    // work-RAM and video-RAM entries.  No save request from the core.
`ifndef TANGO_IOCTL_UPLOAD
    DK_needs_TANGO_IOCTL_UPLOAD u_error ();      // hiscore.v's dump upload needs the upload ports: build option
`endif
    hiscore #(
        .HS_ADDRESSWIDTH(16),
        .CFG_LENGTHWIDTH(2)
    ) u_hiscore (
        .clk(clk_sys),
        .paused(hs_pause),
        .reset(game_reset),
        .vblank(dk_vblank),
        .autosave(1'b0),
        .ioctl_upload(ioctl_upload),
        .ioctl_upload_req(),
        .ioctl_download(ioctl_download),
        .ioctl_wr(ioctl_wr),
        .ioctl_addr(ioctl_addr[24:0]),
        .ioctl_index(ioctl_index[7:0]),
        .OSD_STATUS(OSD_STATUS),
        .data_from_hps(ioctl_dout),
        .data_from_ram(hs_q),
        .ram_address(hs_addr),
        .data_to_hps(ioctl_din),
        .data_to_ram(hs_d),
        .ram_write(hs_we),
        .ram_intent_read(),
        .ram_intent_write(),
        .pause_cpu(hs_pause),
        .configured(hs_configured)
    );
    assign cpu_hold           = hs_pause;
    assign ioctl_upload_req   = 1'b0;
    assign ioctl_upload_index = 8'd0;

    // SECTION 6: pads
    // Drives: p1_*, p2_*, start1, start2, coin, service_pad.  Reads: clk_sys, joystick_0, joystick_1.
    dk_pad_map u_pads (
        .clk(clk_sys), .joystick_0(joystick_0), .joystick_1(joystick_1),
        .p1_up(p1_up), .p1_down(p1_down), .p1_left(p1_left), .p1_right(p1_right), .p1_jump(p1_jump),
        .p2_up(p2_up), .p2_down(p2_down), .p2_left(p2_left), .p2_right(p2_right), .p2_jump(p2_jump),
        .start1(start1), .start2(start2), .coin(coin), .service(service_pad)
    );

    // SECTION 7: the game
    // Drives: dk_r, dk_g, dk_b, dk_ce_pix, dk_hblank, dk_vblank, dk_hsync, dk_vsync, snd_p1, snd_p2, snd_trig,
    //         snd_vf2, hs_q.
    wire dk_vblank_rise_unused, dk_in2_rd_unused;
    dk_top u_game (
        .clk(clk_sys), .reset(game_reset),
        .dn_addr(dn_addr), .dn_data(dn_data), .dn_wr(dn_wr),
        .p1_right(p1_right), .p1_left(p1_left), .p1_up(p1_up), .p1_down(p1_down), .p1_jump(p1_jump),
        .p2_right(p2_right), .p2_left(p2_left), .p2_up(p2_up), .p2_down(p2_down), .p2_jump(p2_jump),
        .start1(start1), .start2(start2), .coin(coin), .service(1'b0), .dsw(dsw),
        .cpu_hold(cpu_hold), .hs_addr(hs_addr), .hs_d(hs_d), .hs_we(hs_we), .hs_q(hs_q),
        .r(dk_r), .g(dk_g), .b(dk_b), .ce_pix(dk_ce_pix), .hblank(dk_hblank), .vblank(dk_vblank),
        .hsync(dk_hsync), .vsync(dk_vsync), .vblank_rise(dk_vblank_rise_unused),
        .snd_p1(snd_p1), .snd_p2(snd_p2), .snd_trig(snd_trig), .snd_vf2(snd_vf2),
        .in2_rd(dk_in2_rd_unused)
    );

    // SECTION 8: video outputs
    // Drives: CLK_VIDEO, CE_PIXEL, VGA_R/G/B, VGA_HS, VGA_VS, VGA_DE, VGA_SL, VIDEO_SCALE, VIDEO_CROP_SIZE,
    //         VIDEO_CROP_OFF, HDMI_FREEZE, VIDEO_ARX, VIDEO_ARY, VIDEO_ROTATE_CCW.
    // CE_PIXEL is dk_top's 6.144 MHz pixel enable, pulsing through the blanking.  Native picture 256 x 224, aspect
    // 8:7 unrotated.  The raster is the board's (MAME's unrotated screen); the cabinet turns the monitor
    // counter-clockwise (MAME ROT270), so the wrapper asks the framework to swap its CW and CCW rotation.
    // RGB levels: dk_colour_dac (generated by tools/gen_dk_colour_dac.py), the board's resistor networks and output
    // stages with MAME's model of what the sheet leaves open; a table on dk_top's registered colour code.
    wire [7:0] dac_r, dac_g, dac_b;
    dk_colour_dac u_dac (.r(dk_r), .g(dk_g), .b(dk_b), .ro(dac_r), .go(dac_g), .bo(dac_b));
    assign CLK_VIDEO = clk_sys;
    assign CE_PIXEL  = dk_ce_pix;
    assign VGA_R     = dac_r;
    assign VGA_G     = dac_g;
    assign VGA_B     = dac_b;
    assign VGA_HS    = dk_hsync;
    assign VGA_VS    = dk_vsync;
    assign VGA_DE    = ~(dk_hblank | dk_vblank);
    assign VGA_SL          = 2'd0;               // TANGO_VIDEO_OPTS owns Scanlines
    assign VIDEO_SCALE     = 3'd0;               // TANGO_VIDEO_OPTS owns Scale
    assign VIDEO_CROP_SIZE = 12'd0;
    assign VIDEO_CROP_OFF  = 5'd0;
    assign HDMI_FREEZE     = 1'b0;
    assign VIDEO_ARX       = 13'd8;              // a ratio (bit 12 clear): 8:7, the unrotated native shape
    assign VIDEO_ARY       = 13'd7;
`ifndef TANGO_VIDEO_ROTATE_CCW
    DK_needs_TANGO_VIDEO_ROTATE_CCW u_error_rot ();  // VIDEO_ROTATE_CCW: build option (and TANGO_VIDEO_ROTATE)
`endif
    assign VIDEO_ROTATE_CCW = 1'b1;

    // SECTION 9: audio
    // Drives: AUDIO_L, AUDIO_R, AUDIO_MIX (= 0, under TANGO_CORE_AUDIO_MIX).  Reads: clk_sys, CLK_PIX, por, snd_p1,
    //         snd_p2[7], snd_trig, snd_vf2, game_reset, ioctl_download, ioctl_index[7:0], ioctl_wr, ioctl_dout,
    //         status[3:1].
    // dk_snd_chain is the CPU sheet's sound section after the 8035: the 8035's DAC path (dk_snd_dac: DAC level, P2.7
    // decay, Sallen-Key low-pass), the walk / jump / stomp circuits on 6H Q0-Q2 with the 2VF noise source, and the
    // resistor mixer with the Q3 amplifier, its two shelves and the 34 Hz output high-pass (dk_snd_mix), at 192 kHz
    // inside and 48 kHz PCM out (signed, no DC).  dk_snd_mix's pcm is 8 / 45 (-15.0 dB) of MAME's output scale.
    // Sound Effects (status[3]): Emulated = the three circuits; Sampled = dk_snd_samp plays the user's three WAV files
    // (rom index 5: walk, jump, stomp) on the same latch bits, and the circuits see their latch bits held at 0 (idle).
    // Sampled needs a valid sample download (samp_valid); without one the circuits stay on.  The samples' 16 KB block
    // RAM is u_samp_ram (write port from dk_snd_samp's parse, read port for its voices).  The samples add to pcm
    // (saturated) before dk_snd_cab, the cabinet tone stage (140 Hz third-order high-pass, high cut above about 1 kHz,
    // +4.0 dB).  dk_snd_lim raises it +9.67 dB with a lookahead peak limiter (64-sample delay, ceiling 5790, smooth
    // gain, no clipping).  Audio Boost: the other arcade cores' order and default (+15 dB, 4x, 2x, No; index 0 =
    // +15 dB), sel = status[2:1].  +15 dB is linear here, lim_y x 45 / 8 (floor) saturated to 16 bits: the limiter
    // already bounds the peaks (|lim_y| <= 5847 by its spec), so the ceiling maps to 32569, just under full scale, with
    // no knee; tg16_aboost's +15 dB curve would bend everything over 5393 by 1/11.  4x, 2x and No go through
    // tg16_aboost and stay under its knees (7400, 14044).
    wire               samp_valid;
    wire signed [15:0] samp_y;
    wire               samp_y_stb;
    wire               samp_we;
    wire        [13:0] samp_waddr;
    wire        [7:0]  samp_wdata;
    wire        [13:0] samp_raddr;
    wire        [7:0]  samp_rdata;
    wire        [2:0]  samp_act;
    wire               samp_err;
    wire               samp_dl = ioctl_download & (ioctl_index[7:0] == 8'd5);
    dk_snd_samp u_samp (.clk(clk_sys), .por(por), .reset(game_reset), .dl(samp_dl), .dl_wr(samp_dl & ioctl_wr),
        .dl_data(ioctl_dout), .trig(snd_trig), .en(status[3]), .valid(samp_valid), .y(samp_y), .y_stb(samp_y_stb),
        .ram_we(samp_we), .ram_waddr(samp_waddr), .ram_wdata(samp_wdata), .ram_raddr(samp_raddr),
        .ram_rdata(samp_rdata), .act(samp_act), .err(samp_err));
    wire [7:0] samp_qa;
    dk_dpram #(.AW(14), .DW(8)) u_samp_ram (.clk(clk_sys), .we_a(samp_we), .addr_a(samp_waddr), .d_a(samp_wdata),
        .q_a(samp_qa), .addr_b(samp_raddr), .q_b(samp_rdata));
    wire        sampled  = status[3] & samp_valid;
    wire [2:0]  emu_trig = sampled ? 3'b000 : snd_trig;
    wire signed [15:0] snd_pcm;
    wire               snd_pcm_stb;
    dk_snd_chain u_snd (.clk(clk_sys), .reset(game_reset), .p1(snd_p1), .p27(snd_p2[7]), .trig(emu_trig),
        .vf2(snd_vf2), .pcm(snd_pcm), .pcm_stb(snd_pcm_stb));
    wire signed [16:0] mix_sum = {snd_pcm[15], snd_pcm} + {samp_y[15], samp_y};
    wire signed [15:0] mix_pcm = (mix_sum > 17'sd32767) ? 16'sh7FFF : (mix_sum < -17'sd32768) ? 16'sh8000
                                 : mix_sum[15:0];
    wire signed [15:0] cab_y;
    wire               cab_stb;
    dk_snd_cab u_cab (.clk(clk_sys), .reset(game_reset), .x(mix_pcm), .x_stb(snd_pcm_stb), .y(cab_y), .y_stb(cab_stb));
    wire signed [15:0] lim_y;
    wire               lim_stb;
    wire        [23:0] lim_env;
    wire        [11:0] lim_hold;
    wire        [15:0] lim_g;
    dk_snd_lim u_lim (.clk(clk_sys), .reset(game_reset), .x(cab_y), .x_stb(cab_stb), .y(lim_y), .y_stb(lim_stb),
        .env(lim_env), .hold(lim_hold), .g(lim_g));
    wire [15:0] aud_boost;
    tg16_aboost u_boost (.clk(clk_sys), .sel(status[2:1]), .x(lim_y), .y(aud_boost));
    wire signed [21:0] aud_p45 = $signed(lim_y) * 22'sd45;
    wire signed [18:0] aud_l15 = aud_p45[21:3];
    wire        [15:0] aud_lin = (aud_l15 > 19'sd32767) ? 16'h7FFF : (aud_l15 < -19'sd32768) ? 16'h8000 : aud_l15[15:0];
    wire        [15:0] aud_out = (status[2:1] == 2'd0) ? aud_lin : aud_boost;
    reg  [31:0] aud_sys = 32'd0;
    always @(posedge clk_sys) aud_sys <= {aud_out, aud_out};
    wire [31:0] aud_pix;
    tango_cdc_word #(.W(32)) u_aud (.clk_a(clk_sys), .din(aud_sys), .clk_b(CLK_PIX), .dout(aud_pix));
    assign AUDIO_L = aud_pix[31:16];
    assign AUDIO_R = aud_pix[15:0];
`ifdef TANGO_CORE_AUDIO_MIX
    assign AUDIO_MIX = 2'd0;
`endif

    wire unused_ok = &{1'b0, mod, mod_src, dsw_seen, seq_state, hs_configured, service_pad, snd_p2[6:0], lim_stb,
                       samp_y_stb, samp_act, samp_err, samp_qa, lim_env, lim_hold, lim_g, aud_p45[2:0], dk_vblank_rise_unused, dk_in2_rd_unused};
endmodule
`default_nettype wire
