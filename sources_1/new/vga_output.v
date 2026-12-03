`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 11/13/2026 06:35:59 PM
// Design Name: 
// Module Name: vga_output
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module vga_output(
    input wire clock_100mhz,
    input wire reset,
    
    output reg [3:0] red,
    output reg [3:0] green,
    output reg [3:0] blue,
    output reg hsync,
    output reg vsync,
    
    output wire TB_VGA_CLOCK
    );
    
    
    wire clock_vga;
    wire locked;
    
    assign TB_VGA_CLOCK = clock_vga;    
    
    //reg sync_pulse = 1'b1; //what
    
    
    clk_wiz_0 c0(.reset(reset), .clk_in1(clock_100mhz), .clk_out1(clock_vga), .locked(locked));
    
    reg [15:0] c_horizontal = 4'd000;
    reg [15:0] c_vertical = 4'd000;
    
    //temporary colors
    
    reg [3:0] red_data = 4'b1111;
    reg [3:0] green_data = 4'b1111;
    reg [3:0] blue_data = 4'b0000;
    
    
    reg [31:0] counter = 0;
    
    always @(posedge clock_100mhz) begin
    
        counter <= counter + 1;
        if(counter > 50_000_000) begin
            counter <= 0;
            //red_data <= red_data + 8'd19;
            //green_data <= green_data + 4'd7;
            //blue_data <= blue_data + 8'd89;
        
        end
    end
    
    localparam H_VISIBLE = 1280;
    localparam H_FRONT   = 110;
    localparam H_SYNC    = 40;
    localparam H_BACK    = 220;
    localparam H_TOTAL   = 1650;
    
    localparam V_VISIBLE = 720;
    localparam V_FRONT   = 5;
    localparam V_SYNC    = 5;
    localparam V_BACK    = 20;
    localparam V_TOTAL   = 750; 
    
    wire video_enabled = ((c_horizontal < H_VISIBLE) && (c_vertical < V_VISIBLE)); //whenever not porched

    
    //counting logic
    always @(posedge clock_vga) begin
        if (reset || !locked) begin
            c_horizontal <= 10'd0;
            c_vertical   <= 10'd0;
        end else begin
            if (c_horizontal == H_TOTAL - 1) begin
                c_horizontal <= 10'd0;
                if (c_vertical == V_TOTAL - 1) begin
                    c_vertical <= 10'd0;
                end else begin
                    c_vertical <= c_vertical + 10'd1;
                end
            end else begin
                c_horizontal <= c_horizontal + 10'd1;
            end
        end
    end
    
    //vsync driver
    always @(posedge clock_vga) begin
        if(reset || !locked) begin
            hsync <= 1'b1;
            vsync <= 1'b1;
            red   <= 4'b0000;
            green <= 4'b0000;
            blue  <= 4'b0000;
        end
        else begin
            hsync <= ~((H_VISIBLE + H_FRONT <= c_horizontal) && (c_horizontal < H_VISIBLE + H_FRONT + H_SYNC ));
            vsync <= ~((V_VISIBLE + V_FRONT <= c_vertical) && (c_vertical < V_VISIBLE + V_FRONT + V_SYNC));
            
            red <= video_enabled ? (red_data) : (4'b0000);
            green <= video_enabled ? (green_data) : (4'b0000);
            blue <= video_enabled ? (blue_data) : (4'b0000);
            
        end 
    end

endmodule
