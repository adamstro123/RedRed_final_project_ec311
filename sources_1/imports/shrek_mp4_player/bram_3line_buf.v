`timescale 1ns / 1ps

module bram_3line_buf #(
    parameter integer DATA_WIDTH = 128,
    parameter integer DEPTH      = 512,
    parameter integer ADDR_WIDTH = 9
)(
    // Port A: Write (DDR2 read side)
    input  wire                  clka,
    input  wire                  wea,
    input  wire [ADDR_WIDTH-1:0] addra,
    input  wire [DATA_WIDTH-1:0] dina,

    // Port B: Read (vga_output side)
    input  wire                  clkb,
    input  wire                  enb,
    input  wire [ADDR_WIDTH-1:0] addrb,
    output wire  [DATA_WIDTH-1:0] doutb
);
    wire [0:0] wea_vec = {wea};

    vga_buffer u_vga_buffer (
        .clka  (clka),
        .wea   (wea_vec),
        .addra (addra),
        .dina  (dina),
        .clkb  (clkb),
        .enb   (enb),
        .addrb (addrb),
        .doutb (doutb)
    );
endmodule