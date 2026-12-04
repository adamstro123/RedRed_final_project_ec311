`timescale 1ns / 1ps

module vga_output #(
    parameter integer TEST_PATTERN = 0  // Set to 1 to bypass BRAM/DDR2 and test VGA directly
)(
    input  wire         clk_74MHz25,
    input  wire         locked,
    input  wire         reset,

    // BRAM Port B interface
    output wire         bram_clkb,
    output wire         bram_enb,
    output reg  [8:0]   bram_addrb,
    input  wire [127:0] bram_doutb,

    // Status to DDR2 controller
    output wire [15:0]  vga_y,
    output reg          vga_frame_done,

    // VGA pins
    output reg  [3:0]   red,
    output reg  [3:0]   green,
    output reg  [3:0]   blue,
    output reg          hsync,
    output reg          vsync
);
    wire clock_vga = clk_74MHz25;

    assign bram_clkb = clock_vga;
    assign bram_enb  = 1'b1;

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

    reg [15:0]  c_horizontal = 16'd0;
    reg [15:0]  c_vertical   = 16'd0;
    reg [1:0]   line_slot    = 2'd0; // 0, 1, 2
    reg [6:0]   word_idx     = 7'd0; // 0..127
    reg [3:0]   px_in_word   = 4'd0; // 0..9
    reg [107:0] px_shift     = 108'd0;

    assign vga_y = c_vertical;

    wire video_enabled = (c_horizontal < H_VISIBLE+10) && (c_vertical < V_VISIBLE);
    wire [8:0] line_base = (line_slot == 2'd0) ? 9'd0   :
                           (line_slot == 2'd1) ? 9'd128 : 9'd256;
    // REMOVED: next_slot and next_base helper wires (no longer needed)

    // Horizontal & vertical counters + BRAM Port B address prefetch (1-cycle BRAM latency)
    always @(posedge clock_vga) begin
        if (reset || !locked) begin
            c_horizontal   <= 16'd0;
            c_vertical     <= 16'd0;
            line_slot      <= 2'd0;
            word_idx       <= 7'd0;
            px_in_word     <= 4'd0;
            bram_addrb     <= 9'd0;
            vga_frame_done <= 1'b0;
        end else begin
            vga_frame_done <= 1'b0;

            if (c_horizontal == H_TOTAL - 1) begin
                c_horizontal <= 16'd0;
                word_idx     <= 7'd0;
                px_in_word   <= 4'd0;
                if (c_vertical == V_TOTAL - 1) begin
                    c_vertical <= 16'd0;
                    line_slot  <= 2'd0;
                    bram_addrb <= 9'd0; // ADDED: Reset BRAM address to word 0 at frame wrap-around
                end else begin
                    c_vertical <= c_vertical + 16'd1;
                    if (c_vertical == V_VISIBLE - 1)
                        vga_frame_done <= 1'b1;
                    if (c_vertical < V_VISIBLE) begin // CHANGED: Expanded to block to prefetch BRAM address
                        line_slot  <= (line_slot == 2'd2) ? 2'd0 : (line_slot + 2'd1);
                        bram_addrb <= (line_slot == 2'd2) ? 9'd0   : // ADDED: Prefetch word 0 of upcoming line 1 cycle early
                                      (line_slot == 2'd0) ? 9'd128 : 9'd256; // ADDED: Matches 1-cycle BRAM latency so pixel 0 is ready at c_horizontal == 0
                    end
                end
            end else begin
                c_horizontal <= c_horizontal + 16'd1;

                if (video_enabled) begin // CHANGED: Moved pixel/word address progression inside the else branch of H_TOTAL - 1
                    if (px_in_word == 4'd8) begin
                        bram_addrb <= line_base + {2'd0, word_idx} + 9'd1;
                    end
                    if (px_in_word == 4'd9) begin
                        px_in_word <= 4'd0;
                        word_idx   <= word_idx + 7'd1;
                    end else begin
                        px_in_word <= px_in_word + 4'd1;
                    end
                end
            end
            // REMOVED: Separate `if (c_horizontal == H_TOTAL - 2)` prefetch block (caused 2-cycle offset)
        end
    end

    // Sync (active-high for 720p60) & RGB output driver
    always @(posedge clock_vga) begin
        if (reset || !locked) begin
            hsync    <= 1'b0;
            vsync    <= 1'b0;
            red      <= 4'd0;
            green    <= 4'd0;
            blue     <= 4'd0;
            px_shift <= 108'd0;
        end else begin
            // CEA-861 / VESA 1280x720@60Hz uses POSITIVE sync polarity
            hsync <= ((H_VISIBLE + H_FRONT <= c_horizontal) &&
                      (c_horizontal < H_VISIBLE + H_FRONT + H_SYNC));
            vsync <= ((V_VISIBLE + V_FRONT <= c_vertical) &&
                      (c_vertical < V_VISIBLE + V_FRONT + V_SYNC));

            if (video_enabled) begin
                if (TEST_PATTERN != 0) begin
                    red   <= c_horizontal[9:6];
                    green <= c_vertical[8:5];
                    blue  <= c_horizontal[7:4] ^ c_vertical[7:4];
                end else if (px_in_word == 4'd0) begin
                    red      <= bram_doutb[11:8];
                    green    <= bram_doutb[7:4];
                    blue     <= bram_doutb[3:0];
                    px_shift <= bram_doutb[119:12];
                end else begin
                    red      <= px_shift[11:8];
                    green    <= px_shift[7:4];
                    blue     <= px_shift[3:0];
                    px_shift <= {12'd0, px_shift[107:12]};
                end
            end else begin
                red   <= 4'd0;
                green <= 4'd0;
                blue  <= 4'd0;
            end
        end
    end
endmodule

