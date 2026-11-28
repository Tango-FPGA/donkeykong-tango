// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_snd_samp.v -- Sound Effects: Sampled: three voices playing the user's walk, jump and stomp WAV files (rom index 5) (reference: tools/dk_snd_model.py).
`default_nettype none
module dk_snd_samp #(
    parameter [9:0] G0 = 10'd40,
    parameter [9:0] G1 = 10'd45,
    parameter [9:0] G2 = 10'd21
) (
    input  wire clk,
    input  wire por,
    input  wire reset,
    input  wire dl,
    input  wire dl_wr,
    input  wire [7:0] dl_data,
    input  wire [2:0] trig,
    input  wire en,
    output wire valid,
    output wire signed [15:0] y,
    output wire y_stb,
    output wire ram_we,
    output wire [13:0] ram_waddr,
    output wire [7:0] ram_wdata,
    output wire [13:0] ram_raddr,
    input  wire [7:0] ram_rdata,
    output wire [2:0] act,
    output wire err
);
// Internal registers
    reg dl_q;
    reg [1:0] fi;
    reg [15:0] fb;
    reg [14:0] wp;
    reg [15:0] dlen;
    reg [15:0] rsz;
    reg err_reg;
    reg valid_r;
    reg [13:0] st [2:0];
    reg [14:0] ln [2:0];

// Voice registers (cleared on POR or reset)
    reg [2:0] tq;
    reg [2:0] pend;
    reg [2:0] act_r;
    reg [13:0] pos [2:0];
    reg [14:0] rem [2:0];
    reg [24:0] acc;
    reg [3:0] ph;
    reg [15:0] y_r;
    reg y_stb_r;
    reg [7:0] s0, s1, s2;

// Derived signals
    wire rise = dl & ~dl_q;
    wire [15:0] fb_cur = rise ? 16'd0 : fb;
    wire [14:0] wp_cur = rise ? 15'd0 : wp;
    wire err_cur = rise ? 1'b0 : err_reg;
    wire [1:0] fi_cur = rise ? 2'd0 : fi;
    wire is_data = dl_wr && (fi_cur < 2'd3) && !err_cur &&
                    (fb_cur >= 16'd44) && (fb_cur < (16'd44 + dlen));
    wire [24:0] acc_n = acc + 25'd11025;
    wire tick = acc_n >= 25'd24576000;
    wire [24:0] acc_next = tick ? acc_n - 25'd24576000 : acc_n;

// RAM write signals
    assign ram_we = is_data;
    assign ram_waddr = wp_cur[13:0];
    assign ram_wdata = dl_data;

// RAM read address combinational
    assign ram_raddr = (ph == 4'd1) ? pos[0] : (ph == 4'd2) ? pos[1] : pos[2];

// Output wires
    assign act = act_r;
    assign y = y_r;
    assign y_stb = y_stb_r;
    assign err = err_reg;
    assign valid = valid_r;

// Sum combinational for output
    wire signed [19:0] term0 = act_r[0] ? $signed(s0 ^ 8'h80) * $signed({1'b0, G0}) : 0;
    wire signed [19:0] term1 = act_r[1] ? $signed(s1 ^ 8'h80) * $signed({1'b0, G1}) : 0;
    wire signed [19:0] term2 = act_r[2] ? $signed(s2 ^ 8'h80) * $signed({1'b0, G2}) : 0;
    wire signed [19:0] sum_c = term0 + term1 + term2;

// ---------------------------------------------------------------------
// Stream parsing logic
// ---------------------------------------------------------------------
    always @(posedge clk) begin
        dl_q <= dl;

        if (por) begin
            dl_q <= 1'b0;
            fi <= 2'd0;
            fb <= 16'd0;
            wp <= 15'd0;
            dlen <= 16'd0;
            rsz <= 16'd0;
            err_reg <= 1'b0;
            valid_r <= 1'b0;
            st[0] <= 14'd0; st[1] <= 14'd0; st[2] <= 14'd0;
            ln[0] <= 15'd0; ln[1] <= 15'd0; ln[2] <= 15'd0;
            tq <= 3'b0; pend <= 3'b0; act_r <= 3'b0;
            pos[0] <= 14'd0; pos[1] <= 14'd0; pos[2] <= 14'd0;
            rem[0] <= 15'd0; rem[1] <= 15'd0; rem[2] <= 15'd0;
            acc <= 25'd0; ph <= 4'd0; y_r <= 16'd0; y_stb_r <= 1'b0;
            s0 <= 8'd0; s1 <= 8'd0; s2 <= 8'd0;
        end
        
        // Reset voice registers only
        
        else begin
            // Rising edge handling of parsing registers
            if (rise) begin
                valid_r <= 1'b0;
                err_reg <= 1'b0;
                fi <= 2'd0;
                fb <= 16'd0;
                wp <= 15'd0;
            end

            if (~dl && dl_q) begin
                valid_r <= (fi == 2'd3) && !err_reg;
            end

            // Parsing state machine
            if (dl_wr && fi_cur < 2'd3 && !err_cur) begin
                case (fb_cur)
                    16'd0:  if (dl_data != 8'h52) err_reg <= 1'b1;
                    16'd1:  if (dl_data != 8'h49) err_reg <= 1'b1;
                    16'd2:  if (dl_data != 8'h46) err_reg <= 1'b1;
                    16'd3:  if (dl_data != 8'h46) err_reg <= 1'b1;
                    16'd4:  rsz[7:0]   <= dl_data;
                    16'd5:  rsz[15:8]  <= dl_data;
                    16'd6:  if (dl_data != 8'h00) err_reg <= 1'b1;
                    16'd7:  begin
                                if (dl_data != 8'h00) err_reg <= 1'b1;
                                if (rsz < 16'd36 || rsz > 16'd32760) err_reg <= 1'b1;
                             end
                    16'd8:  if (dl_data != 8'h57) err_reg <= 1'b1;
                    16'd9:  if (dl_data != 8'h41) err_reg <= 1'b1;
                    16'd10: if (dl_data != 8'h56) err_reg <= 1'b1;
                    16'd11: if (dl_data != 8'h45) err_reg <= 1'b1;
                    16'd12: if (dl_data != 8'h66) err_reg <= 1'b1;
                    16'd13: if (dl_data != 8'h6D) err_reg <= 1'b1;
                    16'd14: if (dl_data != 8'h74) err_reg <= 1'b1;
                    16'd15: if (dl_data != 8'h20) err_reg <= 1'b1;
                    16'd16: if (dl_data != 8'h10) err_reg <= 1'b1;
                    16'd17: if (dl_data != 8'h00) err_reg <= 1'b1;
                    16'd18: if (dl_data != 8'h00) err_reg <= 1'b1;
                    16'd19: if (dl_data != 8'h00) err_reg <= 1'b1;
                    16'd20: if (dl_data != 8'h01) err_reg <= 1'b1;
                    16'd21: if (dl_data != 8'h00) err_reg <= 1'b1;
                    16'd22: if (dl_data != 8'h01) err_reg <= 1'b1;
                    16'd23: if (dl_data != 8'h00) err_reg <= 1'b1;
                    16'd24: if (dl_data != 8'h11) err_reg <= 1'b1;
                    16'd25: if (dl_data != 8'h2B) err_reg <= 1'b1;
                    16'd26: if (dl_data != 8'h00) err_reg <= 1'b1;
                    16'd27: if (dl_data != 8'h00) err_reg <= 1'b1;
                    16'd34: if (dl_data != 8'h08) err_reg <= 1'b1;
                    16'd35: if (dl_data != 8'h00) err_reg <= 1'b1;
                    16'd36: if (dl_data != 8'h64) err_reg <= 1'b1;
                    16'd37: if (dl_data != 8'h61) err_reg <= 1'b1;
                    16'd38: if (dl_data != 8'h74) err_reg <= 1'b1;
                    16'd39: if (dl_data != 8'h61) err_reg <= 1'b1;
                    16'd40: dlen[7:0]  <= dl_data;
                    16'd41: dlen[15:8] <= dl_data;
                    16'd42: if (dl_data != 8'h00) err_reg <= 1'b1;
                    16'd43: begin
                                if (dl_data != 8'h00) err_reg <= 1'b1;
                                if (dlen == 16'd0) err_reg <= 1'b1;
                                if (dlen + 16'd36 > rsz) err_reg <= 1'b1;
                                if (wp + dlen > 16'd16384) err_reg <= 1'b1;
                                st[fi_cur] <= wp_cur[13:0];
                                ln[fi_cur] <= dlen[14:0];
                             end
                    default: ;
                endcase
            end

            if (dl_wr && fi_cur < 2'd3 && !err_cur) begin
                if ({1'b0, fb_cur} == {1'b0, rsz} + 17'd7) begin
                    fb <= 16'd0;
                    fi <= fi_cur + 2'd1;
                end else begin
                    fb <= fb_cur + 16'd1;
                end
                if (is_data) begin
                    wp <= wp_cur + 1'b1;
                end
            end

            // Voice registers and control
            if (reset) begin
                tq <= 3'b0; pend <= 3'b0; act_r <= 3'b0;
                pos[0] <= 14'd0; pos[1] <= 14'd0; pos[2] <= 14'd0;
                rem[0] <= 15'd0; rem[1] <= 15'd0; rem[2] <= 15'd0;
                acc <= 25'd0; ph <= 4'd0; y_r <= 16'd0; y_stb_r <= 1'b0;
                s0 <= 8'd0; s1 <= 8'd0; s2 <= 8'd0;
            end else begin
                tq <= trig;
                ph <= tick ? 4'd1 : ((ph == 4'd0 || ph == 4'd8) ? 4'd0 : ph + 4'd1);
                acc <= acc_next;

                if (!en || !valid_r) begin
                    act_r <= 3'b0; pend <= 3'b0;
                end
                else if (tick) begin
                    if (pend[0]) begin
                        act_r[0] <= 1'b1; pos[0] <= st[0]; rem[0] <= ln[0]; pend[0] <= 1'b0;
                    end else if (act_r[0]) begin
                        if (rem[0] == 15'd1) act_r[0] <= 1'b0;
                        else begin pos[0] <= pos[0] + 1; rem[0] <= rem[0] - 1; end
                    end
                    if (pend[1]) begin
                        act_r[1] <= 1'b1; pos[1] <= st[1]; rem[1] <= ln[1]; pend[1] <= 1'b0;
                    end else if (act_r[1]) begin
                        if (rem[1] == 15'd1) act_r[1] <= 1'b0;
                        else begin pos[1] <= pos[1] + 1; rem[1] <= rem[1] - 1; end
                    end
                    if (pend[2]) begin
                        act_r[2] <= 1'b1; pos[2] <= st[2]; rem[2] <= ln[2]; pend[2] <= 1'b0;
                    end else if (act_r[2]) begin
                        if (rem[2] == 15'd1) act_r[2] <= 1'b0;
                        else begin pos[2] <= pos[2] + 1; rem[2] <= rem[2] - 1; end
                    end
                end

                if (trig[0] & ~tq[0] & valid_r & en) pend[0] <= 1'b1;
                if (trig[1] & ~tq[1] & valid_r & en) pend[1] <= 1'b1;
                if (trig[2] & ~tq[2] & valid_r & en) pend[2] <= 1'b1;

                if (ph == 4'd2) s0 <= ram_rdata;
                if (ph == 4'd3) s1 <= ram_rdata;
                if (ph == 4'd4) s2 <= ram_rdata;

                if (ph == 4'd8) begin
                    y_stb_r <= 1'b1;
                    if (sum_c > 32767) y_r <= 32767;
                    else if (sum_c < -32768) y_r <= -32768;
                    else y_r <= sum_c[15:0];
                end else begin
                    y_stb_r <= 1'b0;
                end
            end
        end
    end
endmodule
`default_nettype wire

