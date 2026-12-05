`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 12/04/2026 08:36:46 PM
// Design Name: 
// Module Name: frames_loader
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


module frames_loader(
input wire clk,
input wire reset,
input wire [7:0] sd_byte,
input wire sd_byte_valid,
input  wire word_ready,
output wire sd_byte_ready,
output wire word_valid,


output reg [127:0] data_word );// 16 bytes for one DDR2 write
reg [4:0] byte_count;   // Number of bytes collected, from 0 to 16


assign sd_byte_ready = !reset && (byte_count < 16);// checking if there is more space for anothe rbyte 
assign word_valid =!reset && (byte_count==16);// 1 word collected

always @(posedge clk) begin
    if (reset) begin
        data_word  <= 128'd0;
        byte_count <= 5'd0;
    end 
        else if (word_valid && word_ready) begin
            byte_count <= 5'd0;
   end
        else if (sd_byte_valid && sd_byte_ready) begin
        data_word[byte_count * 8 +: 8] <= sd_byte;
        byte_count <= byte_count + 1'b1;
    end
end
endmodule
