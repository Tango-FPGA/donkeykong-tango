// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_addr_dec.v -- Donkey Kong main-CPU address decoder, combinational.
`default_nettype none
module dk_addr_dec (
    input  wire [15:0] a,
    input  wire        mreq_n,
    input  wire        rd_n,
    input  wire        wr_n,
    input  wire        rfsh_n,
    input  wire        wr_gate,
    output wire        rom_cs,
    output wire        test_rom_cs,
    output wire [2:0]  ram_cs,
    output wire        vid_bus_en,
    output wire        obj_rq,
    output wire        vram_rq,
    output wire        obj_rd,
    output wire        vram_rd,
    output wire        obj_wr,
    output wire        vram_wr,
    output wire        dma_cs,
    output wire        in0_oe,
    output wire        in1_oe,
    output wire        in2_oe,
    output wire        dsw_oe,
    output wire        snd_latch_we,
    output wire        grid_col_we,
    output wire        latch_6h_we,
    output wire        latch_5h_we
);
    // Avoid unused signal warnings for a[6:0]
    wire unused_a = &{1'b0, a[6:0]};

    // Internal signals
    wire en4d;
    wire y4d4, y4d6, y4d7;
    wire s6, s7, blk7, io;

    // 4D enable
    assign en4d = rfsh_n & ~a[15];

    // 4D Y outputs (only those needed)
    assign y4d7 = en4d & (a[14:12] == 3'b111);
    assign y4d6 = en4d & (a[14:12] == 3'b110);
    assign y4d4 = en4d & (a[14:12] == 3'b100);

    // Derived signals
    assign s6 = y4d6;
    assign s7 = y4d7;
    assign blk7 = s7 & ~mreq_n;
    assign io = blk7 & a[11] & a[10];

    // Outputs
    assign rom_cs      = en4d & ~a[14];
    assign test_rom_cs = y4d4;
    assign ram_cs[0]   = s6 & ~mreq_n & ~(rd_n & wr_n) & (a[11:10] == 2'b00);
    assign ram_cs[1]   = s6 & ~mreq_n & ~(rd_n & wr_n) & (a[11:10] == 2'b01);
    assign ram_cs[2]   = s6 & ~mreq_n & ~(rd_n & wr_n) & (a[11:10] == 2'b10);

    assign vid_bus_en = s7 & ~a[11];

    assign obj_rq   = blk7 & ~a[11] & ~a[10];
    assign vram_rq  = blk7 & ~a[11] & a[10];

    assign obj_rd   = s7 & ~mreq_n & ~rd_n & ~a[11] & ~a[10];
    assign vram_rd  = s7 & ~mreq_n & ~rd_n & ~a[11] & a[10];

    assign obj_wr   = s7 & ~mreq_n & ~wr_n & wr_gate & ~a[11] & ~a[10];
    assign vram_wr  = s7 & ~mreq_n & ~wr_n & wr_gate & ~a[11] & a[10];

    assign dma_cs   = s7 & a[11] & ~a[10];

    assign in0_oe   = io & ~rd_n & (a[9:7] == 3'b000);
    assign in1_oe   = io & ~rd_n & (a[9:7] == 3'b001);
    assign in2_oe   = io & ~rd_n & (a[9:7] == 3'b010);
    assign dsw_oe   = io & ~rd_n & (a[9:7] == 3'b011);

    assign snd_latch_we = io & ~wr_n & (a[9:7] == 3'b000);
    assign grid_col_we  = io & ~wr_n & (a[9:7] == 3'b001);
    assign latch_6h_we  = io & ~wr_n & (a[9:7] == 3'b010);
    assign latch_5h_we  = io & ~wr_n & (a[9:7] == 3'b011);
endmodule
`default_nettype wire
