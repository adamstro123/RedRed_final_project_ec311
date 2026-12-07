`timescale 1ns / 1ps

module yuv420_to_rgb444_adapter #(
    parameter integer H_RES = 1280,
    parameter integer V_RES = 720
)(
    input  wire        clk,
    input  wire        rst,
    input  wire        enable,

    // Decoded YCbCr stream from mpeg2_decode
    input  wire [7:0]  dec_y,
    input  wire [7:0]  dec_cb,
    input  wire [7:0]  dec_cr,
    input  wire        dec_valid,
    output wire        dec_ready,
    input  wire [11:0] dec_width,
    input  wire [11:0] dec_height,

    // To ddr2_triple_buf_ctrl
    output reg  [11:0] px_rgb,
    output reg         px_valid,
    output reg         px_sof,
    input  wire        px_ready
);

    reg [10:0] out_x = 11'd0;
    reg [9:0]  out_y = 10'd0;

    wire [10:0] act_w = (dec_width  == 12'd0 || dec_width  > H_RES[11:0]) ? H_RES[10:0] : dec_width[10:0];
    wire [9:0]  act_h = (dec_height == 12'd0 || dec_height > V_RES[11:0]) ? V_RES[9:0]  : dec_height[9:0];

    wire [10:0] x_min = (H_RES[10:0] - act_w) >> 1;
    wire [10:0] x_max = x_min + act_w;
    wire [9:0]  y_min = (V_RES[9:0]  - act_h) >> 1;
    wire [9:0]  y_max = y_min + act_h;

    wire in_active_box = (out_x >= x_min) && (out_x < x_max) &&
                         (out_y >= y_min) && (out_y < y_max);

    // BT.601 YCbCr -> RGB integer conversion
    wire signed [9:0]  c_val = $signed({2'b00, dec_y})  - 10'sd16;
    wire signed [9:0]  d_val = $signed({2'b00, dec_cb}) - 10'sd128;
    wire signed [9:0]  e_val = $signed({2'b00, dec_cr}) - 10'sd128;

    wire signed [19:0] r_raw = (20'sd298 * c_val + 20'sd409 * e_val + 20'sd128) >>> 8;
    wire signed [19:0] g_raw = (20'sd298 * c_val - 20'sd100 * d_val - 20'sd208 * e_val + 20'sd128) >>> 8;
    wire signed [19:0] b_raw = (20'sd298 * c_val + 20'sd516 * d_val + 20'sd128) >>> 8;

    wire [7:0] r_8 = r_raw[19] ? 8'd0 : (|r_raw[18:8] ? 8'd255 : r_raw[7:0]);
    wire [7:0] g_8 = g_raw[19] ? 8'd0 : (|g_raw[18:8] ? 8'd255 : g_raw[7:0]);
    wire [7:0] b_8 = b_raw[19] ? 8'd0 : (|b_raw[18:8] ? 8'd255 : b_raw[7:0]);

    wire can_advance = !px_valid || px_ready;
    wire data_avail  = !in_active_box || dec_valid;

    assign dec_ready = enable && !rst && in_active_box && can_advance;

    always @(posedge clk) begin
        if (rst) begin
            out_x    <= 11'd0;
            out_y    <= 10'd0;
            px_rgb   <= 12'd0;
            px_valid <= 1'b0;
            px_sof   <= 1'b0;
        end else if (enable) begin
            if (px_valid && px_ready) begin
                px_valid <= 1'b0;
                px_sof   <= 1'b0;
            end

            if (can_advance && data_avail) begin
                px_rgb   <= in_active_box ? {r_8[7:4], g_8[7:4], b_8[7:4]} : 12'h000;
                px_valid <= 1'b1;
                px_sof   <= (out_x == 11'd0) && (out_y == 10'd0);

                if (out_x == H_RES - 1) begin
                    out_x <= 11'd0;
                    out_y <= (out_y == V_RES - 1) ? 10'd0 : (out_y + 10'd1);
                end else begin
                    out_x <= out_x + 11'd1;
                end
            end
        end
    end

endmodule