`timescale 1ns / 1ps

module mpeg2_decode (
    input  wire         clk,
    input  wire         rst,

    // 128-bit packed MPEG-2 Video ES input from frames_loader
    input  wire [127:0] bs_data,
    input  wire         bs_valid,
    output wire         bs_ready,

    // Decoded YCbCr raster pixel stream
    output reg  [7:0]   y_out,
    output reg  [7:0]   cb_out,
    output reg  [7:0]   cr_out,
    output reg          px_valid,
    input  wire         px_ready,
    output reg  [11:0]  img_width,
    output reg  [11:0]  img_height
);

    // ------------------------------------------------------------------------
    // 1. 128-bit Word -> 40-bit MSB-First Bitstream Shifter
    // ------------------------------------------------------------------------
    reg [127:0] word_reg    = 128'd0;
    reg         word_loaded = 1'b0;
    reg [3:0]   byte_idx    = 4'd0;
    reg [39:0]  bit_buf     = 40'd0;
    reg [5:0]   bits_avail  = 6'd0;

    assign bs_ready = !rst && !word_loaded;

    wire [7:0] next_bs_byte  = word_reg[byte_idx * 8 +: 8];
    wire       can_fill_byte = word_loaded && (bits_avail <= 6'd32);

    // ------------------------------------------------------------------------
    // 2. ISO/IEC 13818-2 Zigzag Scan, Alternate Scan & Intra Quantizer Matrix
    // ------------------------------------------------------------------------
    function [5:0] zigzag_map(input [5:0] idx);
        begin
            case (idx)
                6'd0:  zigzag_map = 6'd0;   6'd1:  zigzag_map = 6'd1;
                6'd2:  zigzag_map = 6'd8;   6'd3:  zigzag_map = 6'd16;
                6'd4:  zigzag_map = 6'd9;   6'd5:  zigzag_map = 6'd2;
                6'd6:  zigzag_map = 6'd3;   6'd7:  zigzag_map = 6'd10;
                6'd8:  zigzag_map = 6'd17;  6'd9:  zigzag_map = 6'd24;
                6'd10: zigzag_map = 6'd32;  6'd11: zigzag_map = 6'd25;
                6'd12: zigzag_map = 6'd18;  6'd13: zigzag_map = 6'd11;
                6'd14: zigzag_map = 6'd4;   6'd15: zigzag_map = 6'd5;
                6'd16: zigzag_map = 6'd12;  6'd17: zigzag_map = 6'd19;
                6'd18: zigzag_map = 6'd26;  6'd19: zigzag_map = 6'd33;
                6'd20: zigzag_map = 6'd40;  6'd21: zigzag_map = 6'd48;
                6'd22: zigzag_map = 6'd41;  6'd23: zigzag_map = 6'd34;
                6'd24: zigzag_map = 6'd27;  6'd25: zigzag_map = 6'd20;
                6'd26: zigzag_map = 6'd13;  6'd27: zigzag_map = 6'd6;
                6'd28: zigzag_map = 6'd7;   6'd29: zigzag_map = 6'd14;
                6'd30: zigzag_map = 6'd21;  6'd31: zigzag_map = 6'd28;
                6'd32: zigzag_map = 6'd35;  6'd33: zigzag_map = 6'd42;
                6'd34: zigzag_map = 6'd49;  6'd35: zigzag_map = 6'd56;
                6'd36: zigzag_map = 6'd57;  6'd37: zigzag_map = 6'd50;
                6'd38: zigzag_map = 6'd43;  6'd39: zigzag_map = 6'd36;
                6'd40: zigzag_map = 6'd29;  6'd41: zigzag_map = 6'd22;
                6'd42: zigzag_map = 6'd15;  6'd43: zigzag_map = 6'd23;
                6'd44: zigzag_map = 6'd30;  6'd45: zigzag_map = 6'd37;
                6'd46: zigzag_map = 6'd44;  6'd47: zigzag_map = 6'd51;
                6'd48: zigzag_map = 6'd58;  6'd49: zigzag_map = 6'd59;
                6'd50: zigzag_map = 6'd52;  6'd51: zigzag_map = 6'd45;
                6'd52: zigzag_map = 6'd38;  6'd53: zigzag_map = 6'd31;
                6'd54: zigzag_map = 6'd39;  6'd55: zigzag_map = 6'd46;
                6'd56: zigzag_map = 6'd53;  6'd57: zigzag_map = 6'd60;
                6'd58: zigzag_map = 6'd61;  6'd59: zigzag_map = 6'd54;
                6'd60: zigzag_map = 6'd47;  6'd61: zigzag_map = 6'd55;
                6'd62: zigzag_map = 6'd62;  default: zigzag_map = 6'd63;
            endcase
        end
    endfunction

    // ISO/IEC 13818-2 Table 7-1 Alternate Scan Order
    function [5:0] alt_scan_map(input [5:0] idx);
        begin
            case (idx)
                6'd0:  alt_scan_map = 6'd0;   6'd1:  alt_scan_map = 6'd8;
                6'd2:  alt_scan_map = 6'd16;  6'd3:  alt_scan_map = 6'd24;
                6'd4:  alt_scan_map = 6'd1;   6'd5:  alt_scan_map = 6'd9;
                6'd6:  alt_scan_map = 6'd32;  6'd7:  alt_scan_map = 6'd40;
                6'd8:  alt_scan_map = 6'd17;  6'd9:  alt_scan_map = 6'd25;
                6'd10: alt_scan_map = 6'd48;  6'd11: alt_scan_map = 6'd56;
                6'd12: alt_scan_map = 6'd33;  6'd13: alt_scan_map = 6'd41;
                6'd14: alt_scan_map = 6'd49;  6'd15: alt_scan_map = 6'd57;
                6'd16: alt_scan_map = 6'd2;   6'd17: alt_scan_map = 6'd10;
                6'd18: alt_scan_map = 6'd18;  6'd19: alt_scan_map = 6'd26;
                6'd20: alt_scan_map = 6'd3;   6'd21: alt_scan_map = 6'd11;
                6'd22: alt_scan_map = 6'd34;  6'd23: alt_scan_map = 6'd42;
                6'd24: alt_scan_map = 6'd19;  6'd25: alt_scan_map = 6'd27;
                6'd26: alt_scan_map = 6'd50;  6'd27: alt_scan_map = 6'd58;
                6'd28: alt_scan_map = 6'd35;  6'd29: alt_scan_map = 6'd43;
                6'd30: alt_scan_map = 6'd51;  6'd31: alt_scan_map = 6'd59;
                6'd32: alt_scan_map = 6'd4;   6'd33: alt_scan_map = 6'd12;
                6'd34: alt_scan_map = 6'd20;  6'd35: alt_scan_map = 6'd28;
                6'd36: alt_scan_map = 6'd5;   6'd37: alt_scan_map = 6'd13;
                6'd38: alt_scan_map = 6'd36;  6'd39: alt_scan_map = 6'd44;
                6'd40: alt_scan_map = 6'd21;  6'd41: alt_scan_map = 6'd29;
                6'd42: alt_scan_map = 6'd52;  6'd43: alt_scan_map = 6'd60;
                6'd44: alt_scan_map = 6'd37;  6'd45: alt_scan_map = 6'd45;
                6'd46: alt_scan_map = 6'd53;  6'd47: alt_scan_map = 6'd61;
                6'd48: alt_scan_map = 6'd6;   6'd49: alt_scan_map = 6'd14;
                6'd50: alt_scan_map = 6'd22;  6'd51: alt_scan_map = 6'd30;
                6'd52: alt_scan_map = 6'd38;  6'd53: alt_scan_map = 6'd46;
                6'd54: alt_scan_map = 6'd54;  6'd55: alt_scan_map = 6'd62;
                6'd56: alt_scan_map = 6'd7;   6'd57: alt_scan_map = 6'd15;
                6'd58: alt_scan_map = 6'd23;  6'd59: alt_scan_map = 6'd31;
                6'd60: alt_scan_map = 6'd39;  6'd61: alt_scan_map = 6'd47;
                6'd62: alt_scan_map = 6'd55;  default: alt_scan_map = 6'd63;
            endcase
        end
    endfunction

    function [7:0] default_intra_qmat(input [5:0] scan_idx);
        begin
            case (scan_idx)
                6'd0:  default_intra_qmat = 8'd8;
                6'd1, 6'd2: default_intra_qmat = 8'd16;
                6'd3, 6'd4, 6'd5: default_intra_qmat = 8'd19;
                6'd6, 6'd7, 6'd8, 6'd9: default_intra_qmat = 8'd22;
                6'd10, 6'd11, 6'd12, 6'd13, 6'd14: default_intra_qmat = 8'd26;
                6'd15, 6'd16, 6'd17, 6'd18, 6'd19, 6'd20: default_intra_qmat = 8'd27;
                6'd21, 6'd22, 6'd23, 6'd24, 6'd25, 6'd26, 6'd27: default_intra_qmat = 8'd29;
                6'd28, 6'd29, 6'd30, 6'd31, 6'd32, 6'd33, 6'd34, 6'd35: default_intra_qmat = 8'd34;
                6'd36, 6'd37, 6'd38, 6'd39, 6'd40, 6'd41, 6'd42: default_intra_qmat = 8'd37;
                6'd43, 6'd44, 6'd45, 6'd46, 6'd47, 6'd48: default_intra_qmat = 8'd38;
                6'd49, 6'd50, 6'd51, 6'd52, 6'd53: default_intra_qmat = 8'd40;
                6'd54, 6'd55, 6'd56, 6'd57: default_intra_qmat = 8'd48;
                6'd58, 6'd59, 6'd60: default_intra_qmat = 8'd58;
                6'd61, 6'd62: default_intra_qmat = 8'd69;
                default: default_intra_qmat = 8'd83;
            endcase
        end
    endfunction

    function [6:0] nl_quant_scale(input [4:0] code);
        begin
            case (code)
                5'd1:  nl_quant_scale = 7'd1;   5'd2:  nl_quant_scale = 7'd2;
                5'd3:  nl_quant_scale = 7'd3;   5'd4:  nl_quant_scale = 7'd4;
                5'd5:  nl_quant_scale = 7'd5;   5'd6:  nl_quant_scale = 7'd6;
                5'd7:  nl_quant_scale = 7'd7;   5'd8:  nl_quant_scale = 7'd8;
                5'd9:  nl_quant_scale = 7'd10;  5'd10: nl_quant_scale = 7'd12;
                5'd11: nl_quant_scale = 7'd14;  5'd12: nl_quant_scale = 7'd16;
                5'd13: nl_quant_scale = 7'd18;  5'd14: nl_quant_scale = 7'd20;
                5'd15: nl_quant_scale = 7'd22;  5'd16: nl_quant_scale = 7'd24;
                5'd17: nl_quant_scale = 7'd28;  5'd18: nl_quant_scale = 7'd32;
                5'd19: nl_quant_scale = 7'd36;  5'd20: nl_quant_scale = 7'd40;
                5'd21: nl_quant_scale = 7'd44;  5'd22: nl_quant_scale = 7'd48;
                5'd23: nl_quant_scale = 7'd52;  5'd24: nl_quant_scale = 7'd56;
                5'd25: nl_quant_scale = 7'd64;  5'd26: nl_quant_scale = 7'd72;
                5'd27: nl_quant_scale = 7'd80;  5'd28: nl_quant_scale = 7'd88;
                5'd29: nl_quant_scale = 7'd96;  5'd30: nl_quant_scale = 7'd104;
                default: nl_quant_scale = 7'd112;
            endcase
        end
    endfunction

    // ------------------------------------------------------------------------
    // 3. Combinational VLC Decoders (Full ISO/IEC 13818-2 Tables B.1, B.10, B.12-B.15)
    // ------------------------------------------------------------------------
    function [11:0] vlc_mb_addr_inc(input [23:0] b);
        begin
            if (b[23])                           vlc_mb_addr_inc = {1'b1, 5'd1,  6'd1};
            else if (b[23:21] == 3'b011)         vlc_mb_addr_inc = {1'b1, 5'd3,  6'd2};
            else if (b[23:21] == 3'b010)         vlc_mb_addr_inc = {1'b1, 5'd3,  6'd3};
            else if (b[23:20] == 4'b0011)        vlc_mb_addr_inc = {1'b1, 5'd4,  6'd4};
            else if (b[23:20] == 4'b0010)        vlc_mb_addr_inc = {1'b1, 5'd4,  6'd5};
            else if (b[23:19] == 5'b00011)       vlc_mb_addr_inc = {1'b1, 5'd5,  6'd6};
            else if (b[23:19] == 5'b00010)       vlc_mb_addr_inc = {1'b1, 5'd5,  6'd7};
            else if (b[23:17] == 7'b0000111)     vlc_mb_addr_inc = {1'b1, 5'd7,  6'd8};
            else if (b[23:17] == 7'b0000110)     vlc_mb_addr_inc = {1'b1, 5'd7,  6'd9};
            else if (b[23:16] == 8'b00001011)    vlc_mb_addr_inc = {1'b1, 5'd8,  6'd10};
            else if (b[23:16] == 8'b00001010)    vlc_mb_addr_inc = {1'b1, 5'd8,  6'd11};
            else if (b[23:16] == 8'b00001001)    vlc_mb_addr_inc = {1'b1, 5'd8,  6'd12};
            else if (b[23:16] == 8'b00001000)    vlc_mb_addr_inc = {1'b1, 5'd8,  6'd13};
            else if (b[23:16] == 8'b00000111)    vlc_mb_addr_inc = {1'b1, 5'd8,  6'd14};
            else if (b[23:16] == 8'b00000110)    vlc_mb_addr_inc = {1'b1, 5'd8,  6'd15};
            else if (b[23:13] == 11'b00000001111) vlc_mb_addr_inc = {1'b1, 5'd11, 6'd0};
            else if (b[23:13] == 11'b00000001000) vlc_mb_addr_inc = {1'b1, 5'd11, 6'd33};
            else                                 vlc_mb_addr_inc = {1'b0, 5'd1,  6'd0};
        end
    endfunction

    // ISO/IEC 13818-2 Table B.10 Motion Code bit length (for concealment MVs)
    function [4:0] vlc_motion_code_len(input [15:0] b);
        begin
            if      (b[15])                      vlc_motion_code_len = 5'd1;
            else if (b[15:14] == 2'b01)          vlc_motion_code_len = 5'd3;
            else if (b[15:13] == 3'b001)         vlc_motion_code_len = 5'd4;
            else if (b[15:12] == 4'b0001)        vlc_motion_code_len = 5'd5;
            else if (b[15:10] == 6'b000011)      vlc_motion_code_len = 5'd7;
            else if (b[15:10] == 6'b000010)      vlc_motion_code_len = 5'd7;
            else if (b[15:9]  == 7'b0000011)     vlc_motion_code_len = 5'd8;
            else if (b[15:9]  == 7'b0000010)     vlc_motion_code_len = 5'd8;
            else if (b[15:8]  == 8'b00000011)    vlc_motion_code_len = 5'd9;
            else if (b[15:8]  == 8'b00000010)    vlc_motion_code_len = 5'd9;
            else if (b[15:7]  == 9'b000000011)   vlc_motion_code_len = 5'd10;
            else if (b[15:6]  == 10'b0000000101) vlc_motion_code_len = 5'd11;
            else if (b[15:6]  == 10'b0000000100) vlc_motion_code_len = 5'd11;
            else if (b[15:5]  == 11'b00000000111)vlc_motion_code_len = 5'd12;
            else if (b[15:5]  == 11'b00000000110)vlc_motion_code_len = 5'd12;
            else if (b[15:5]  == 11'b00000000101)vlc_motion_code_len = 5'd12;
            else                                 vlc_motion_code_len = 5'd12;
        end
    endfunction

    function [7:0] vlc_dc_size_lum(input [15:0] b);
        begin
            if      (b[15:13] == 3'b100)       vlc_dc_size_lum = {4'd3, 4'd0};
            else if (b[15:14] == 2'b00)        vlc_dc_size_lum = {4'd2, 4'd1};
            else if (b[15:14] == 2'b01)        vlc_dc_size_lum = {4'd2, 4'd2};
            else if (b[15:13] == 3'b101)       vlc_dc_size_lum = {4'd3, 4'd3};
            else if (b[15:13] == 3'b110)       vlc_dc_size_lum = {4'd3, 4'd4};
            else if (b[15:12] == 4'b1110)      vlc_dc_size_lum = {4'd4, 4'd5};
            else if (b[15:11] == 5'b11110)     vlc_dc_size_lum = {4'd5, 4'd6};
            else if (b[15:10] == 6'b111110)    vlc_dc_size_lum = {4'd6, 4'd7};
            else if (b[15:9]  == 7'b1111110)   vlc_dc_size_lum = {4'd7, 4'd8};
            else if (b[15:8]  == 8'b11111110)  vlc_dc_size_lum = {4'd8, 4'd9};
            else if (b[15:7]  == 9'b111111110) vlc_dc_size_lum = {4'd9, 4'd10};
            else                               vlc_dc_size_lum = {4'd9, 4'd11};
        end
    endfunction

    function [7:0] vlc_dc_size_chr(input [15:0] b);
        begin
            if      (b[15:14] == 2'b00)         vlc_dc_size_chr = {4'd2, 4'd0};
            else if (b[15:14] == 2'b01)         vlc_dc_size_chr = {4'd2, 4'd1};
            else if (b[15:14] == 2'b10)         vlc_dc_size_chr = {4'd2, 4'd2};
            else if (b[15:13] == 3'b110)        vlc_dc_size_chr = {4'd3, 4'd3};
            else if (b[15:12] == 4'b1110)       vlc_dc_size_chr = {4'd4, 4'd4};
            else if (b[15:11] == 5'b11110)      vlc_dc_size_chr = {4'd5, 4'd5};
            else if (b[15:10] == 6'b111110)     vlc_dc_size_chr = {4'd6, 4'd6};
            else if (b[15:9]  == 7'b1111110)    vlc_dc_size_chr = {4'd7, 4'd7};
            else if (b[15:8]  == 8'b11111110)   vlc_dc_size_chr = {4'd8, 4'd8};
            else if (b[15:7]  == 9'b111111110)  vlc_dc_size_chr = {4'd9, 4'd9};
            else if (b[15:6]  == 10'b1111111110) vlc_dc_size_chr = {4'd10, 4'd10};
            else                                vlc_dc_size_chr = {4'd10, 4'd11};
        end
    endfunction

    // Output format: {is_eob, is_esc, len[4:0], run[5:0], level[5:0], sign}
    function [19:0] vlc_ac_coeff(input [23:0] b, input use_table_b15);
        begin
            // Default: End of Block
            vlc_ac_coeff = use_table_b15 ? {1'b1, 1'b0, 5'd4, 6'd0, 6'd0, 1'b0} :
                                           {1'b1, 1'b0, 5'd2, 6'd0, 6'd0, 1'b0};

            if (b[23:16] == 8'h00) begin
                // Extended 14-, 15-, 16-, and 17-bit codes (identical in Table B.14 & B.15)
                if (b[15]) begin
                    // 14-bit codes: 0000 0000 1xxx xs (b[15]=1, b[14:11]=xxxx, sign=b[10], len=14)
                    case (b[14:11])
                        4'b1010: vlc_ac_coeff = {1'b0, 1'b0, 5'd14, 6'd0,  6'd12, b[10]};
                        4'b1001: vlc_ac_coeff = {1'b0, 1'b0, 5'd14, 6'd0,  6'd13, b[10]};
                        4'b1000: vlc_ac_coeff = {1'b0, 1'b0, 5'd14, 6'd0,  6'd14, b[10]};
                        4'b0111: vlc_ac_coeff = {1'b0, 1'b0, 5'd14, 6'd0,  6'd15, b[10]};
                        4'b0110: vlc_ac_coeff = {1'b0, 1'b0, 5'd14, 6'd1,  6'd6,  b[10]};
                        4'b0101: vlc_ac_coeff = {1'b0, 1'b0, 5'd14, 6'd1,  6'd7,  b[10]};
                        4'b0100: vlc_ac_coeff = {1'b0, 1'b0, 5'd14, 6'd2,  6'd5,  b[10]};
                        4'b0011: vlc_ac_coeff = {1'b0, 1'b0, 5'd14, 6'd3,  6'd4,  b[10]};
                        4'b0010: vlc_ac_coeff = {1'b0, 1'b0, 5'd14, 6'd9,  6'd2,  b[10]};
                        4'b0001: vlc_ac_coeff = {1'b0, 1'b0, 5'd14, 6'd10, 6'd2,  b[10]};
                        4'b1111: vlc_ac_coeff = {1'b0, 1'b0, 5'd14, 6'd22, 6'd1,  b[10]};
                        4'b1110: vlc_ac_coeff = {1'b0, 1'b0, 5'd14, 6'd23, 6'd1,  b[10]};
                        4'b1101: vlc_ac_coeff = {1'b0, 1'b0, 5'd14, 6'd24, 6'd1,  b[10]};
                        4'b1100: vlc_ac_coeff = {1'b0, 1'b0, 5'd14, 6'd25, 6'd1,  b[10]};
                        4'b1011: vlc_ac_coeff = {1'b0, 1'b0, 5'd14, 6'd26, 6'd1,  b[10]};
                        default: vlc_ac_coeff = {1'b0, 1'b0, 5'd14, 6'd27, 6'd1,  b[10]};
                    endcase
                end else if (b[14]) begin
                    // 15-bit codes: 0000 0000 01xx xxs (run = 0, level = 16..31, sign = b[9], len = 15)
                    vlc_ac_coeff = {1'b0, 1'b0, 5'd15, 6'd0, {2'd0, ~b[13:10]} + 6'd16, b[9]};
                end else if (b[13]) begin
                    // 16-bit codes: 0000 0000 001x xxxs (sign = b[8], len = 16)
                    case (b[12:9])
                        4'b1111: vlc_ac_coeff = {1'b0, 1'b0, 5'd16, 6'd0, 6'd32, b[8]};
                        4'b1110: vlc_ac_coeff = {1'b0, 1'b0, 5'd16, 6'd0, 6'd33, b[8]};
                        4'b1101: vlc_ac_coeff = {1'b0, 1'b0, 5'd16, 6'd0, 6'd34, b[8]};
                        4'b1100: vlc_ac_coeff = {1'b0, 1'b0, 5'd16, 6'd0, 6'd35, b[8]};
                        4'b1011: vlc_ac_coeff = {1'b0, 1'b0, 5'd16, 6'd0, 6'd36, b[8]};
                        4'b1010: vlc_ac_coeff = {1'b0, 1'b0, 5'd16, 6'd0, 6'd37, b[8]};
                        4'b1001: vlc_ac_coeff = {1'b0, 1'b0, 5'd16, 6'd0, 6'd38, b[8]};
                        4'b1000: vlc_ac_coeff = {1'b0, 1'b0, 5'd16, 6'd0, 6'd39, b[8]};
                        4'b0111: vlc_ac_coeff = {1'b0, 1'b0, 5'd16, 6'd0, 6'd40, b[8]};
                        4'b0110: vlc_ac_coeff = {1'b0, 1'b0, 5'd16, 6'd1, 6'd8,  b[8]};
                        4'b0101: vlc_ac_coeff = {1'b0, 1'b0, 5'd16, 6'd1, 6'd9,  b[8]};
                        4'b0100: vlc_ac_coeff = {1'b0, 1'b0, 5'd16, 6'd1, 6'd10, b[8]};
                        4'b0011: vlc_ac_coeff = {1'b0, 1'b0, 5'd16, 6'd1, 6'd11, b[8]};
                        4'b0010: vlc_ac_coeff = {1'b0, 1'b0, 5'd16, 6'd1, 6'd12, b[8]};
                        4'b0001: vlc_ac_coeff = {1'b0, 1'b0, 5'd16, 6'd1, 6'd13, b[8]};
                        default: vlc_ac_coeff = {1'b0, 1'b0, 5'd16, 6'd1, 6'd14, b[8]};
                    endcase
                end else if (b[12]) begin
                    // 17-bit codes: 0000 0000 0001 xxxxs (sign = b[7], len = 17)
                    case (b[11:8])
                        4'b1111: vlc_ac_coeff = {1'b0, 1'b0, 5'd17, 6'd1,  6'd15, b[7]};
                        4'b1110: vlc_ac_coeff = {1'b0, 1'b0, 5'd17, 6'd1,  6'd16, b[7]};
                        4'b1101: vlc_ac_coeff = {1'b0, 1'b0, 5'd17, 6'd1,  6'd17, b[7]};
                        4'b1100: vlc_ac_coeff = {1'b0, 1'b0, 5'd17, 6'd1,  6'd18, b[7]};
                        4'b1011: vlc_ac_coeff = {1'b0, 1'b0, 5'd17, 6'd6,  6'd3,  b[7]};
                        4'b1010: vlc_ac_coeff = {1'b0, 1'b0, 5'd17, 6'd11, 6'd2,  b[7]};
                        4'b1001: vlc_ac_coeff = {1'b0, 1'b0, 5'd17, 6'd12, 6'd2,  b[7]};
                        4'b1000: vlc_ac_coeff = {1'b0, 1'b0, 5'd17, 6'd13, 6'd2,  b[7]};
                        4'b0111: vlc_ac_coeff = {1'b0, 1'b0, 5'd17, 6'd14, 6'd2,  b[7]};
                        4'b0110: vlc_ac_coeff = {1'b0, 1'b0, 5'd17, 6'd15, 6'd2,  b[7]};
                        4'b0101: vlc_ac_coeff = {1'b0, 1'b0, 5'd17, 6'd16, 6'd2,  b[7]};
                        4'b0100: vlc_ac_coeff = {1'b0, 1'b0, 5'd17, 6'd17, 6'd2,  b[7]};
                        4'b0011: vlc_ac_coeff = {1'b0, 1'b0, 5'd17, 6'd28, 6'd1,  b[7]};
                        4'b0010: vlc_ac_coeff = {1'b0, 1'b0, 5'd17, 6'd29, 6'd1,  b[7]};
                        4'b0001: vlc_ac_coeff = {1'b0, 1'b0, 5'd17, 6'd30, 6'd1,  b[7]};
                        default: vlc_ac_coeff = {1'b0, 1'b0, 5'd17, 6'd31, 6'd1,  b[7]};
                    endcase
                end
            end else if (b[23:16] == 8'h01) begin
                // 13-bit codes: 0000 0001 xxxx s (sign = b[11], len = 13, identical in B.14 & B.15)
                case (b[15:12])
                    4'b1101: vlc_ac_coeff = {1'b0, 1'b0, 5'd13, 6'd0,  6'd8,  b[11]};
                    4'b1000: vlc_ac_coeff = {1'b0, 1'b0, 5'd13, 6'd0,  6'd9,  b[11]};
                    4'b0011: vlc_ac_coeff = {1'b0, 1'b0, 5'd13, 6'd0,  6'd10, b[11]};
                    4'b0000: vlc_ac_coeff = {1'b0, 1'b0, 5'd13, 6'd0,  6'd11, b[11]};
                    4'b1011: vlc_ac_coeff = {1'b0, 1'b0, 5'd13, 6'd1,  6'd5,  b[11]};
                    4'b0100: vlc_ac_coeff = {1'b0, 1'b0, 5'd13, 6'd2,  6'd4,  b[11]};
                    4'b1100: vlc_ac_coeff = {1'b0, 1'b0, 5'd13, 6'd3,  6'd3,  b[11]};
                    4'b0010: vlc_ac_coeff = {1'b0, 1'b0, 5'd13, 6'd4,  6'd3,  b[11]};
                    4'b1110: vlc_ac_coeff = {1'b0, 1'b0, 5'd13, 6'd6,  6'd2,  b[11]};
                    4'b0101: vlc_ac_coeff = {1'b0, 1'b0, 5'd13, 6'd7,  6'd2,  b[11]};
                    4'b0001: vlc_ac_coeff = {1'b0, 1'b0, 5'd13, 6'd8,  6'd2,  b[11]};
                    4'b1111: vlc_ac_coeff = {1'b0, 1'b0, 5'd13, 6'd17, 6'd1,  b[11]};
                    4'b1010: vlc_ac_coeff = {1'b0, 1'b0, 5'd13, 6'd18, 6'd1,  b[11]};
                    4'b1001: vlc_ac_coeff = {1'b0, 1'b0, 5'd13, 6'd19, 6'd1,  b[11]};
                    4'b0111: vlc_ac_coeff = {1'b0, 1'b0, 5'd13, 6'd20, 6'd1,  b[11]};
                    default: vlc_ac_coeff = {1'b0, 1'b0, 5'd13, 6'd21, 6'd1,  b[11]};
                endcase
            end else if (b[23:17] == 7'b0000001) begin
                // All eight 11-bit codes: 0000 001x xxs (sign = b[13], len = 11, identical in B.14 & B.15)
                case (b[16:14])
                    3'b010:  vlc_ac_coeff = {1'b0, 1'b0, 5'd11, 6'd0,  6'd7, b[13]};
                    3'b100:  vlc_ac_coeff = {1'b0, 1'b0, 5'd11, 6'd1,  6'd4, b[13]};
                    3'b011:  vlc_ac_coeff = {1'b0, 1'b0, 5'd11, 6'd2,  6'd3, b[13]};
                    3'b111:  vlc_ac_coeff = {1'b0, 1'b0, 5'd11, 6'd4,  6'd2, b[13]};
                    3'b001:  vlc_ac_coeff = {1'b0, 1'b0, 5'd11, 6'd5,  6'd2, b[13]};
                    3'b110:  vlc_ac_coeff = {1'b0, 1'b0, 5'd11, 6'd14, 6'd1, b[13]};
                    3'b101:  vlc_ac_coeff = {1'b0, 1'b0, 5'd11, 6'd15, 6'd1, b[13]};
                    default: vlc_ac_coeff = {1'b0, 1'b0, 5'd11, 6'd16, 6'd1, b[13]};
                endcase
            end else if (use_table_b15) begin
                // Table B.15 (2- to 9-bit codes)
                if      (b[23:20] == 4'b0110)        vlc_ac_coeff = {1'b1, 1'b0, 5'd4, 6'd0,  6'd0, 1'b0};
                else if (b[23:22] == 2'b10)          vlc_ac_coeff = {1'b0, 1'b0, 5'd3, 6'd0,  6'd1, b[21]};
                else if (b[23:21] == 3'b010)         vlc_ac_coeff = {1'b0, 1'b0, 5'd4, 6'd1,  6'd1, b[20]};
                else if (b[23:21] == 3'b110)         vlc_ac_coeff = {1'b0, 1'b0, 5'd4, 6'd0,  6'd2, b[20]};
                else if (b[23:19] == 5'b00101)       vlc_ac_coeff = {1'b0, 1'b0, 5'd6, 6'd2,  6'd1, b[18]};
                else if (b[23:20] == 4'b0111)        vlc_ac_coeff = {1'b0, 1'b0, 5'd5, 6'd0,  6'd3, b[19]};
                else if (b[23:19] == 5'b00111)       vlc_ac_coeff = {1'b0, 1'b0, 5'd6, 6'd3,  6'd1, b[18]};
                else if (b[23:19] == 5'b00110)       vlc_ac_coeff = {1'b0, 1'b0, 5'd6, 6'd4,  6'd1, b[18]};
                else if (b[23:18] == 6'b000110)      vlc_ac_coeff = {1'b0, 1'b0, 5'd7, 6'd1,  6'd2, b[17]};
                else if (b[23:18] == 6'b000111)      vlc_ac_coeff = {1'b0, 1'b0, 5'd7, 6'd5,  6'd1, b[17]};
                else if (b[23:18] == 6'b000101)      vlc_ac_coeff = {1'b0, 1'b0, 5'd7, 6'd6,  6'd1, b[17]};
                else if (b[23:18] == 6'b000100)      vlc_ac_coeff = {1'b0, 1'b0, 5'd7, 6'd7,  6'd1, b[17]};
                else if (b[23:19] == 5'b11100)       vlc_ac_coeff = {1'b0, 1'b0, 5'd6, 6'd0,  6'd4, b[18]};
                else if (b[23:17] == 7'b0000100)     vlc_ac_coeff = {1'b0, 1'b0, 5'd8, 6'd2,  6'd2, b[16]};
                else if (b[23:17] == 7'b0000111)     vlc_ac_coeff = {1'b0, 1'b0, 5'd8, 6'd8,  6'd1, b[16]};
                else if (b[23:17] == 7'b0000101)     vlc_ac_coeff = {1'b0, 1'b0, 5'd8, 6'd9,  6'd1, b[16]};
                else if (b[23:18] == 6'b000001)      vlc_ac_coeff = {1'b0, 1'b1, 5'd6, 6'd0,  6'd0, 1'b0};
                else if (b[23:19] == 5'b11101)       vlc_ac_coeff = {1'b0, 1'b0, 5'd6, 6'd0,  6'd5, b[18]};
                else if (b[23:17] == 7'b0000110)     vlc_ac_coeff = {1'b0, 1'b0, 5'd8, 6'd0,  6'd6, b[16]};
                else if (b[23:18] == 6'b111100)      vlc_ac_coeff = {1'b0, 1'b0, 5'd7, 6'd1,  6'd3, b[17]};
                else if (b[23:16] == 8'b00100100)    vlc_ac_coeff = {1'b0, 1'b0, 5'd9, 6'd3,  6'd2, b[15]};
                else if (b[23:18] == 6'b111101)      vlc_ac_coeff = {1'b0, 1'b0, 5'd7, 6'd10, 6'd1, b[17]};
                else if (b[23:16] == 8'b00100011)    vlc_ac_coeff = {1'b0, 1'b0, 5'd9, 6'd11, 6'd1, b[15]};
                else if (b[23:16] == 8'b00100010)    vlc_ac_coeff = {1'b0, 1'b0, 5'd9, 6'd12, 6'd1, b[15]};
                else if (b[23:16] == 8'b00100000)    vlc_ac_coeff = {1'b0, 1'b0, 5'd9, 6'd13, 6'd1, b[15]};
                else if (b[23:18] == 6'b111110)      vlc_ac_coeff = {1'b0, 1'b0, 5'd7, 6'd0,  6'd7, b[17]};
                else if (b[23:16] == 8'b00100110)    vlc_ac_coeff = {1'b0, 1'b0, 5'd9, 6'd1,  6'd4, b[15]};
                else if (b[23:16] == 8'b00100001)    vlc_ac_coeff = {1'b0, 1'b0, 5'd9, 6'd2,  6'd3, b[15]};
                else if (b[23:18] == 6'b111111)      vlc_ac_coeff = {1'b0, 1'b0, 5'd7, 6'd14, 6'd1, b[17]};
                else if (b[23:16] == 8'b00100111)    vlc_ac_coeff = {1'b0, 1'b0, 5'd9, 6'd15, 6'd1, b[15]};
                else if (b[23:16] == 8'b00100101)    vlc_ac_coeff = {1'b0, 1'b0, 5'd9, 6'd16, 6'd1, b[15]};
            end else begin
                // Table B.14 (2- to 9-bit codes)
                if      (b[23:22] == 2'b10)          vlc_ac_coeff = {1'b1, 1'b0, 5'd2, 6'd0,  6'd0, 1'b0};
                else if (b[23:22] == 2'b11)          vlc_ac_coeff = {1'b0, 1'b0, 5'd3, 6'd0,  6'd1, b[21]};
                else if (b[23:21] == 3'b011)         vlc_ac_coeff = {1'b0, 1'b0, 5'd4, 6'd1,  6'd1, b[20]};
                else if (b[23:20] == 4'b0100)        vlc_ac_coeff = {1'b0, 1'b0, 5'd5, 6'd0,  6'd2, b[19]};
                else if (b[23:20] == 4'b0101)        vlc_ac_coeff = {1'b0, 1'b0, 5'd5, 6'd2,  6'd1, b[19]};
                else if (b[23:19] == 5'b00101)       vlc_ac_coeff = {1'b0, 1'b0, 5'd6, 6'd0,  6'd3, b[18]};
                else if (b[23:19] == 5'b00111)       vlc_ac_coeff = {1'b0, 1'b0, 5'd6, 6'd3,  6'd1, b[18]};
                else if (b[23:19] == 5'b00110)       vlc_ac_coeff = {1'b0, 1'b0, 5'd6, 6'd4,  6'd1, b[18]};
                else if (b[23:18] == 6'b000110)      vlc_ac_coeff = {1'b0, 1'b0, 5'd7, 6'd1,  6'd2, b[17]};
                else if (b[23:18] == 6'b000111)      vlc_ac_coeff = {1'b0, 1'b0, 5'd7, 6'd5,  6'd1, b[17]};
                else if (b[23:18] == 6'b000101)      vlc_ac_coeff = {1'b0, 1'b0, 5'd7, 6'd6,  6'd1, b[17]};
                else if (b[23:18] == 6'b000100)      vlc_ac_coeff = {1'b0, 1'b0, 5'd7, 6'd7,  6'd1, b[17]};
                else if (b[23:17] == 7'b0000110)     vlc_ac_coeff = {1'b0, 1'b0, 5'd8, 6'd0,  6'd4, b[16]};
                else if (b[23:17] == 7'b0000100)     vlc_ac_coeff = {1'b0, 1'b0, 5'd8, 6'd2,  6'd2, b[16]};
                else if (b[23:17] == 7'b0000111)     vlc_ac_coeff = {1'b0, 1'b0, 5'd8, 6'd8,  6'd1, b[16]};
                else if (b[23:17] == 7'b0000101)     vlc_ac_coeff = {1'b0, 1'b0, 5'd8, 6'd9,  6'd1, b[16]};
                else if (b[23:18] == 6'b000001)      vlc_ac_coeff = {1'b0, 1'b1, 5'd6, 6'd0,  6'd0, 1'b0};
                else if (b[23:16] == 8'b00100110)    vlc_ac_coeff = {1'b0, 1'b0, 5'd9, 6'd0,  6'd5, b[15]};
                else if (b[23:16] == 8'b00100001)    vlc_ac_coeff = {1'b0, 1'b0, 5'd9, 6'd0,  6'd6, b[15]};
                else if (b[23:16] == 8'b00100101)    vlc_ac_coeff = {1'b0, 1'b0, 5'd9, 6'd1,  6'd3, b[15]};
                else if (b[23:16] == 8'b00100100)    vlc_ac_coeff = {1'b0, 1'b0, 5'd9, 6'd3,  6'd2, b[15]};
                else if (b[23:16] == 8'b00100111)    vlc_ac_coeff = {1'b0, 1'b0, 5'd9, 6'd10, 6'd1, b[15]};
                else if (b[23:16] == 8'b00100011)    vlc_ac_coeff = {1'b0, 1'b0, 5'd9, 6'd11, 6'd1, b[15]};
                else if (b[23:16] == 8'b00100010)    vlc_ac_coeff = {1'b0, 1'b0, 5'd9, 6'd12, 6'd1, b[15]};
                else if (b[23:16] == 8'b00100000)    vlc_ac_coeff = {1'b0, 1'b0, 5'd9, 6'd13, 6'd1, b[15]};
            end
        end
    endfunction

    // ------------------------------------------------------------------------
    // 4. Decoder State, Quant Matrices, 8x8 DCT/IDCT & Vivado BRAM Row Buffers
    // ------------------------------------------------------------------------
    localparam [4:0] ST_FIND_SC       = 5'd0,
                     ST_DISPATCH_SC   = 5'd1,
                     ST_SEQ_HDR_1     = 5'd2,
                     ST_SEQ_HDR_2     = 5'd3,
                     ST_SEQ_QMAT      = 5'd4,
                     ST_SEQ_NON_INTRA = 5'd5,
                     ST_EXT_HDR       = 5'd6,
                     ST_PIC_HDR       = 5'd7,
                     ST_SLICE_HDR     = 5'd8,
                     ST_SLICE_EXTRA   = 5'd9,
                     ST_MB_ADDR       = 5'd10,
                     ST_MB_TYPE       = 5'd11,
                     ST_MB_CMV        = 5'd12,
                     ST_BLK_CLEAR     = 5'd13,
                     ST_BLK_DC_SIZE   = 5'd14,
                     ST_BLK_DC_DIFF   = 5'd15,
                     ST_BLK_AC        = 5'd16,
                     ST_BLK_AC_ESC    = 5'd17,
                     ST_BLK_AC_DQ     = 5'd18,
                     ST_IDCT_ROW      = 5'd19,
                     ST_IDCT_COL      = 5'd20,
                     ST_STORE_BLK     = 5'd21,
                     ST_OUTPUT_PREF   = 5'd22,
                     ST_OUTPUT_ROW    = 5'd23;

    reg [4:0]  state                = ST_FIND_SC;
    reg [7:0]  sc_byte              = 8'd0;
    reg [6:0]  qmat_idx             = 7'd0;

    // Stored in RASTER order (0..63) so scan_addr indexes directly for both zigzag & alternate scan
    (* ram_style = "registers" *) reg [7:0] intra_qmat [0:63];

    // Sequence / Picture coding parameters
    reg [6:0]  mb_width             = 7'd80;
    reg [5:0]  mb_height            = 6'd45;
    reg [3:0]  f_code_00            = 4'd1;
    reg [3:0]  f_code_01            = 4'd1;
    reg [1:0]  intra_dc_precision   = 2'd0;
    reg [1:0]  picture_structure    = 2'b11;
    reg        frame_pred_frame_dct = 1'b1;
    reg        concealment_mv       = 1'b0;
    reg        q_scale_type         = 1'b0;
    reg        intra_vlc_format     = 1'b0;
    reg        alternate_scan       = 1'b0;
    reg        is_intra_pic         = 1'b0;

    // Slice / Macroblock / Block state
    reg [5:0]  mb_y                 = 6'd0;
    reg [6:0]  mb_x                 = 7'd0;
    reg        mb_field_dct         = 1'b0;
    reg [1:0]  cmv_step             = 2'd0;
    reg [6:0]  quant_scale          = 7'd16;
    reg signed [11:0] dc_pred_y     = 12'sd128;
    reg signed [11:0] dc_pred_cb    = 12'sd128;
    reg signed [11:0] dc_pred_cr    = 12'sd128;

    reg [2:0]  blk_idx              = 3'd0;
    reg [5:0]  scan_pos             = 6'd0;
    reg [3:0]  dc_size_reg          = 4'd0;
    reg [5:0]  z_idx_reg            = 6'd0;
    reg signed [11:0] ac_lvl_reg    = 12'sd0;
    reg        coeff_parity         = 1'b0;

    // 8x8 Coefficient & Wide IDCT Scratchpads (explicitly registers, overflow-safe)
    (* ram_style = "registers" *) reg signed [11:0] dct_blk  [0:63];
    (* ram_style = "registers" *) reg signed [18:0] idct_tmp [0:63];
    (* ram_style = "registers" *) reg [7:0]         px_blk   [0:63];
    reg [2:0]  idct_rc              = 3'd0;
    reg [5:0]  clr_idx              = 6'd0;

    // ------------------------------------------------------------------------
    // Vivado Block Memory Generator IP Instances (Y: 32768x8, Cb/Cr: 8192x8)
    // ------------------------------------------------------------------------
    reg  [3:0]  rd_y    = 4'd0;
    reg  [10:0] rd_x    = 11'd0;
    reg  [14:0] out_cnt = 15'd0;

    wire [7:0]  bram_wr_data = px_blk[clr_idx];
    wire        do_store_wr  = (state == ST_STORE_BLK) && (mb_x < 7'd80);

    // Frame DCT writes rows sequentially (0..7 top, 8..15 bottom);
    // Field DCT interleaves even rows (blk 0,1) and odd rows (blk 2,3).
    wire [3:0]  y_blk_row = mb_field_dct ? {clr_idx[5:3], blk_idx[1]} :
                                           {blk_idx[1], clr_idx[5:3]};
    wire [0:0]  y_wea     = {do_store_wr && (blk_idx <= 3'd3)};
    wire [14:0] y_addra   = {y_blk_row, mb_x, blk_idx[0], clr_idx[2:0]};
    wire [14:0] y_addrb   = {rd_y, rd_x};
    wire [7:0]  y_doutb;

    wire [0:0]  cb_wea    = {do_store_wr && (blk_idx == 3'd4)};
    wire [0:0]  cr_wea    = {do_store_wr && (blk_idx == 3'd5)};
    wire [12:0] c_addra   = {clr_idx[5:3], mb_x, clr_idx[2:0]};
    wire [12:0] c_addrb   = {rd_y[3:1], rd_x[10:1]};
    wire [7:0]  cb_doutb;
    wire [7:0]  cr_doutb;

    wire        bram_enb  = (state == ST_OUTPUT_PREF) ||
                            ((state == ST_OUTPUT_ROW) && (!px_valid || px_ready));

    mpeg2_y_bram u_y_bram (
        .clka  (clk),
        .wea   (y_wea),
        .addra (y_addra),
        .dina  (bram_wr_data),
        .clkb  (clk),
        .enb   (bram_enb),
        .addrb (y_addrb),
        .doutb (y_doutb)
    );

    mpeg2_c_bram u_cb_bram (
        .clka  (clk),
        .wea   (cb_wea),
        .addra (c_addra),
        .dina  (bram_wr_data),
        .clkb  (clk),
        .enb   (bram_enb),
        .addrb (c_addrb),
        .doutb (cb_doutb)
    );

    mpeg2_c_bram u_cr_bram (
        .clka  (clk),
        .wea   (cr_wea),
        .addra (c_addra),
        .dina  (bram_wr_data),
        .clkb  (clk),
        .enb   (bram_enb),
        .addrb (c_addrb),
        .doutb (cr_doutb)
    );

    // Combinational VLC lookups
    wire [11:0] mb_inc_dec   = vlc_mb_addr_inc(bit_buf[39:16]);
    wire [4:0]  cmv_mc_len   = vlc_motion_code_len(bit_buf[39:24]);
    wire [3:0]  cmv_fcode    = (cmv_step == 2'd0) ? f_code_00 : f_code_01;
    wire [3:0]  cmv_res_bits = (bit_buf[39] || (cmv_fcode <= 4'd1)) ? 4'd0 : (cmv_fcode - 4'd1);
    wire [7:0]  dc_sz_dec    = (blk_idx < 3'd4) ? vlc_dc_size_lum(bit_buf[39:24]) :
                                                  vlc_dc_size_chr(bit_buf[39:24]);
    wire [19:0] ac_dec       = vlc_ac_coeff(bit_buf[39:16], intra_vlc_format);
    wire        has_dct_type = (picture_structure == 2'b11) && !frame_pred_frame_dct;
    wire [5:0]  scan_addr    = alternate_scan ? alt_scan_map(z_idx_reg) : zigzag_map(z_idx_reg);

    // 1D 8-Point Integer IDCT Combinational Datapath (19-bit input, 31-bit internal)
    wire signed [18:0] x0 = (state == ST_IDCT_ROW) ? {{7{dct_blk[{idct_rc, 3'd0}][11]}}, dct_blk[{idct_rc, 3'd0}]} : idct_tmp[{3'd0, idct_rc}];
    wire signed [18:0] x1 = (state == ST_IDCT_ROW) ? {{7{dct_blk[{idct_rc, 3'd1}][11]}}, dct_blk[{idct_rc, 3'd1}]} : idct_tmp[{3'd1, idct_rc}];
    wire signed [18:0] x2 = (state == ST_IDCT_ROW) ? {{7{dct_blk[{idct_rc, 3'd2}][11]}}, dct_blk[{idct_rc, 3'd2}]} : idct_tmp[{3'd2, idct_rc}];
    wire signed [18:0] x3 = (state == ST_IDCT_ROW) ? {{7{dct_blk[{idct_rc, 3'd3}][11]}}, dct_blk[{idct_rc, 3'd3}]} : idct_tmp[{3'd3, idct_rc}];
    wire signed [18:0] x4 = (state == ST_IDCT_ROW) ? {{7{dct_blk[{idct_rc, 3'd4}][11]}}, dct_blk[{idct_rc, 3'd4}]} : idct_tmp[{3'd4, idct_rc}];
    wire signed [18:0] x5 = (state == ST_IDCT_ROW) ? {{7{dct_blk[{idct_rc, 3'd5}][11]}}, dct_blk[{idct_rc, 3'd5}]} : idct_tmp[{3'd5, idct_rc}];
    wire signed [18:0] x6 = (state == ST_IDCT_ROW) ? {{7{dct_blk[{idct_rc, 3'd6}][11]}}, dct_blk[{idct_rc, 3'd6}]} : idct_tmp[{3'd6, idct_rc}];
    wire signed [18:0] x7 = (state == ST_IDCT_ROW) ? {{7{dct_blk[{idct_rc, 3'd7}][11]}}, dct_blk[{idct_rc, 3'd7}]} : idct_tmp[{3'd7, idct_rc}];

    wire signed [30:0] e0 = 31'sd724 * (x0 + x4);
    wire signed [30:0] e1 = 31'sd724 * (x0 - x4);
    wire signed [30:0] e2 = 31'sd946 * x2 + 31'sd392 * x6;
    wire signed [30:0] e3 = 31'sd392 * x2 - 31'sd946 * x6;

    wire signed [30:0] t0 = e0 + e2;
    wire signed [30:0] t1 = e1 + e3;
    wire signed [30:0] t2 = e1 - e3;
    wire signed [30:0] t3 = e0 - e2;

    wire signed [30:0] o0 = 31'sd1004 * x1 + 31'sd851 * x3 + 31'sd569 * x5 + 31'sd200 * x7;
    wire signed [30:0] o1 = 31'sd851  * x1 - 31'sd200 * x3 - 31'sd1004* x5 - 31'sd569 * x7;
    wire signed [30:0] o2 = 31'sd569  * x1 - 31'sd1004* x3 + 31'sd200 * x5 + 31'sd851 * x7;
    wire signed [30:0] o3 = 31'sd200  * x1 - 31'sd569 * x3 + 31'sd851 * x5 - 31'sd1004* x7;

    wire signed [30:0] y_idct [0:7];
    assign y_idct[0] = t0 + o0;
    assign y_idct[1] = t1 + o1;
    assign y_idct[2] = t2 + o2;
    assign y_idct[3] = t3 + o3;
    assign y_idct[4] = t3 - o3;
    assign y_idct[5] = t2 - o2;
    assign y_idct[6] = t1 - o1;
    assign y_idct[7] = t0 - o0;

    function [7:0] clamp_u8(input signed [30:0] val);
        reg signed [17:0] shifted;
        begin
            shifted = (val + 31'sd8192) >>> 14;
            if (shifted[17])
                clamp_u8 = 8'd0;
            else if (|shifted[16:8])
                clamp_u8 = 8'd255;
            else
                clamp_u8 = shifted[7:0];
        end
    endfunction

    reg [5:0]         consume_n;
    reg signed [11:0] dc_diff;
    reg signed [11:0] new_dc;
    reg signed [14:0] dc_scaled;
    reg signed [11:0] dc_dequant;
    reg [11:0]        ac_abs;
    reg [23:0]        dq_mag;
    reg signed [11:0] dq_clamped;

    integer k;
    initial begin
        for (k = 0; k < 64; k = k + 1)
            intra_qmat[zigzag_map(k[5:0])] = default_intra_qmat(k[5:0]);
    end

    always @(posedge clk) begin
        if (rst) begin
            word_reg             <= 128'd0;
            word_loaded          <= 1'b0;
            byte_idx             <= 4'd0;
            bit_buf              <= 40'd0;
            bits_avail           <= 6'd0;
            state                <= ST_FIND_SC;
            img_width            <= 12'd1280;
            img_height           <= 12'd720;
            mb_width             <= 7'd80;
            mb_height            <= 6'd45;
            f_code_00            <= 4'd1;
            f_code_01            <= 4'd1;
            intra_dc_precision   <= 2'd0;
            picture_structure    <= 2'b11;
            frame_pred_frame_dct <= 1'b1;
            concealment_mv       <= 1'b0;
            q_scale_type         <= 1'b0;
            intra_vlc_format     <= 1'b0;
            alternate_scan       <= 1'b0;
            is_intra_pic         <= 1'b0;
            mb_y                 <= 6'd0;
            mb_x                 <= 7'd0;
            mb_field_dct         <= 1'b0;
            cmv_step             <= 2'd0;
            quant_scale          <= 7'd16;
            dc_pred_y            <= 12'sd128;
            dc_pred_cb           <= 12'sd128;
            dc_pred_cr           <= 12'sd128;
            blk_idx              <= 3'd0;
            scan_pos             <= 6'd0;
            z_idx_reg            <= 6'd0;
            ac_lvl_reg           <= 12'sd0;
            coeff_parity         <= 1'b0;
            rd_y                 <= 4'd0;
            rd_x                 <= 11'd0;
            out_cnt              <= 15'd0;
            y_out                <= 8'd0;
            cb_out               <= 8'd0;
            cr_out               <= 8'd0;
            px_valid             <= 1'b0;
        end else begin
            if (px_valid && px_ready)
                px_valid <= 1'b0;

            if (!word_loaded && bs_valid) begin
                word_reg    <= bs_data;
                word_loaded <= 1'b1;
                byte_idx    <= 4'd0;
            end

            consume_n = 6'd0;

            case (state)
                ST_FIND_SC: begin
                    if (bits_avail[2:0] != 3'd0) begin
                        consume_n = {3'd0, bits_avail[2:0]};
                    end else if (bits_avail >= 6'd32) begin
                        if (bit_buf[39:16] == 24'h000001) begin
                            sc_byte   <= bit_buf[15:8];
                            consume_n = 6'd32;
                            state     <= ST_DISPATCH_SC;
                        end else begin
                            consume_n = 6'd8;
                        end
                    end
                end

                ST_DISPATCH_SC: begin
                    if (sc_byte == 8'hB3) begin
                        state <= ST_SEQ_HDR_1;
                    end else if (sc_byte == 8'hB5) begin
                        state <= ST_EXT_HDR;
                    end else if (sc_byte == 8'h00) begin
                        state <= ST_PIC_HDR;
                    end else if (sc_byte >= 8'h01 && sc_byte <= 8'hAF) begin
                        if (is_intra_pic) begin
                            mb_y  <= sc_byte[5:0] - 6'd1;
                            mb_x  <= 7'd0;
                            state <= ST_SLICE_HDR;
                        end else begin
                            state <= ST_FIND_SC;
                        end
                    end else begin
                        state <= ST_FIND_SC;
                    end
                end

                ST_SEQ_HDR_1: begin
                    if (bits_avail >= 6'd32) begin
                        img_width  <= bit_buf[39:28];
                        img_height <= bit_buf[27:16];
                        mb_width   <= (bit_buf[39:28] + 12'd15) >> 4;
                        mb_height  <= (bit_buf[27:16] + 12'd15) >> 4;
                        consume_n  = 6'd32;
                        state      <= ST_SEQ_HDR_2;
                    end
                end

                ST_SEQ_HDR_2: begin
                    if (bits_avail >= 6'd31) begin
                        qmat_idx  <= 7'd0;
                        consume_n = 6'd31;
                        if (bit_buf[9]) begin
                            state <= ST_SEQ_QMAT;
                        end else begin
                            for (k = 0; k < 64; k = k + 1)
                                intra_qmat[zigzag_map(k[5:0])] <= default_intra_qmat(k[5:0]);
                            state <= ST_SEQ_NON_INTRA;
                        end
                    end
                end

                ST_SEQ_QMAT: begin
                    if (bits_avail >= 6'd8) begin
                        intra_qmat[zigzag_map(qmat_idx[5:0])] <= bit_buf[39:32];
                        consume_n = 6'd8;
                        if (qmat_idx == 7'd63)
                            state <= ST_SEQ_NON_INTRA;
                        else
                            qmat_idx <= qmat_idx + 7'd1;
                    end
                end

                ST_SEQ_NON_INTRA: begin
                    if (bits_avail >= 6'd1) begin
                        consume_n = 6'd1;
                        state     <= ST_FIND_SC;
                    end
                end

                // Parse full 34-bit picture_coding_extension()
                ST_EXT_HDR: begin
                    if (bits_avail >= 6'd34) begin
                        if (bit_buf[39:36] == 4'h8) begin
                            f_code_00            <= bit_buf[35:32];
                            f_code_01            <= bit_buf[31:28];
                            intra_dc_precision   <= bit_buf[19:18];
                            picture_structure    <= bit_buf[17:16];
                            frame_pred_frame_dct <= bit_buf[14];
                            concealment_mv       <= bit_buf[13];
                            q_scale_type         <= bit_buf[12];
                            intra_vlc_format     <= bit_buf[11];
                            alternate_scan       <= bit_buf[10];
                        end
                        consume_n = 6'd34;
                        state     <= ST_FIND_SC;
                    end
                end

                ST_PIC_HDR: begin
                    if (bits_avail >= 6'd29) begin
                        is_intra_pic <= (bit_buf[29:27] == 3'd1);
                        dc_pred_y    <= 12'sd128 <<< intra_dc_precision;
                        dc_pred_cb   <= 12'sd128 <<< intra_dc_precision;
                        dc_pred_cr   <= 12'sd128 <<< intra_dc_precision;
                        consume_n    = 6'd29;
                        state        <= ST_FIND_SC;
                    end
                end

                ST_SLICE_HDR: begin
                    if (bits_avail >= 6'd5) begin
                        quant_scale <= q_scale_type ? nl_quant_scale(bit_buf[39:35]) :
                                                      {1'b0, bit_buf[39:35], 1'b0};
                        dc_pred_y   <= 12'sd128 <<< intra_dc_precision;
                        dc_pred_cb  <= 12'sd128 <<< intra_dc_precision;
                        dc_pred_cr  <= 12'sd128 <<< intra_dc_precision;
                        consume_n   = 6'd5;
                        state       <= ST_SLICE_EXTRA;
                    end
                end

                ST_SLICE_EXTRA: begin
                    if (bits_avail >= 6'd9) begin
                        if (bit_buf[39]) begin
                            consume_n = 6'd9;
                        end else begin
                            consume_n = 6'd1;
                            state     <= ST_MB_ADDR;
                        end
                    end
                end

                ST_MB_ADDR: begin
                    if (bits_avail >= 6'd24) begin
                        if (bit_buf[39:17] == 23'd0) begin
                            rd_y  <= 4'd0;
                            rd_x  <= 11'd0;
                            state <= ST_OUTPUT_PREF;
                        end else if (mb_inc_dec[11]) begin
                            consume_n = {1'b0, mb_inc_dec[10:6]};
                            if (mb_inc_dec[5:0] == 6'd33) begin
                                mb_x <= mb_x + 7'd33;
                            end else if (mb_inc_dec[5:0] != 6'd0) begin
                                mb_x  <= mb_x + {1'b0, mb_inc_dec[5:0]} - 7'd1;
                                state <= ST_MB_TYPE;
                            end
                        end else begin
                            rd_y  <= 4'd0;
                            rd_x  <= 11'd0;
                            state <= ST_OUTPUT_PREF;
                        end
                    end
                end

                // ISO/IEC 13818-2 Section 6.2.5: macroblock_type -> optional dct_type -> optional quantiser_scale_code
                ST_MB_TYPE: begin
                    if (bits_avail >= 6'd12) begin
                        blk_idx  <= 3'd0;
                        clr_idx  <= 6'd0;
                        cmv_step <= 2'd0;
                        if (bit_buf[39]) begin
                            mb_field_dct <= has_dct_type ? bit_buf[38] : 1'b0;
                            consume_n    = 6'd1 + {5'd0, has_dct_type};
                            state        <= concealment_mv ? ST_MB_CMV : ST_BLK_CLEAR;
                        end else if (bit_buf[39:38] == 2'b01) begin
                            mb_field_dct <= has_dct_type ? bit_buf[37] : 1'b0;
                            quant_scale  <= q_scale_type ?
                                            nl_quant_scale(bit_buf[(37 - {5'd0, has_dct_type}) -: 5]) :
                                            {1'b0, bit_buf[(37 - {5'd0, has_dct_type}) -: 5], 1'b0};
                            consume_n    = 6'd2 + {5'd0, has_dct_type} + 6'd5;
                            state        <= concealment_mv ? ST_MB_CMV : ST_BLK_CLEAR;
                        end else begin
                            rd_y  <= 4'd0;
                            rd_x  <= 11'd0;
                            state <= ST_OUTPUT_PREF;
                        end
                    end
                end

                // Parse optional concealment_motion_vectors (H motion_code, V motion_code, marker_bit)
                ST_MB_CMV: begin
                    if (cmv_step < 2'd2) begin
                        if (bits_avail >= 6'd26) begin
                            consume_n = {1'b0, cmv_mc_len} + {2'd0, cmv_res_bits};
                            cmv_step  <= cmv_step + 2'd1;
                        end
                    end else begin
                        if (bits_avail >= 6'd1) begin
                            consume_n = 6'd1; // marker_bit
                            state     <= ST_BLK_CLEAR;
                        end
                    end
                end

                ST_BLK_CLEAR: begin
                    dct_blk[clr_idx] <= 12'sd0;
                    coeff_parity     <= 1'b0;
                    if (clr_idx == 6'd63)
                        state <= ST_BLK_DC_SIZE;
                    else
                        clr_idx <= clr_idx + 6'd1;
                end

                ST_BLK_DC_SIZE: begin
                    if (bits_avail >= 6'd16) begin
                        consume_n   = {2'd0, dc_sz_dec[7:4]};
                        dc_size_reg <= dc_sz_dec[3:0];
                        state       <= ST_BLK_DC_DIFF;
                    end
                end

                ST_BLK_DC_DIFF: begin
                    if (bits_avail >= {2'd0, dc_size_reg}) begin
                        if (dc_size_reg == 4'd0) begin
                            dc_diff = 12'sd0;
                        end else if (bit_buf[39]) begin
                            dc_diff = $signed({1'b0, bit_buf[39 -: 11] >> (4'd11 - dc_size_reg)});
                        end else begin
                            dc_diff = $signed({1'b0, bit_buf[39 -: 11] >> (4'd11 - dc_size_reg)}) -
                                      ((12'sd1 <<< dc_size_reg) - 12'sd1);
                        end

                        if (blk_idx < 3'd4) begin
                            new_dc     = dc_pred_y + dc_diff;
                            dc_pred_y  <= new_dc;
                        end else if (blk_idx == 3'd4) begin
                            new_dc     = dc_pred_cb + dc_diff;
                            dc_pred_cb <= new_dc;
                        end else begin
                            new_dc     = dc_pred_cr + dc_diff;
                            dc_pred_cr <= new_dc;
                        end

                        // Clamp unsigned Intra DC to [0, 2047] so 2048 cannot wrap negative to black
                        dc_scaled = $signed({{3{new_dc[11]}}, new_dc}) <<< (2'd3 - intra_dc_precision);
                        if (dc_scaled < 15'sd0)
                            dc_dequant = 12'sd0;
                        else if (dc_scaled > 15'sd2047)
                            dc_dequant = 12'sd2047;
                        else
                            dc_dequant = dc_scaled[11:0];

                        dct_blk[0]   <= dc_dequant;
                        coeff_parity <= dc_dequant[0];
                        scan_pos     <= 6'd1;
                        consume_n    = {2'd0, dc_size_reg};
                        state        <= ST_BLK_AC;
                    end
                end

                ST_BLK_AC: begin
                    if (bits_avail >= 6'd24) begin
                        consume_n = {1'b0, ac_dec[17:13]};
                        if (ac_dec[19]) begin
                            // ISO/IEC 13818-2 Section 7.4.4 Intra IDCT Mismatch Control
                            if (!coeff_parity)
                                dct_blk[63] <= dct_blk[63] ^ 12'sd1;
                            idct_rc <= 3'd0;
                            state   <= ST_IDCT_ROW;
                        end else if (ac_dec[18]) begin
                            state <= ST_BLK_AC_ESC;
                        end else begin
                            z_idx_reg  <= scan_pos + ac_dec[12:7];
                            ac_lvl_reg <= ac_dec[0] ? -$signed({6'd0, ac_dec[6:1]}) :
                                                       $signed({6'd0, ac_dec[6:1]});
                            state      <= ST_BLK_AC_DQ;
                        end
                    end
                end

                ST_BLK_AC_ESC: begin
                    if (bits_avail >= 6'd18) begin
                        consume_n  = 6'd18;
                        z_idx_reg  <= scan_pos + bit_buf[39:34];
                        ac_lvl_reg <= $signed(bit_buf[33:22]);
                        state      <= ST_BLK_AC_DQ;
                    end
                end

                // ISO/IEC 13818-2 Section 7.4.2.1 Intra Dequantization (raster-indexed intra_qmat)
                ST_BLK_AC_DQ: begin
                    if (z_idx_reg <= 6'd63) begin
                        ac_abs = ac_lvl_reg[11] ? (~ac_lvl_reg + 12'd1) : ac_lvl_reg;
                        dq_mag = (24'd2 * {12'd0, ac_abs} * {16'd0, intra_qmat[scan_addr]} *
                                  {17'd0, quant_scale}) >> 5;
                        if (ac_lvl_reg[11])
                            dq_clamped = (dq_mag > 24'd2048) ? -12'sd2048 : -$signed(dq_mag[11:0]);
                        else
                            dq_clamped = (dq_mag > 24'd2047) ?  12'sd2047 :  $signed(dq_mag[11:0]);
                        dct_blk[scan_addr] <= dq_clamped;
                        coeff_parity       <= coeff_parity ^ dq_clamped[0];
                        scan_pos           <= z_idx_reg + 6'd1;
                        state              <= ST_BLK_AC;
                    end else begin
                        if (!coeff_parity)
                            dct_blk[63] <= dct_blk[63] ^ 12'sd1;
                        idct_rc <= 3'd0;
                        state   <= ST_IDCT_ROW;
                    end
                end

                ST_IDCT_ROW: begin
                    idct_tmp[{idct_rc, 3'd0}] <= (y_idct[0] + 31'sd128) >>> 8;
                    idct_tmp[{idct_rc, 3'd1}] <= (y_idct[1] + 31'sd128) >>> 8;
                    idct_tmp[{idct_rc, 3'd2}] <= (y_idct[2] + 31'sd128) >>> 8;
                    idct_tmp[{idct_rc, 3'd3}] <= (y_idct[3] + 31'sd128) >>> 8;
                    idct_tmp[{idct_rc, 3'd4}] <= (y_idct[4] + 31'sd128) >>> 8;
                    idct_tmp[{idct_rc, 3'd5}] <= (y_idct[5] + 31'sd128) >>> 8;
                    idct_tmp[{idct_rc, 3'd6}] <= (y_idct[6] + 31'sd128) >>> 8;
                    idct_tmp[{idct_rc, 3'd7}] <= (y_idct[7] + 31'sd128) >>> 8;
                    if (idct_rc == 3'd7) begin
                        idct_rc <= 3'd0;
                        state   <= ST_IDCT_COL;
                    end else begin
                        idct_rc <= idct_rc + 3'd1;
                    end
                end

                ST_IDCT_COL: begin
                    px_blk[{3'd0, idct_rc}] <= clamp_u8(y_idct[0]);
                    px_blk[{3'd1, idct_rc}] <= clamp_u8(y_idct[1]);
                    px_blk[{3'd2, idct_rc}] <= clamp_u8(y_idct[2]);
                    px_blk[{3'd3, idct_rc}] <= clamp_u8(y_idct[3]);
                    px_blk[{3'd4, idct_rc}] <= clamp_u8(y_idct[4]);
                    px_blk[{3'd5, idct_rc}] <= clamp_u8(y_idct[5]);
                    px_blk[{3'd6, idct_rc}] <= clamp_u8(y_idct[6]);
                    px_blk[{3'd7, idct_rc}] <= clamp_u8(y_idct[7]);
                    if (idct_rc == 3'd7) begin
                        clr_idx <= 6'd0;
                        state   <= ST_STORE_BLK;
                    end else begin
                        idct_rc <= idct_rc + 3'd1;
                    end
                end

                // Write 8x8 Spatial Block into BRAM Row Buffers (1 pixel/cycle)
                ST_STORE_BLK: begin
                    if (clr_idx == 6'd63) begin
                        if (blk_idx < 3'd5) begin
                            blk_idx <= blk_idx + 3'd1;
                            clr_idx <= 6'd0;
                            state   <= ST_BLK_CLEAR;
                        end else begin
                            mb_x <= mb_x + 7'd1;
                            if (mb_x + 7'd1 >= mb_width) begin
                                rd_y  <= 4'd0;
                                rd_x  <= 11'd0;
                                state <= ST_OUTPUT_PREF;
                            end else begin
                                state <= ST_MB_ADDR;
                            end
                        end
                    end else begin
                        clr_idx <= clr_idx + 6'd1;
                    end
                end

                // Prefetch pixel (0, 0) from BRAM (1-cycle read latency)
                ST_OUTPUT_PREF: begin
                    out_cnt <= 15'd0;
                    if (img_width <= 12'd1) begin
                        rd_x <= 11'd0;
                        rd_y <= 4'd1;
                    end else begin
                        rd_x <= 11'd1;
                        rd_y <= 4'd0;
                    end
                    state <= ST_OUTPUT_ROW;
                end

                // Stream 16 Raster Scanlines from BRAM with backpressure support
                ST_OUTPUT_ROW: begin
                    if (!px_valid || px_ready) begin
                        y_out    <= y_doutb;
                        cb_out   <= cb_doutb;
                        cr_out   <= cr_doutb;
                        px_valid <= 1'b1;

                        if (rd_x + 11'd1 >= img_width[10:0]) begin
                            rd_x <= 11'd0;
                            rd_y <= rd_y + 4'd1;
                        end else begin
                            rd_x <= rd_x + 11'd1;
                        end

                        if (out_cnt == ({img_width[10:0], 4'd0} - 15'd1)) begin
                            state <= ST_FIND_SC;
                        end else begin
                            out_cnt <= out_cnt + 15'd1;
                        end
                    end
                end

                default: state <= ST_FIND_SC;
            endcase

            if (can_fill_byte) begin
                bit_buf    <= (bit_buf << consume_n) |
                              ({32'd0, next_bs_byte} << (6'd32 - (bits_avail - consume_n)));
                bits_avail <= bits_avail - consume_n + 6'd8;
                if (byte_idx == 4'd15) begin
                    word_loaded <= 1'b0;
                    byte_idx    <= 4'd0;
                end else begin
                    byte_idx <= byte_idx + 4'd1;
                end
            end else if (consume_n != 6'd0) begin
                bit_buf    <= bit_buf << consume_n;
                bits_avail <= bits_avail - consume_n;
            end
        end
    end

endmodule