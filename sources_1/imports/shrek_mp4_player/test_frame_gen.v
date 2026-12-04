`timescale 1ns / 1ps

module test_frame_gen #(
    parameter integer H_RES       = 1280,
    parameter integer V_RES       = 720,
    parameter integer CLK_FREQ_HZ = 83_333_333 // w_ui_clk frequency
)(
    input  wire        clk,
    input  wire        rst,          // Active-high synchronous reset
    input  wire        enable,
    input  wire        ready,        // Backpressure from DDR2 controller
    output reg  [11:0] pixel_rgb,
    output wire        pixel_valid,
    output wire        sof,
    output wire        eol
);
    reg [15:0] x = 16'd0;
    reg [15:0] y = 16'd0;

    // 1-second tick counter
    reg [26:0] sec_cnt   = 27'd0;
    reg [7:0]  frame_id  = 8'd0;
    reg        next_step = 1'b0;

    always @(posedge clk) begin
        if (rst) begin
            sec_cnt   <= 27'd0;
            next_step <= 1'b0;
        end else begin
            if (sec_cnt == CLK_FREQ_HZ - 1) begin
                sec_cnt   <= 27'd0;
                next_step <= 1'b1;
            end else begin
                sec_cnt <= sec_cnt + 27'd1;
                // Clear flag once a new frame starts
                if (pixel_valid && ready && (x == 16'd0) && (y == 16'd0))
                    next_step <= 1'b0;
            end
        end
    end

    // Shift color bars by frame_id every second + moving block
    wire [2:0] bar_idx = ((x / 160) + frame_id[2:0]);
    wire [15:0] box_x  = 16'd80 + ({8'd0, frame_id[3:0]} * 16'd64);
    wire        in_box = (x >= box_x) && (x < box_x + 16'd120) &&
                         (y >= 16'd300) && (y < 16'd420);

    reg [11:0] bar_color;
    always @(*) begin
        case (bar_idx)
            3'd0: bar_color = 12'hFFF; // White
            3'd1: bar_color = 12'hFF0; // Yellow
            3'd2: bar_color = 12'h0FF; // Cyan
            3'd3: bar_color = 12'h0F0; // Green
            3'd4: bar_color = 12'hF0F; // Magenta
            3'd5: bar_color = 12'hF00; // Red
            3'd6: bar_color = 12'h00F; // Blue
            default: bar_color = 12'h222;
        endcase
    end

    assign pixel_valid = enable && !rst;
    assign sof = pixel_valid && (x == 16'd0) && (y == 16'd0);
    assign eol = pixel_valid && (x == H_RES - 16'd1);

    always @(*) begin
        if (in_box)
            pixel_rgb = 12'hF80;
        else
            pixel_rgb = bar_color;
    end

    always @(posedge clk) begin
        if (rst) begin
            x        <= 16'd0;
            y        <= 16'd0;
            frame_id <= 8'd0;
        end else if (pixel_valid && ready) begin
            if (x == H_RES - 16'd1) begin
                x <= 16'd0;
                if (y == V_RES - 16'd1) begin
                    y <= 16'd0;
                    if (next_step)
                        frame_id <= frame_id + 8'd1;
                end else begin
                    y <= y + 16'd1;
                end
            end else begin
                x <= x + 16'd1;
            end
        end
    end
endmodule