`timescale 1ns / 1ps

module ddr2_triple_buf_ctrl #(
    parameter integer APP_ADDR_WIDTH = 27,
    parameter integer APP_CMD_WIDTH  = 3,
    parameter integer APP_DATA_WIDTH = 128,
    parameter integer APP_MASK_WIDTH = 16,
    parameter integer H_RES          = 1280,
    parameter integer V_RES          = 720,
    parameter integer ADDR_STEP      = 27'd8
)(
    input  wire                      ui_clk,
    input  wire                      rst,            // Active-high (ui_clk_sync_rst || reset)
    input  wire                      calib_done,

    // MIG User Interface
    output reg  [APP_ADDR_WIDTH-1:0] app_addr,
    output reg  [APP_CMD_WIDTH-1:0]  app_cmd,
    output reg                       app_en,
    output reg  [APP_DATA_WIDTH-1:0] app_wdf_data,
    output reg                       app_wdf_end,
    output reg                       app_wdf_wren,
    output wire [APP_MASK_WIDTH-1:0] app_wdf_mask,
    input  wire [APP_DATA_WIDTH-1:0] app_rd_data,
    input  wire                      app_rd_data_valid,
    input  wire                      app_rdy,
    input  wire                      app_wdf_rdy,

    // From yuv420_to_rgb444_adapter
    output wire                      px_ready,
    input  wire [11:0]               px_rgb,
    input  wire                      px_valid,
    input  wire                      px_sof,

    // To BRAM Port A
    output reg                       bram_wea,
    output reg  [8:0]                bram_addra,
    output reg  [127:0]              bram_dina,

    // From vga_output (synchronized into ui_clk)
    input  wire [15:0]               vga_y_sync,
    input  wire                      vga_frame_done_pulse // 1-cycle pulse in ui_clk
);
    localparam [APP_CMD_WIDTH-1:0] CMD_WRITE = 3'b000;
    localparam [APP_CMD_WIDTH-1:0] CMD_READ  = 3'b001;

    localparam integer PIXELS_PER_WORD = 10;
    localparam integer WORDS_PER_LINE  = 128;              // 1280 / 10
    localparam integer WORDS_PER_FRAME = 128 * V_RES;      // 92,160
    localparam [APP_ADDR_WIDTH-1:0] FRAME_STRIDE = WORDS_PER_FRAME * ADDR_STEP;

    assign app_wdf_mask = {APP_MASK_WIDTH{1'b0}};

    // Strict VSYNC-locked triple-buffer pointers:
    // Invariant: write_frame == (read_frame + frames_queued) mod 3
    // frames_queued == 1 means read_frame holds the sole completed frame while
    // write_frame is actively writing the next buffer; do not advance read_frame
    // until frames_queued >= 2 so VGA never reads an in-progress buffer.
    reg [1:0]  write_frame   = 2'd0;
    reg [1:0]  read_frame    = 2'd0;
    reg [1:0]  frames_queued = 2'd0; // 0..3

    // Pixel packer
    reg [119:0] pack_shift  = 120'd0;
    reg [3:0]   pack_cnt    = 4'd0;
    reg         word_ready  = 1'b0;
    reg [127:0] word_hold   = 128'd0;
    reg [16:0]  wr_word_idx = 17'd0;
    reg         wr_is_last  = 1'b0;

    // 3-line BRAM prefetch state
    reg [15:0]  pref_line           = 16'd0;
    reg [1:0]   pref_slot           = 2'd0; // 0, 1, 2 -> BRAM base 0, 128, 256
    reg [6:0]   pref_col_word       = 7'd0; // 0..127
    reg [7:0]   rd_inflight         = 8'd0;
    reg [6:0]   rd_wr_offset        = 7'd0;
    reg         frame_reset_pending = 1'b0;

    wire [8:0] bram_line_base = (pref_slot == 2'd0) ? 9'd0   :
                                (pref_slot == 2'd1) ? 9'd128 : 9'd256;

    // Clamp vga_y_sync during vertical blanking so lines 0, 1, 2 prefetch ahead of line 0
    wire [15:0] vga_y_eff = (vga_y_sync >= V_RES) ? 16'd0 : vga_y_sync;

    localparam [1:0] ST_IDLE     = 2'd0,
                     ST_WR_ISSUE = 2'd1,
                     ST_RD_ISSUE = 2'd2,
                     ST_RD_DRAIN = 2'd3;
    reg [1:0] state = ST_IDLE;

    // Pause writer if all 3 frame slots hold completed frames or while a write is completing
    assign px_ready = calib_done && !rst && !word_ready &&
                      (state != ST_WR_ISSUE) && (frames_queued < 2'd3);

    reg wr_frame_done;

    always @(posedge ui_clk) begin
        if (rst || !calib_done) begin
            state               <= ST_IDLE;
            app_en              <= 1'b0;
            app_wdf_wren        <= 1'b0;
            app_wdf_end         <= 1'b0;
            write_frame         <= 2'd0;
            read_frame          <= 2'd0;
            frames_queued       <= 2'd0;
            pack_cnt            <= 4'd0;
            pack_shift          <= 120'd0;
            word_ready          <= 1'b0;
            wr_word_idx         <= 17'd0;
            wr_is_last          <= 1'b0;
            bram_wea            <= 1'b0;
            bram_addra          <= 9'd0;
            bram_dina           <= 128'd0;
            pref_line           <= 16'd0;
            pref_slot           <= 2'd0;
            pref_col_word       <= 7'd0;
            rd_inflight         <= 8'd0;
            rd_wr_offset        <= 7'd0;
            wr_frame_done       <= 1'b0;
            frame_reset_pending <= 1'b0;
        end else begin
            bram_wea      <= 1'b0;
            wr_frame_done <= 1'b0;

            // Update VSYNC-synchronized triple-buffer queue
            case ({wr_frame_done, vga_frame_done_pulse})
                2'b10: begin
                    if (frames_queued < 2'd3)
                        frames_queued <= frames_queued + 2'd1;
                end
                2'b01: begin
                    if (frames_queued >= 2'd2) begin
                        frames_queued <= frames_queued - 2'd1;
                        read_frame    <= (read_frame == 2'd2) ? 2'd0 : (read_frame + 2'd1);
                    end
                end
                2'b11: begin
                    if (frames_queued == 2'd0) begin
                        frames_queued <= 2'd1;
                    end else begin
                        read_frame <= (read_frame == 2'd2) ? 2'd0 : (read_frame + 2'd1);
                    end
                end
                default: ;
            endcase

            // Latch frame boundary so prefetch resets cleanly in ST_IDLE
            if (vga_frame_done_pulse)
                frame_reset_pending <= 1'b1;

            // Write incoming DDR2 read data into BRAM Port A
            if (app_rd_data_valid) begin
                bram_wea     <= 1'b1;
                bram_addra   <= bram_line_base + {2'd0, rd_wr_offset};
                bram_dina    <= app_rd_data;
                rd_wr_offset <= rd_wr_offset + 7'd1;
                if (rd_inflight != 8'd0)
                    rd_inflight <= rd_inflight - 8'd1;
            end

            // Clear MIG handshakes
            if (app_en && app_rdy)
                app_en <= 1'b0;
            if (app_wdf_wren && app_wdf_rdy) begin
                app_wdf_wren <= 1'b0;
                app_wdf_end  <= 1'b0;
            end

            // Pack 10 x 12-bit pixels into 128-bit word
            if (px_valid && px_ready) begin
                if (px_sof) begin
                    pack_cnt    <= 4'd1;
                    pack_shift  <= {108'd0, px_rgb};
                    wr_word_idx <= 17'd0;
                end else if (pack_cnt == PIXELS_PER_WORD - 1) begin
                    word_hold   <= {8'd0, px_rgb, pack_shift[107:0]};
                    word_ready  <= 1'b1;
                    pack_cnt    <= 4'd0;
                    pack_shift  <= 120'd0;
                end else begin
                    pack_shift  <= pack_shift | ({108'd0, px_rgb} << (pack_cnt * 12));
                    pack_cnt    <= pack_cnt + 4'd1;
                end
            end

            // MIG Command FSM (prioritizes reads to prevent VGA underrun)
            case (state)
                ST_IDLE: begin
                    if (frame_reset_pending) begin
                        pref_line           <= 16'd0;
                        pref_slot           <= 2'd0;
                        frame_reset_pending <= 1'b0;
                    end else if (!app_en && (rd_inflight == 8'd0) && (pref_line < V_RES) &&
                        (pref_line <= vga_y_eff + 16'd2)) begin
                        pref_col_word <= 7'd0;
                        rd_wr_offset  <= 7'd0;
                        rd_inflight   <= 8'd128;
                        state         <= ST_RD_ISSUE;
                    end else if (word_ready && !app_en && !app_wdf_wren) begin
                        app_addr     <= (write_frame * FRAME_STRIDE) + (wr_word_idx * ADDR_STEP);
                        app_cmd      <= CMD_WRITE;
                        app_en       <= 1'b1;
                        app_wdf_data <= word_hold;
                        app_wdf_wren <= 1'b1;
                        app_wdf_end  <= 1'b1;
                        wr_is_last   <= (wr_word_idx == WORDS_PER_FRAME - 1);
                        word_ready   <= 1'b0;
                        state        <= ST_WR_ISSUE;
                    end
                end

                ST_WR_ISSUE: begin
                    if (!app_en && !app_wdf_wren) begin
                        if (wr_is_last) begin
                            wr_word_idx   <= 17'd0;
                            write_frame   <= (write_frame == 2'd2) ? 2'd0 : (write_frame + 2'd1);
                            wr_frame_done <= 1'b1;
                        end else begin
                            wr_word_idx <= wr_word_idx + 17'd1;
                        end
                        state <= ST_IDLE;
                    end
                end

                ST_RD_ISSUE: begin
                    if (!app_en) begin
                        app_addr <= (read_frame * FRAME_STRIDE) +
                                    (((pref_line * WORDS_PER_LINE) + pref_col_word) * ADDR_STEP);
                        app_cmd  <= CMD_READ;
                        app_en   <= 1'b1;
                        if (pref_col_word == 7'd127) begin
                            state <= ST_RD_DRAIN;
                        end else begin
                            pref_col_word <= pref_col_word + 7'd1;
                        end
                    end
                end

                ST_RD_DRAIN: begin
                    if (rd_inflight == 8'd0) begin
                        pref_line <= pref_line + 16'd1;
                        pref_slot <= (pref_slot == 2'd2) ? 2'd0 : (pref_slot + 2'd1);
                        state     <= ST_IDLE;
                    end
                end
            endcase
        end
    end
endmodule