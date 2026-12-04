`timescale 1ns / 1ps

module test_frame_gen #(
    parameter integer H_RES       = 1280,
    parameter integer V_RES       = 720,
    parameter integer CLK_FREQ_HZ = 83_333_333
)(
    input  wire        clk,
    input  wire        rst,
    input  wire        enable,
    input  wire        ready,
    output reg  [11:0] pixel_rgb,
    output wire        pixel_valid,
    output wire        sof,
    output wire        eol
);

    localparam integer HALF_H = H_RES / 2;
    localparam integer HALF_V = V_RES / 2;

    // 12-bit RGB colors: {R[3:0], G[3:0], B[3:0]}
    localparam [11:0] COLOR_RED   = 12'hF00;
    localparam [11:0] COLOR_GREEN = 12'h0F0;
    localparam [11:0] COLOR_BLUE  = 12'h00F;
    localparam [11:0] COLOR_PINK  = 12'hF4A;

    // Pixel coordinates
    reg [10:0] x;
    reg [9:0]  y;

    // 1-second timer and color rotation phase
    reg [26:0] sec_cnt;
    reg [1:0]  sec_phase;
    reg [1:0]  frame_phase;

    assign pixel_valid = enable;
    assign sof         = enable && (x == 11'd0) && (y == 10'd0);
    assign eol         = enable && (x == H_RES - 1);

    // 1-second counter (runs continuously once enabled)
    always @(posedge clk) begin
        if (rst) begin
            sec_cnt   <= 27'd0;
            sec_phase <= 2'd0;
        end else if (enable) begin
            if (sec_cnt == CLK_FREQ_HZ - 1) begin
                sec_cnt   <= 27'd0;
                sec_phase <= sec_phase + 2'd1;
            end else begin
                sec_cnt <= sec_cnt + 27'd1;
            end
        end
    end

    // Pixel coordinate counters + frame-aligned phase latch
    always @(posedge clk) begin
        if (rst) begin
            x           <= 11'd0;
            y           <= 10'd0;
            frame_phase <= 2'd0;
        end else if (enable && ready) begin
            if (x == H_RES - 1) begin
                x <= 11'd0;
                if (y == V_RES - 1) begin
                    y           <= 10'd0;
                    frame_phase <= sec_phase; // Update colors only on frame boundary
                end else begin
                    y <= y + 10'd1;
                end
            end else begin
                x <= x + 11'd1;
            end
        end
    end

    // Quadrant mapping (clockwise: TL=0, TR=1, BR=2, BL=3)
    reg [1:0] quad_idx;
    always @(*) begin
        if (y < HALF_V)
            quad_idx = (x < HALF_H) ? 2'd0 : 2'd1;
        else
            quad_idx = (x < HALF_H) ? 2'd3 : 2'd2;
    end

    // Color lookup with 2-bit wrap-around rotation
    wire [1:0] color_sel = quad_idx + frame_phase;

    always @(*) begin
        case (color_sel)
            2'd0:    pixel_rgb = COLOR_RED;
            2'd1:    pixel_rgb = COLOR_GREEN;
            2'd2:    pixel_rgb = COLOR_BLUE;
            default: pixel_rgb = COLOR_PINK;
        endcase
    end

endmodule