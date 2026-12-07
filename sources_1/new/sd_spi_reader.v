`timescale 1ns / 1ps

module sd_spi_reader #(
    parameter integer CLK_FREQ_HZ  = 83_333_333,
    parameter [31:0]  START_SECTOR = 32'd2048,
    parameter [31:0]  END_SECTOR   = 32'd2097152
)(
    input  wire       clk,
    input  wire       rst,
    input  wire       enable,

    // Physical Nexys A7 MicroSD Pins (SPI Mode)
    output reg        sd_reset,
    output reg        sd_sck,
    output reg        sd_mosi,
    input  wire       sd_miso,
    output reg        sd_cs_n,

    // Byte stream output
    output reg  [7:0] byte_data,
    output reg        byte_valid,
    input  wire       byte_ready,
    output reg        sd_ready
);

    localparam integer DIV_INIT = CLK_FREQ_HZ / (2 * 350_000);
    localparam integer DIV_FAST = 3; // 13.89 MHz SPI clock for clean Nexys A7 setup/hold margin
    localparam integer PWR_WAIT = CLK_FREQ_HZ / 400;

    localparam [3:0] ST_PWR_UP      = 4'd0,
                     ST_DUMMY_CLKS  = 4'd1,
                     ST_CMD0        = 4'd2,
                     ST_CMD8        = 4'd3,
                     ST_CMD55       = 4'd4,
                     ST_ACMD41      = 4'd5,
                     ST_CMD58       = 4'd6,
                     ST_READ_CMD    = 4'd7,
                     ST_WAIT_TOKEN  = 4'd8,
                     ST_READ_DATA   = 4'd9,
                     ST_READ_CRC    = 4'd10,
                     ST_NEXT_SECTOR = 4'd11,
                     ST_STOP_CMD    = 4'd12;

    reg [3:0]  state       = ST_PWR_UP;
    reg [3:0]  ret_state   = ST_PWR_UP;
    reg [19:0] wait_cnt    = 20'd0;
    reg [7:0]  div_cnt     = 8'd0;
    reg [7:0]  div_limit   = DIV_INIT[7:0];

    // Handshake between FSM and SPI transceiver
    reg        xfer_start  = 1'b0;
    reg [7:0]  tx_byte     = 8'hFF;

    // SPI transceiver internal registers
    reg        xfer_active = 1'b0;
    reg [7:0]  tx_shift    = 8'hFF;
    reg [7:0]  rx_shift    = 8'hFF;
    reg [2:0]  bit_idx     = 3'd0;
    reg        byte_done   = 1'b0;

    reg [47:0] cmd_frame   = 48'd0;
    reg [3:0]  cmd_step    = 4'd0;
    reg        is_sdhc     = 1'b0;
    reg [31:0] cur_sector  = START_SECTOR;
    reg [9:0]  data_cnt    = 10'd0;

    wire [31:0] read_arg = is_sdhc ? cur_sector : {cur_sector[22:0], 9'd0};

    // SPI Mode 0 Byte Transceiver (samples sd_miso on falling edge for full setup margin)
    always @(posedge clk) begin
        if (rst) begin
            sd_sck      <= 1'b0;
            sd_mosi     <= 1'b1;
            div_cnt     <= 8'd0;
            xfer_active <= 1'b0;
            tx_shift    <= 8'hFF;
            bit_idx     <= 3'd0;
            rx_shift    <= 8'hFF;
            byte_done   <= 1'b0;
        end else begin
            byte_done <= 1'b0;

            if (xfer_start && !xfer_active) begin
                tx_shift    <= tx_byte;
                sd_mosi     <= tx_byte[7];
                bit_idx     <= 3'd0;
                div_cnt     <= 8'd0;
                xfer_active <= 1'b1;
            end else if (xfer_active) begin
                if (div_cnt == div_limit - 1) begin
                    div_cnt <= 8'd0;
                    if (!sd_sck) begin
                        sd_sck <= 1'b1;
                    end else begin
                        sd_sck   <= 1'b0;
                        rx_shift <= {rx_shift[6:0], sd_miso};
                        if (bit_idx == 3'd7) begin
                            xfer_active <= 1'b0;
                            byte_done   <= 1'b1;
                        end else begin
                            bit_idx <= bit_idx + 3'd1;
                            sd_mosi <= tx_shift[6 - bit_idx];
                        end
                    end
                end else begin
                    div_cnt <= div_cnt + 8'd1;
                end
            end
        end
    end

    task start_byte(input [7:0] b);
        begin
            tx_byte    <= b;
            xfer_start <= 1'b1;
        end
    endtask

    // SD Initialization & Continuous CMD18 Multi-Block Stream FSM
    always @(posedge clk) begin
        if (rst) begin
            state      <= ST_PWR_UP;
            ret_state  <= ST_PWR_UP;
            sd_reset   <= 1'b0;
            sd_cs_n    <= 1'b1;
            div_limit  <= DIV_INIT[7:0];
            wait_cnt   <= 20'd0;
            xfer_start <= 1'b0;
            tx_byte    <= 8'hFF;
            cmd_frame  <= 48'd0;
            cmd_step   <= 4'd0;
            is_sdhc    <= 1'b0;
            cur_sector <= START_SECTOR;
            data_cnt   <= 10'd0;
            byte_data  <= 8'd0;
            byte_valid <= 1'b0;
            sd_ready   <= 1'b0;
        end else begin
            xfer_start <= 1'b0;

            if (byte_valid && byte_ready)
                byte_valid <= 1'b0;

            case (state)
                ST_PWR_UP: begin
                    sd_reset  <= 1'b0;
                    sd_cs_n   <= 1'b1;
                    div_limit <= DIV_INIT[7:0];
                    if (enable) begin
                        if (wait_cnt == PWR_WAIT - 1) begin
                            wait_cnt <= 20'd0;
                            cmd_step <= 4'd0;
                            state    <= ST_DUMMY_CLKS;
                        end else begin
                            wait_cnt <= wait_cnt + 20'd1;
                        end
                    end
                end

                ST_DUMMY_CLKS: begin
                    if (!xfer_active && !xfer_start && !byte_done) begin
                        if (cmd_step < 4'd10) begin
                            start_byte(8'hFF);
                            cmd_step <= cmd_step + 4'd1;
                        end else begin
                            cmd_step  <= 4'd0;
                            cmd_frame <= {8'h40, 32'h0000_0000, 8'h95};
                            state     <= ST_CMD0;
                        end
                    end
                end

                ST_CMD0, ST_CMD8, ST_CMD55, ST_ACMD41, ST_CMD58, ST_READ_CMD: begin
                    sd_cs_n <= 1'b0;
                    if (!xfer_active && !xfer_start && !byte_done) begin
                        if (cmd_step < 4'd6) begin
                            start_byte(cmd_frame[47 - (cmd_step * 8) -: 8]);
                            cmd_step <= cmd_step + 4'd1;
                        end else if (cmd_step < 4'd15) begin
                            start_byte(8'hFF);
                            cmd_step <= cmd_step + 4'd1;
                        end else begin
                            sd_cs_n   <= 1'b1;
                            div_limit <= DIV_INIT[7:0];
                            cmd_step  <= 4'd0;
                            cmd_frame <= {8'h40, 32'h0000_0000, 8'h95};
                            state     <= ST_CMD0;
                        end
                    end else if (byte_done && cmd_step >= 4'd7) begin
                        if (rx_shift[7] == 1'b0) begin
                            cmd_step <= 4'd0;
                            case (state)
                                ST_CMD0: begin
                                    sd_cs_n <= 1'b1;
                                    if (rx_shift == 8'h01) begin
                                        cmd_frame <= {8'h48, 32'h0000_01AA, 8'h87};
                                        state     <= ST_CMD8;
                                    end
                                end
                                ST_CMD8: begin
                                    data_cnt  <= 10'd4;
                                    ret_state <= ST_CMD55;
                                    cmd_frame <= {8'h77, 32'h0000_0000, 8'h65};
                                    state     <= ST_READ_CRC;
                                end
                                ST_CMD55: begin
                                    sd_cs_n   <= 1'b1;
                                    cmd_frame <= {8'h69, 32'h4000_0000, 8'h77};
                                    state     <= ST_ACMD41;
                                end
                                ST_ACMD41: begin
                                    sd_cs_n <= 1'b1;
                                    if (rx_shift == 8'h00) begin
                                        cmd_frame <= {8'h7A, 32'h0000_0000, 8'hFD};
                                        state     <= ST_CMD58;
                                    end else begin
                                        cmd_frame <= {8'h77, 32'h0000_0000, 8'h65};
                                        state     <= ST_CMD55;
                                    end
                                end
                                ST_CMD58: begin
                                    data_cnt  <= 10'd4;
                                    ret_state <= ST_READ_CMD;
                                    state     <= ST_READ_CRC;
                                end
                                ST_READ_CMD: begin
                                    if (rx_shift == 8'h00)
                                        state <= ST_WAIT_TOKEN;
                                    else
                                        sd_cs_n <= 1'b1;
                                end
                                default: state <= ST_CMD0;
                            endcase
                        end
                    end
                end

                ST_WAIT_TOKEN: begin
                    if (!xfer_active && !xfer_start && !byte_done) begin
                        start_byte(8'hFF);
                    end else if (byte_done && rx_shift == 8'hFE) begin
                        data_cnt <= 10'd0;
                        state    <= ST_READ_DATA;
                    end
                end

                ST_READ_DATA: begin
                    if (!xfer_active && !xfer_start && !byte_done) begin
                        if (!byte_valid || byte_ready) begin
                            if (data_cnt < 10'd512) begin
                                start_byte(8'hFF);
                            end else begin
                                data_cnt  <= 10'd2;
                                ret_state <= ST_NEXT_SECTOR;
                                state     <= ST_READ_CRC;
                            end
                        end
                    end else if (byte_done) begin
                        byte_data  <= rx_shift;
                        byte_valid <= 1'b1;
                        data_cnt   <= data_cnt + 10'd1;
                    end
                end

                ST_READ_CRC: begin
                    if (!xfer_active && !xfer_start && !byte_done) begin
                        if (data_cnt != 10'd0) begin
                            if (ret_state == ST_READ_CMD && data_cnt == 10'd3)
                                is_sdhc <= rx_shift[6];
                            start_byte(8'hFF);
                            data_cnt <= data_cnt - 10'd1;
                        end else begin
                            // Keep sd_cs_n low during continuous CMD18 block streaming
                            if (ret_state != ST_NEXT_SECTOR)
                                sd_cs_n <= 1'b1;
                            if (ret_state == ST_READ_CMD) begin
                                div_limit <= DIV_FAST[7:0];
                                sd_ready  <= 1'b1;
                                cmd_frame <= {8'h52, read_arg, 8'hFF}; // CMD18 READ_MULTIPLE_BLOCK
                            end
                            cmd_step <= 4'd0;
                            state    <= ret_state;
                        end
                    end
                end

                ST_NEXT_SECTOR: begin
                    if (cur_sector < END_SECTOR) begin
                        cur_sector <= cur_sector + 32'd1;
                        state      <= ST_WAIT_TOKEN;
                    end else begin
                        cur_sector <= START_SECTOR;
                        cmd_step   <= 4'd0;
                        cmd_frame  <= {8'h4C, 32'h0000_0000, 8'hFF}; // CMD12 STOP_TRANSMISSION
                        state      <= ST_STOP_CMD;
                    end
                end

                ST_STOP_CMD: begin
                    if (!xfer_active && !xfer_start && !byte_done) begin
                        if (cmd_step < 4'd6) begin
                            start_byte(cmd_frame[47 - (cmd_step * 8) -: 8]);
                            cmd_step <= cmd_step + 4'd1;
                        end else if (cmd_step < 4'd15) begin
                            start_byte(8'hFF);
                            cmd_step <= cmd_step + 4'd1;
                        end else begin
                            sd_cs_n   <= 1'b1;
                            cmd_step  <= 4'd0;
                            cmd_frame <= {8'h52, (is_sdhc ? START_SECTOR : {START_SECTOR[22:0], 9'd0}), 8'hFF};
                            state     <= ST_READ_CMD;
                        end
                    end else if (byte_done && cmd_step >= 4'd8 && rx_shift == 8'hFF) begin
                        sd_cs_n   <= 1'b1;
                        cmd_step  <= 4'd0;
                        cmd_frame <= {8'h52, (is_sdhc ? START_SECTOR : {START_SECTOR[22:0], 9'd0}), 8'hFF};
                        state     <= ST_READ_CMD;
                    end
                end

                default: state <= ST_PWR_UP;
            endcase
        end
    end

endmodule