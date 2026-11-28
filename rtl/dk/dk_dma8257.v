// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the Tango authors
// dk_dma8257.v -- Donkey Kong 8257 DMA controller, channels 0 and 1.
`default_nettype none

module dk_dma8257 (
    input  wire        clk,
    input  wire        reset,
    input  wire        ce,
    input  wire        cs,
    input  wire [3:0]  a,
    input  wire [7:0]  din,
    input  wire        cpu_wr,
    input  wire        cpu_rd_end,
    output wire [7:0]  dout,
    input  wire [1:0]  drq,
    input  wire        hlda,
    input  wire        ready,
    output wire        hrq,
    output wire        aen,
    output wire        adstb,
    output wire [15:0] dma_a,
    output wire [1:0]  dack_n,
    output wire        memr_n,
    output wire        memw_n,
    output wire        ior_n,
    output wire        iow_n,
    output wire        tc
);

// Register declarations
reg [15:0] addr0;
reg [15:0] addr1;
reg [13:0] cnt0;
reg [13:0] cnt1;
reg [1:0]  md0;
reg [1:0]  md1;
reg [7:0]  mode;
reg [3:0]  status;
reg        fl;

// State machine registers
localparam SI = 3'd0;
localparam S0 = 3'd1;
localparam S1 = 3'd2;
localparam S2 = 3'd3;
localparam S3 = 3'd4;
localparam SW = 3'd5;
localparam S4 = 3'd6;
reg [2:0] st;
reg        ch;          // active channel 0 or 1
reg        last;        // last channel served (for rotating priority) 1-bit

// Helper signals
wire req0 = drq[0] & mode[0];
wire req1 = drq[1] & mode[1];
wire [1:0] req = {req1, req0};
wire pick;
assign pick = (mode[4] & (last==1'b0)) ? (req1 ? 1'b1 : 1'b0) : (req0 ? 1'b0 : 1'b1);

// Output register for dout
reg [7:0] dout_reg;
assign dout = dout_reg;

// Helper wires for active channel
wire [1:0] m = (ch==0) ? md0 : md1;
wire x = mode[5];
wire cnt_ch_zero = (ch==0) ? (cnt0==14'd0) : (cnt1==14'd0);

assign hrq = (st != SI);
assign aen = (st==S1 || st==S2 || st==S3 || st==SW || st==S4);
assign adstb = (st==S1);
assign dma_a = ch ? addr1 : addr0;
assign dack_n[0] = (ch==0 && (st==S2 || st==S3 || st==SW || st==S4)) ? 1'b0 : 1'b1;
assign dack_n[1] = (ch==1 && (st==S2 || st==S3 || st==SW || st==S4)) ? 1'b0 : 1'b1;
assign memr_n = (m==2'b10 && (st==S2 || st==S3 || st==SW)) ? 1'b0 : 1'b1;
assign ior_n = (m==2'b01 && (st==S2 || st==S3 || st==SW)) ? 1'b0 : 1'b1;
assign iow_n = (m==2'b10 && ((st==S3 || st==SW) || (x && st==S2))) ? 1'b0 : 1'b1;
assign memw_n = (m==2'b01 && ((st==S3 || st==SW) || (x && st==S2))) ? 1'b0 : 1'b1;
assign tc = (st==S3 || st==SW || st==S4) && cnt_ch_zero;

// Temporary registers for next-state logic (assigned at start of clocked block)
reg [15:0] addr0_next;
reg [15:0] addr1_next;
reg [13:0] cnt0_next;
reg [13:0] cnt1_next;
reg [1:0]  md0_next;
reg [1:0]  md1_next;
reg [7:0]  mode_next;
reg [3:0]  status_next;
reg        fl_next;
reg [2:0] st_next;
reg        ch_next;
reg        last_next;

// Request and pick helpers for S4 state
reg req0_next;
reg req1_next;
reg any_req_next;
reg pick_next;

always @* begin
    // Compute dout based on address and fl
    if (a == 4'b1000) begin
        dout_reg = {4'b0000, status};
    end else if (a[3] == 1'b0) begin
        if (a[2:1] == 2'b00) begin
            if (a[0] == 1'b0) begin
                dout_reg = fl ? addr0[15:8] : addr0[7:0];
            end else begin
                dout_reg = fl ? {md0, cnt0[13:8]} : cnt0[7:0];
            end
        end else if (a[2:1] == 2'b01) begin
            if (a[0] == 1'b0) begin
                dout_reg = fl ? addr1[15:8] : addr1[7:0];
            end else begin
                dout_reg = fl ? {md1, cnt1[13:8]} : cnt1[7:0];
            end
        end else begin
            dout_reg = 8'h00;
        end
    end else begin
        dout_reg = 8'h00;
    end
end

always @* begin
    req0_next = req0; req1_next = req1; any_req_next = req0 | req1; pick_next = pick;
        // Default next-state assignments
        addr0_next = addr0;
        addr1_next = addr1;
        cnt0_next = cnt0;
        cnt1_next = cnt1;
        md0_next = md0;
        md1_next = md1;
        mode_next = mode;
        status_next = status;
        fl_next = fl;
        st_next = st;
        ch_next = ch;
        last_next = last;

        // CPU register access
        if (cs && cpu_wr) begin
            if (a == 4'b1000) begin
                mode_next = din;
                fl_next = 1'b0;
            end else if (a[3] == 1'b0) begin
                if (a[2:1] == 2'b00) begin
                    if (a[0] == 1'b0) begin
                        if (fl == 1'b0) addr0_next[7:0] = din;
                        else addr0_next[15:8] = din;
                    end else begin
                        if (fl == 1'b0) cnt0_next[7:0] = din;
                        else begin
                            cnt0_next[13:8] = din[5:0];
                            md0_next = din[7:6];
                        end
                    end
                    fl_next = ~fl;
                end else if (a[2:1] == 2'b01) begin
                    if (a[0] == 1'b0) begin
                        if (fl == 1'b0) addr1_next[7:0] = din;
                        else addr1_next[15:8] = din;
                    end else begin
                        if (fl == 1'b0) cnt1_next[7:0] = din;
                        else begin
                            cnt1_next[13:8] = din[5:0];
                            md1_next = din[7:6];
                        end
                    end
                    fl_next = ~fl;
                end else if (a[2:1] >= 2'b10) begin
                    fl_next = ~fl;
                end
            end
        end
        if (cs && cpu_rd_end) begin
            if (a[3] == 1'b0) begin
                fl_next = ~fl;
            end
            if (a == 4'b1000) begin
                status_next = 4'd0;
            end
        end

        // State machine transitions
        if (ce) begin
            case (st)
                SI: st_next = (req[1] | req[0]) ? S0 : SI;
                S0: begin
                    if (hlda && (req[1] | req[0])) begin
                        st_next = S1;
                        ch_next = pick;
                        last_next = pick;
                    end else if (hlda && !(req[1] | req[0])) begin
                        st_next = SI;
                    end else begin
                        st_next = S0;
                    end
                end
                S1: st_next = S2;
                S2: st_next = S3;
                S3: st_next = ready ? S4 : SW;
                SW: st_next = ready ? S4 : SW;
                S4: begin
                    if (ch == 1'b0) begin
                        if (cnt0 == 14'd0) begin
                            status_next[0] = 1'b1;
                            if (mode[6]) begin
                                mode_next[0] = 1'b0;
                            end
                        end
                        cnt0_next = cnt0 - 1;
                        addr0_next = addr0 + 1;
                    end else begin
                        if (cnt1 == 14'd0) begin
                            status_next[1] = 1'b1;
                            if (mode[6]) begin
                                mode_next[1] = 1'b0;
                            end
                        end
                        cnt1_next = cnt1 - 1;
                        addr1_next = addr1 + 1;
                    end
                    req0_next = drq[0] & mode_next[0];
                    req1_next = drq[1] & mode_next[1];
                    any_req_next = req0_next | req1_next;
                    if (mode_next[4] && (last==1'b0)) begin
                        pick_next = req1_next ? 1'b1 : 1'b0;
                    end else begin
                        pick_next = req0_next ? 1'b0 : 1'b1;
                    end
                    if (hlda && any_req_next) begin
                        st_next = S1;
                        ch_next = pick_next;
                        last_next = pick_next;
                    end else begin
                        st_next = SI;
                    end
                end
                default: st_next = SI;
            endcase
        end

end

always @(posedge clk) begin
    if (reset) begin
        addr0 <= 16'd0;
        addr1 <= 16'd0;
        cnt0 <= 14'd0;
        cnt1 <= 14'd0;
        md0 <= 2'd0;
        md1 <= 2'd0;
        mode <= 8'd0;
        status <= 4'd0;
        fl <= 1'b0;
        st <= SI;
        ch <= 1'b0;
        last <= 1'b1;
    end else begin
        addr0 <= addr0_next;
        addr1 <= addr1_next;
        cnt0 <= cnt0_next;
        cnt1 <= cnt1_next;
        md0 <= md0_next;
        md1 <= md1_next;
        mode <= mode_next;
        status <= status_next;
        fl <= fl_next;
        st <= st_next;
        ch <= ch_next;
        last <= last_next;
    end
end

endmodule

`default_nettype wire
