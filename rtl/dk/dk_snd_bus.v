// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_snd_bus.v -- Donkey Kong sound CPU bus glue: ROM address latch, sound command latch, T0/T1/INT/P2 inputs.
`default_nettype none
module dk_snd_bus (
    input  wire        clk,
    input  wire        reset,
    input  wire        snd_latch_we,
    input  wire [3:0]  cpu_d,
    input  wire [5:3]  q6h,
    input  wire        q5h0,
    input  wire        ale,
    input  wire        psen_n,
    input  wire        rd_n,
    input  wire [7:0]  db_o,
    input  wire [7:0]  p2_o,
    input  wire [7:0]  rom_d,
    output wire [11:0] rom_a,
    output wire [7:0]  db_i,
    output wire [7:0]  p2_i,
    output wire        t0,
    output wire        t1,
    output wire        int_n,
    output wire        in2_b6,
    output wire [3:0]  tune,
    output wire [7:0]  alat
);
    // Internal registers
    reg [3:0] tune_r;
    reg [7:0] alat_r;

    // Synchronous reset and register updates
    always @(posedge clk) begin
        if (reset) begin
            tune_r <= 4'd0;
            alat_r <= 8'd0;
        end else begin
            if (snd_latch_we) tune_r <= cpu_d;
            if (ale)          alat_r <= db_o;
        end
    end

    // Connect internal registers to output wires
    assign tune = tune_r;
    assign alat = alat_r;

    // Combinational logic
    assign rom_a = {psen_n, p2_o[2:0], alat_r};

    assign db_i = (~psen_n) ? rom_d :
                  ((~rd_n && ~p2_o[6]) ? rom_d :
                  ((~rd_n && p2_o[6]) ? {4'b0000, ~tune_r} : 8'h00));

    assign t0      = ~q6h[5];
    assign t1      = ~q6h[4];
    assign int_n   = ~q5h0;
    assign in2_b6  = ~p2_o[4];
    assign p2_i    = {p2_o[7:6], p2_o[5] & ~q6h[3], p2_o[4:0]};
endmodule
`default_nettype wire
