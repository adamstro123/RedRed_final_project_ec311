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
                if (pixel_valid && ready && (x == 16'd0) && (y == 16'd0))
                    next_step <= 1'b0;
            end
        end
    end

    // Single solid color per frame, advancing once per second
    always @(*) begin
        case (frame_id[2:0])
            3'd0:    pixel_rgb = 12'hF64; // Coral orange
            3'd1:    pixel_rgb = 12'h1B9; // Deep teal
            3'd2:    pixel_rgb = 12'hFA0; // Warm gold
            3'd3:    pixel_rgb = 12'h84F; // Electric violet
            3'd4:    pixel_rgb = 12'h3E8; // Mint green
            3'd5:    pixel_rgb = 12'hD14; // Crimson
            3'd6:    pixel_rgb = 12'h4AF; // Sky blue
            default: pixel_rgb = 12'hFB7; // Peach amber
        endcase
    end

    assign pixel_valid = enable && !rst;
    assign sof = pixel_valid && (x == 16'd0) && (y == 16'd0);
    assign eol = pixel_valid && (x == H_RES - 16'd1);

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
