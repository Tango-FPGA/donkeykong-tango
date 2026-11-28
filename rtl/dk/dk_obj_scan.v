// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_obj_scan.v -- Donkey Kong per-line sprite search, sprite RAM to the 64 x 9 list.
`default_nettype none
module dk_obj_scan (
    input  wire       clk,
    input  wire       reset,        // synchronous, active high, wins over everything
    input  wire [9:0] h,            // from dk_hv
    input  wire [7:0] vf,           // from dk_hv
    input  wire       flip,         // 1 = flipped picture
    input  wire       ce_12m,       // from dk_hv
    input  wire       bank,         // 2PSL: sprite RAM bank (latch 5H Q3, write 7d83)
    input  wire [7:0] objram_q,     // sprite RAM data
    output wire [9:0] objram_addr,  // sprite RAM read address
    output wire       lw_we,        // list RAM write enable
    output wire [5:0] lw_addr,      // list RAM write address
    output wire [8:0] lw_data       // list RAM write data {flag, byte}
);
// Combinational logic
// Address to sprite RAM: lower 9 bits of h combined with bank
assign objram_addr = {bank, h[8:0]};

// Internal combinational signals
wire [7:0] addc = flip ? 8'hF7 : 8'hF9;
wire       match = (((objram_q + addc + 8'd1 + vf) & 8'hF0) == 8'hF0);
wire [8:0] t     = h[8:0]; // byte index
wire       last  = (t[8:2] == 7'h7F);

// Registers
reg [6:0] cnt;   // list entries written this line (0..64)
reg       take;  // current take flag
reg       we_r;  // internal write enable
reg [5:0] addr_r;
reg [8:0] data_r;

// Combinational wire for take decision
wire tk;
assign tk = (t[1:0] == 2'b0) ? ((cnt < 7'd64) && (match || last)) : take;

// Output assignments
assign lw_we   = we_r;
assign lw_addr = addr_r;
assign lw_data = data_r;

// Sequential logic
always @(posedge clk) begin
    if (reset) begin
        cnt   <= 7'd0;
        take  <= 1'b0;
        we_r  <= 1'b0;
        addr_r <= 6'd0;
        data_r <= 9'd0;
    end else begin
        if (ce_12m) begin
            // mid edge: clear write enable
            we_r <= 1'b0;
        end else begin // adv edge
            if (h[9]) begin
                // old h[9] == 1: reset counters and flags
                cnt  <= 7'd0;
                take <= 1'b0;
                we_r <= 1'b0;
            end else begin
                // old h[9] == 0: process sprite byte
                we_r  <= tk;
                addr_r <= cnt[5:0];
                data_r <= {~last, objram_q};
                cnt   <= cnt + {6'd0, tk};
                take  <= tk;
            end
        end
    end
end

endmodule
`default_nettype wire
