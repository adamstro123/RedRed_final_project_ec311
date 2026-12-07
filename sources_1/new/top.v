`timescale 1ns / 1ps

module top #(
    parameter integer DDR2_DQ_WIDTH  = 16,
    parameter integer DDR2_DQS_WIDTH = 2,
    parameter integer DDR2_ADR_WIDTH = 13,
    parameter integer DDR2_BA_WIDTH  = 3,
    parameter integer DDR2_DM_WIDTH  = 2,
    parameter integer APP_ADDR_WIDTH = 27,
    parameter integer APP_CMD_WIDTH  = 3,
    parameter integer APP_DATA_WIDTH = 128,
    parameter integer APP_MASK_WIDTH = 16
)(
    input  wire                        clock_100mhz, // 100 MHz board clock
    input  wire                        reset,        // Active-high user reset
    output wire [3:0]                  w_led,        // Status LEDs

    // MicroSD Card Physical Pins (Nexys A7 SPI Mode)
    output wire                        sd_reset,     // Card power enable (active-low)
    output wire                        sd_sck,       // SPI SCK
    output wire                        sd_cmd,       // SPI MOSI
    input  wire                        sd_dat0,      // SPI MISO (DAT[0])
    output wire                        sd_dat1,      // DAT[1] pull-up high
    output wire                        sd_dat2,      // DAT[2] pull-up high
    output wire                        sd_cs_n,      // SPI CS_n (DAT[3])

    // VGA outputs
    output wire [3:0]                  vga_red,
    output wire [3:0]                  vga_green,
    output wire [3:0]                  vga_blue,
    output wire                        vga_hsync,
    output wire                        vga_vsync,

    // DDR2 physical pins
    inout  wire [DDR2_DQ_WIDTH-1:0]    ddr2_dq,
    output wire [DDR2_DM_WIDTH-1:0]    ddr2_dm,
    inout  wire [DDR2_DQS_WIDTH-1:0]   ddr2_dqs_n,
    inout  wire [DDR2_DQS_WIDTH-1:0]   ddr2_dqs_p,
    output wire [DDR2_ADR_WIDTH-1:0]   ddr2_addr,
    output wire [0:0]                  ddr2_ck_p,
    output wire [0:0]                  ddr2_ck_n,
    output wire [DDR2_BA_WIDTH-1:0]    ddr2_ba,
    output wire                        ddr2_ras_n,
    output wire                        ddr2_cas_n,
    output wire                        ddr2_we_n,
    output wire [0:0]                  ddr2_cke,
    output wire [0:0]                  ddr2_odt,
    output wire [0:0]                  ddr2_cs_n
);

    // Unused SD data lines held high in SPI mode
    assign sd_dat1 = 1'b1;
    assign sd_dat2 = 1'b1;

    // ------------------------------------------------------------------------
    // MIG User Interface Wires (w_ui_clk domain)
    // ------------------------------------------------------------------------
    wire                      w_ui_clk;
    wire                      ui_clk_sync_rst;
    wire                      init_calib_complete;

    wire [APP_ADDR_WIDTH-1:0] app_addr;
    wire [APP_CMD_WIDTH-1:0]  app_cmd;
    wire                      app_en;
    wire [APP_DATA_WIDTH-1:0] app_wdf_data;
    wire                      app_wdf_end;
    wire                      app_wdf_wren;
    wire [APP_MASK_WIDTH-1:0] app_wdf_mask;
    wire [APP_DATA_WIDTH-1:0] app_rd_data;
    wire                      app_rd_data_valid;
    wire                      app_rdy;
    wire                      app_wdf_rdy;

    // ------------------------------------------------------------------------
    // Video Stream -> DDR2 Controller Wires (w_ui_clk domain)
    // ------------------------------------------------------------------------
    wire [11:0] px_rgb;
    wire        px_valid;
    wire        px_ready;
    wire        px_sof;

    // ------------------------------------------------------------------------
    // 3-Line BRAM Wires (Port A: w_ui_clk, Port B: clock_vga)
    // ------------------------------------------------------------------------
    wire         bram_wea;
    wire [8:0]   bram_addra;
    wire [127:0] bram_dina;

    wire         bram_clkb;
    wire         bram_enb;
    wire [8:0]   bram_addrb;
    wire [127:0] bram_doutb;

    // ------------------------------------------------------------------------
    // VGA -> DDR2 CDC Signals
    // ------------------------------------------------------------------------
    wire [15:0] vga_y_raw;
    wire        vga_frame_done_raw;

    reg frame_toggle_vga = 1'b0;
    always @(posedge bram_clkb) begin
        if (reset)
            frame_toggle_vga <= 1'b0;
        else if (vga_frame_done_raw)
            frame_toggle_vga <= ~frame_toggle_vga;
    end

    (* ASYNC_REG = "TRUE" *) reg frame_sync_1 = 1'b0;
    (* ASYNC_REG = "TRUE" *) reg frame_sync_2 = 1'b0;
    reg frame_sync_3 = 1'b0;

    always @(posedge w_ui_clk) begin
        if (ui_clk_sync_rst) begin
            frame_sync_1 <= 1'b0;
            frame_sync_2 <= 1'b0;
            frame_sync_3 <= 1'b0;
        end else begin
            frame_sync_1 <= frame_toggle_vga;
            frame_sync_2 <= frame_sync_1;
            frame_sync_3 <= frame_sync_2;
        end
    end

    wire vga_frame_done_pulse = frame_sync_2 ^ frame_sync_3;

    reg [9:0] vga_y_gray_vga = 10'd0;
    always @(posedge bram_clkb) begin
        if (reset)
            vga_y_gray_vga <= 10'd0;
        else
            vga_y_gray_vga <= vga_y_raw[9:0] ^ {1'b0, vga_y_raw[9:1]};
    end

    (* ASYNC_REG = "TRUE" *) reg [9:0] vga_y_gray_s1 = 10'd0;
    (* ASYNC_REG = "TRUE" *) reg [9:0] vga_y_gray_s2 = 10'd0;

    always @(posedge w_ui_clk) begin
        if (ui_clk_sync_rst) begin
            vga_y_gray_s1 <= 10'd0;
            vga_y_gray_s2 <= 10'd0;
        end else begin
            vga_y_gray_s1 <= vga_y_gray_vga;
            vga_y_gray_s2 <= vga_y_gray_s1;
        end
    end

    reg [9:0] vga_y_bin;
    integer i;
    always @(*) begin
        vga_y_bin[9] = vga_y_gray_s2[9];
        for (i = 8; i >= 0; i = i - 1)
            vga_y_bin[i] = vga_y_bin[i + 1] ^ vga_y_gray_s2[i];
    end

    wire [15:0] vga_y_sync = {6'd0, vga_y_bin};

    // ------------------------------------------------------------------------
    // Clock Wizard & Status LEDs
    // ------------------------------------------------------------------------
    wire locked;
    wire clk_200MHz;
    wire clk_74MHz25;

    clk_wiz_0 m0 (
        .clk_in1  (clock_100mhz),
        .reset    (1'b0),
        .clk_out1 (clk_74MHz25),
        .clk_out2 (clk_200MHz),
        .locked   (locked)
    );

    wire sd_ready;
    assign w_led[0] = init_calib_complete;
    assign w_led[1] = sd_ready;
    assign w_led[2] = px_ready;
    assign w_led[3] = frame_sync_2;

    // ------------------------------------------------------------------------
    // 1. RAM Controller (MIG 7-Series)
    // ------------------------------------------------------------------------
    ram_controller #(
        .DDR2_DQ_WIDTH  (DDR2_DQ_WIDTH),
        .DDR2_DQS_WIDTH (DDR2_DQS_WIDTH),
        .DDR2_ADR_WIDTH (DDR2_ADR_WIDTH),
        .DDR2_BA_WIDTH  (DDR2_BA_WIDTH),
        .DDR2_DM_WIDTH  (DDR2_DM_WIDTH),
        .APP_ADDR_WIDTH (APP_ADDR_WIDTH),
        .APP_CMD_WIDTH  (APP_CMD_WIDTH),
        .APP_DATA_WIDTH (APP_DATA_WIDTH),
        .APP_MASK_WIDTH (APP_MASK_WIDTH)
    ) u_ram_ctrl (
        .clk_200MHz          (clk_200MHz),
        .locked              (locked),
        .w_ui_clk            (w_ui_clk),
        .ui_clk_sync_rst     (ui_clk_sync_rst),
        .init_calib_complete (init_calib_complete),

        .app_addr            (app_addr),
        .app_cmd             (app_cmd),
        .app_en              (app_en),
        .app_wdf_data        (app_wdf_data),
        .app_wdf_end         (app_wdf_end),
        .app_wdf_wren        (app_wdf_wren),
        .app_wdf_mask        (app_wdf_mask),
        .app_rd_data         (app_rd_data),
        .app_rd_data_valid   (app_rd_data_valid),
        .app_rdy             (app_rdy),
        .app_wdf_rdy         (app_wdf_rdy),

        .ddr2_dq             (ddr2_dq),
        .ddr2_dm             (ddr2_dm),
        .ddr2_dqs_n          (ddr2_dqs_n),
        .ddr2_dqs_p          (ddr2_dqs_p),
        .ddr2_addr           (ddr2_addr),
        .ddr2_ck_p           (ddr2_ck_p),
        .ddr2_ck_n           (ddr2_ck_n),
        .ddr2_ba             (ddr2_ba),
        .ddr2_ras_n          (ddr2_ras_n),
        .ddr2_cas_n          (ddr2_cas_n),
        .ddr2_we_n           (ddr2_we_n),
        .ddr2_cke            (ddr2_cke),
        .ddr2_odt            (ddr2_odt),
        .ddr2_cs_n           (ddr2_cs_n)
    );

    // ------------------------------------------------------------------------
    // 2A. MicroSD SPI Sector Reader -> MPEG-2 PS Demux -> 128-bit Word Packer
    // ------------------------------------------------------------------------
    wire [7:0]   sd_byte;
    wire         sd_byte_valid;
    wire         sd_byte_ready;

    wire [7:0]   es_byte;
    wire         es_valid;
    wire         es_ready;

    wire [127:0] es_word;
    wire         es_word_valid;
    wire         es_word_ready;

    sd_spi_reader #(
        .CLK_FREQ_HZ  (83_333_333),
        .START_SECTOR (32'd2048),
        .END_SECTOR   (32'd12010100)//
    ) u_sd_reader (
        .clk        (w_ui_clk),
        .rst        (ui_clk_sync_rst || reset),
        .enable     (init_calib_complete),
        .sd_reset   (sd_reset),
        .sd_sck     (sd_sck),
        .sd_mosi    (sd_cmd),
        .sd_miso    (sd_dat0),
        .sd_cs_n    (sd_cs_n),
        .byte_data  (sd_byte),
        .byte_valid (sd_byte_valid),
        .byte_ready (sd_byte_ready),
        .sd_ready   (sd_ready)
    );

    mpeg2_ps_demux u_ps_demux (
        .clk      (w_ui_clk),
        .rst      (ui_clk_sync_rst || reset),
        .in_byte  (sd_byte),
        .in_valid (sd_byte_valid),
        .in_ready (sd_byte_ready),
        .es_byte  (es_byte),
        .es_valid (es_valid),
        .es_ready (es_ready)
    );

    frames_loader u_es_word_packer (
        .clk           (w_ui_clk),
        .reset         (ui_clk_sync_rst || reset),
        .sd_byte       (es_byte),
        .sd_byte_valid (es_valid),
        .word_ready    (es_word_ready),
        .sd_byte_ready (es_ready),
        .word_valid    (es_word_valid),
        .data_word     (es_word)
    );

    // ------------------------------------------------------------------------
    // 2B. MPEG-2 Video Elementary Stream Decoder Core
    // ------------------------------------------------------------------------
    wire [7:0]  dec_y, dec_cb, dec_cr;
    wire        dec_valid;
    wire        dec_ready;
    wire [11:0] dec_width;
    wire [11:0] dec_height;

    mpeg2_decode u_mpeg2_core (
        .clk        (w_ui_clk),
        .rst        (ui_clk_sync_rst || reset),
        .bs_data    (es_word),
        .bs_valid   (es_word_valid),
        .bs_ready   (es_word_ready),
        .y_out      (dec_y),
        .cb_out     (dec_cb),
        .cr_out     (dec_cr),
        .px_valid   (dec_valid),
        .px_ready   (dec_ready),
        .img_width  (dec_width),
        .img_height (dec_height)
    );

    // ------------------------------------------------------------------------
    // 2C. YCbCr 4:2:0 -> 12-bit RGB444 + 1280x720 Rasterizer
    // ------------------------------------------------------------------------
    yuv420_to_rgb444_adapter #(
        .H_RES (1280),
        .V_RES (720)
    ) u_yuv2rgb (
        .clk        (w_ui_clk),
        .rst        (ui_clk_sync_rst || reset),
        .enable     (init_calib_complete),
        .dec_y      (dec_y),
        .dec_cb     (dec_cb),
        .dec_cr     (dec_cr),
        .dec_valid  (dec_valid),
        .dec_ready  (dec_ready),
        .dec_width  (dec_width),
        .dec_height (dec_height),
        .px_rgb     (px_rgb),
        .px_valid   (px_valid),
        .px_sof     (px_sof),
        .px_ready   (px_ready)
    );

    // ------------------------------------------------------------------------
    // 3. Triple-Frame DDR2 Buffer + 3-Line Prefetch Controller
    // ------------------------------------------------------------------------
    ddr2_triple_buf_ctrl #(
        .APP_ADDR_WIDTH (APP_ADDR_WIDTH),
        .APP_CMD_WIDTH  (APP_CMD_WIDTH),
        .APP_DATA_WIDTH (APP_DATA_WIDTH),
        .APP_MASK_WIDTH (APP_MASK_WIDTH),
        .H_RES          (1280),
        .V_RES          (720),
        .ADDR_STEP      (27'd8)
    ) u_ddr2_buf (
        .ui_clk               (w_ui_clk),
        .rst                  (ui_clk_sync_rst || reset),
        .calib_done           (init_calib_complete),

        .app_addr             (app_addr),
        .app_cmd              (app_cmd),
        .app_en               (app_en),
        .app_wdf_data         (app_wdf_data),
        .app_wdf_end          (app_wdf_end),
        .app_wdf_wren         (app_wdf_wren),
        .app_wdf_mask         (app_wdf_mask),
        .app_rd_data          (app_rd_data),
        .app_rd_data_valid    (app_rd_data_valid),
        .app_rdy              (app_rdy),
        .app_wdf_rdy          (app_wdf_rdy),

        .px_ready             (px_ready),
        .px_rgb               (px_rgb),
        .px_valid             (px_valid),
        .px_sof               (px_sof),

        .bram_wea             (bram_wea),
        .bram_addra           (bram_addra),
        .bram_dina            (bram_dina),

        .vga_y_sync           (vga_y_sync),
        .vga_frame_done_pulse (vga_frame_done_pulse)
    );

    // ------------------------------------------------------------------------
    // 4. 3-Line Dual-Clock BRAM Buffer (128-bit x 512)
    // ------------------------------------------------------------------------
    bram_3line_buf #(
        .DATA_WIDTH (128),
        .DEPTH      (512),
        .ADDR_WIDTH (9)
    ) u_bram_buf (
        .clka  (w_ui_clk),
        .wea   (bram_wea),
        .addra (bram_addra),
        .dina  (bram_dina),

        .clkb  (bram_clkb),
        .enb   (bram_enb),
        .addrb (bram_addrb),
        .doutb (bram_doutb)
    );

    // ------------------------------------------------------------------------
    // 5. VGA Output (74.25 MHz)
    // ------------------------------------------------------------------------
    vga_output u_vga (
        .clk_74MHz25    (clk_74MHz25),
        .locked         (locked),
        .reset          (reset),
        .bram_clkb      (bram_clkb),
        .bram_enb       (bram_enb),
        .bram_addrb     (bram_addrb),
        .bram_doutb     (bram_doutb),
        .vga_y          (vga_y_raw),
        .vga_frame_done (vga_frame_done_raw),
        .red            (vga_red),
        .green          (vga_green),
        .blue           (vga_blue),
        .hsync          (vga_hsync),
        .vsync          (vga_vsync)
    );

endmodule