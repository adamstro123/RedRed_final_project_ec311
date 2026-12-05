`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 12/04/2026 09:36:42 PM
// Design Name: 
// Module Name: tb_frames_loader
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


module tb_frames_loader;

    reg clk = 0;
    reg reset = 1;
    reg [7:0] sd_byte = 0;
    reg sd_byte_valid = 0;
    reg word_ready = 0;

    wire sd_byte_ready;
    wire word_valid;
    wire [127:0] data_word;
  
    frames_loader dut ( .clk(clk),.reset (reset),  .sd_byte(sd_byte),.sd_byte_valid (sd_byte_valid),.word_ready(word_ready),.sd_byte_ready(sd_byte_ready),
        .word_valid(word_valid),   .data_word(data_word)   );

    always #5 clk = ~clk;

    initial begin

        @(negedge clk);
        reset = 0;
        sd_byte_valid = 1;

        sd_byte = 8'd11;

        @(negedge clk);
        sd_byte = 8'd22;
        @(negedge clk);
        sd_byte = 8'd33;
        @(negedge clk);
        sd_byte = 8'd44;
        @(negedge clk);
        sd_byte = 8'd55;
        @(negedge clk);
        sd_byte_valid = 0;
        
        #10;
        
        $finish;
    end
 endmodule
    
