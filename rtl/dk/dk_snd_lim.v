// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_snd_lim.v -- the output limiter: makeup gain and a lookahead peak limiter on the 48 kHz pcm (constants: tools/dk_snd_model.py).
`default_nettype none
module dk_snd_lim (
    input  wire clk,
    input  wire reset,
    input  wire signed [15:0] x,
    input  wire x_stb,
    output wire signed [15:0] y,
    output wire y_stb,
    output wire [23:0] env,
    output wire [11:0] hold,
    output wire [15:0] g
);
    // -----------------------------------------------------------------
    //  Parameters
    // -----------------------------------------------------------------
    localparam [15:0] M      = 16'sd12468;   // Makeup gain (Q12)
    localparam [6:0]  L      = 7'd64;       // Delay length
    localparam [11:0] H      = 12'd2048;    // Peak hold value
    localparam [15:0] ONE    = 16'd32768;   // Q15 representation of 1.0
    localparam [37:0] REM_INIT = 38'hB4F000000;
    localparam [23:0] T256  = 24'd1482240; // T * 256

    // -----------------------------------------------------------------
    //  Internal signals
    // -----------------------------------------------------------------
    // FSM state: 0 idle, 1 divider
    reg st;
    reg [3:0] cnt;

    // Registers
    reg signed [15:0] y_reg;
    reg              y_stb_reg;
    reg [23:0]       env_reg;
    reg [11:0]       hold_reg;
    reg [15:0]       g_reg;
    reg [6:0]        wp;        // write pointer
    reg [6:0]        fill_reg;
    reg signed [17:0] xm_r;     // latched xm

    // Delay line
    reg signed [17:0] mem [0:63];

    // Divider registers
    reg [37:0] rem_r;
    reg [37:0] dsh;
    reg [14:0] q;

    // Combinational signals
    // Product of x and M
    wire signed [29:0] mul = $signed(x) * $signed({14'd0, M}); // 30-bit product
    // Madeup gain result (signed 18-bit)
    wire signed [17:0] xq = mul[29:12];
    wire signed [17:0] xm = (xq > 18'sd65535) ? 18'sd65535 : (xq < -18'sd65535) ? -18'sd65535 : xq;
    // Magnitude of xm
    wire [17:0] mag = xm_r[17] ? (~xm_r + 1'b1) : xm_r; // unsigned 18-bit
    // a = |xm| * 256
    wire [23:0] a = mag * 9'd256; // 24-bit unsigned
    // env' and hold'
    wire [23:0] envn = (a >= env_reg) ? a : (hold_reg != 12'd0 ? env_reg : env_reg - (env_reg >> 13));
    wire [11:0] holdn = (a >= env_reg) ? H : (hold_reg > 0 ? hold_reg - 1'b1 : 12'd0);
    // Divider control
    wire ge = (rem_r >= dsh);
    // Gain target
    wire [15:0] gt = (envn <= T256) ? 16'd32768 : {1'b0, q};
    // Next gain
    wire [15:0] gn = (gt < g_reg) ? (g_reg - ((g_reg - gt + 16'd7) >> 3)) : (g_reg + ((gt - g_reg) >> 6));
    // Delayed sample
    wire signed [17:0] xd = (fill_reg < L) ? 18'd0 : mem[wp[5:0]];
    // Product for y
    wire signed [34:0] prod = xd * $signed({1'b0, gn});
    // Sink unused bits of prod to satisfy lint
    wire unused_prod = &{1'b0, prod[34:31], prod[14:0], mul[11:0]};

    // -----------------------------------------------------------------
    //  Output assignments
    // -----------------------------------------------------------------
    assign y   = y_reg;
    assign y_stb = y_stb_reg;
    assign env = env_reg;
    assign hold = hold_reg;
    assign g   = g_reg;

    // -----------------------------------------------------------------
    //  Sequential logic
    // -----------------------------------------------------------------
    always @(posedge clk) begin
        if (reset) begin
            st        <= 1'b0;
            cnt       <= 4'd0;
            env_reg   <= 24'd0;
            hold_reg  <= 12'd0;
            g_reg     <= ONE;
            y_reg     <= 16'd0;
            y_stb_reg <= 1'b0;
            wp        <= 7'd0;
            fill_reg  <= 7'd0;
            rem_r     <= 38'd0;
            dsh       <= 38'd0;
            q         <= 15'd0;
        end else begin
            y_stb_reg <= 1'b0;
            case (st)
                1'b0: begin // idle state
                    if (x_stb) begin
                        st   <= 1'b1;
                        cnt  <= 4'd0;
                        rem_r <= REM_INIT;
                        dsh   <= {38{1'b1}};
                        q     <= 15'd0;
                        xm_r <= xm;
                    end
                end
                1'b1: begin // divider processing
                    if (cnt == 4'd0 && dsh == {38{1'b1}}) begin
                        dsh <= {envn, 14'd0};
                    end else if (cnt < 4'd15) begin
                        rem_r <= ge ? rem_r - dsh : rem_r;
                        dsh   <= dsh >> 1;
                        q     <= {q[13:0], ge};
                        cnt   <= cnt + 1'b1;
                    end else begin
                        // Commit results after divider finished
                        env_reg   <= envn;
                        hold_reg  <= holdn;
                        g_reg     <= gn;
                        y_reg     <= prod[30:15];
                        mem[wp[5:0]]   <= xm_r;
                        wp        <= wp + 1'b1;
                        fill_reg  <= (fill_reg < L) ? fill_reg + 1'b1 : L;
                        y_stb_reg <= 1'b1;
                        st        <= 1'b0;
                        dsh       <= 38'd0;
                    end
                end
            endcase
        end
    end
endmodule
`default_nettype wire
