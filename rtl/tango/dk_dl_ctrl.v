// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_dl_ctrl.v -- the download decode: game byte, DIP byte, ROM write strobe.
// START FILE: the port list only; every output is tied to 0 until the module is written.
`default_nettype none
module dk_dl_ctrl (
    input  wire        clk,
    input  wire        por,
    input  wire        ioctl_download,
    input  wire [7:0]  ioctl_index,
    input  wire        ioctl_wr,
    input  wire [26:0] ioctl_addr,
    input  wire [7:0]  ioctl_dout,
    output wire [16:0] dn_addr,
    output wire [7:0]  dn_data,
    output wire        dn_wr,
    output wire [7:0]  mod,
    output wire [1:0]  mod_src,
    output wire [7:0]  dsw,
    output wire        dsw_seen
);
    // Internal registers with reset values
    reg [7:0]  mod_reg      = 8'd0;
    reg [1:0]  mod_src_reg  = 2'd0;
    reg [7:0]  mod_pend     = 8'd0;
    reg        pend_set     = 1'b0;
    reg [7:0]  sw0          = 8'd0;
    reg        dsw_seen_reg = 1'b0;
    reg        rom_q        = 1'b0;

    // Combinational logic
    wire rom_dl   = ioctl_download & (ioctl_index == 8'd0);
    wire mod_dl   = ioctl_download & (ioctl_index == 8'd1);
    wire dip_dl   = ioctl_download & (ioctl_index == 8'd254);
    wire rom_start = rom_dl & ~rom_q;
    wire rom_end   = ~rom_dl & rom_q;

    // Output assignments
    assign dn_addr = ioctl_addr[16:0];
    assign dn_data = ioctl_dout;
    assign dn_wr   = rom_dl & ioctl_wr & (ioctl_addr[26:17] == 10'd0);
    assign dsw     = dsw_seen_reg ? sw0 : 8'h80;
    assign mod     = mod_reg;
    assign mod_src = mod_src_reg;
    assign dsw_seen = dsw_seen_reg;

    always @(posedge clk) begin
        if (por) begin
            mod_reg      <= 8'd0;
            mod_pend     <= 8'd0;
            pend_set     <= 1'b0;
            mod_src_reg  <= 2'd0;
            sw0          <= 8'd0;
            dsw_seen_reg <= 1'b0;
            rom_q        <= 1'b0;
        end else begin
            // Update rom_q
            rom_q <= rom_dl;

            // 2. Index-1 write
            if (mod_dl & ioctl_wr) begin
                mod_reg     <= ioctl_dout;
                mod_pend    <= ioctl_dout;
                pend_set    <= 1'b1;
                mod_src_reg <= 2'd1;
            end

            // 3. Rom start
            if (rom_start) begin
                mod_reg     <= pend_set ? mod_pend : 8'd0;
                mod_src_reg <= pend_set ? 2'd1 : 2'd0;
                dsw_seen_reg <= 1'b0;
            end

            // 4. Rom end
            if (rom_end) begin
                pend_set <= 1'b0;
            end

            // 5. Dip byte write
            if (dip_dl & ioctl_wr & (ioctl_addr == 27'd0)) begin
                sw0          <= ioctl_dout;
                dsw_seen_reg <= 1'b1;
            end
        end
    end
endmodule
`default_nettype wire
