`timescale 1ns / 1ps

module mpeg2_ps_demux (
    input  wire       clk,
    input  wire       rst,

    // Raw byte stream from sd_spi_reader
    input  wire [7:0] in_byte,
    input  wire       in_valid,
    output wire       in_ready,

    // Clean MPEG-2 Video Elementary Stream output
    output wire [7:0] es_byte,
    output wire       es_valid,
    input  wire       es_ready
);

    localparam [3:0] ST_SYNC          = 4'd0,
                     ST_START_CODE    = 4'd1,
                     ST_PACK_HDR      = 4'd2,
                     ST_SKIP_PES_LEN  = 4'd3,
                     ST_SKIP_BYTES    = 4'd4,
                     ST_VID_PES_LEN   = 4'd5,
                     ST_VID_PES_HDR   = 4'd6,
                     ST_VID_PES_EXT   = 4'd7,
                     ST_VID_PAYLOAD   = 4'd8,
                     ST_RAW_ES_PREFIX = 4'd9,
                     ST_RAW_ES        = 4'd10,
                     ST_FLUSH_ES      = 4'd11;

    reg [3:0]  state         = ST_SYNC;
    reg [1:0]  zero_cnt      = 2'd0;
    reg [15:0] cnt           = 16'd0;
    reg [15:0] pes_len       = 16'd0;
    reg [15:0] rem_bytes     = 16'd0;
    reg        unbounded_pes = 1'b0;
    reg [7:0]  ext_hdr_bytes = 8'd0;
    reg [7:0]  saved_sc      = 8'd0;
    reg [1:0]  prefix_idx    = 2'd0;

    // Lookahead buffer for unbounded video PES start-code boundary detection
    reg [1:0]  pay_zeros     = 2'd0;
    reg        pay_saw_001   = 1'b0;
    reg [1:0]  flush_cnt     = 2'd0;
    reg [23:0] flush_buf     = 24'd0;

    reg [7:0]  out_reg       = 8'd0;
    reg        out_valid_reg = 1'b0;

    wire can_push = !out_valid_reg || es_ready;
    assign in_ready = !rst && can_push &&
                      (state != ST_RAW_ES_PREFIX) && (state != ST_FLUSH_ES);
    assign es_byte  = out_reg;
    assign es_valid = out_valid_reg;

    always @(posedge clk) begin
        if (rst) begin
            state         <= ST_SYNC;
            zero_cnt      <= 2'd0;
            cnt           <= 16'd0;
            pes_len       <= 16'd0;
            rem_bytes     <= 16'd0;
            unbounded_pes <= 1'b0;
            ext_hdr_bytes <= 8'd0;
            saved_sc      <= 8'd0;
            prefix_idx    <= 2'd0;
            pay_zeros     <= 2'd0;
            pay_saw_001   <= 1'b0;
            flush_cnt     <= 2'd0;
            flush_buf     <= 24'd0;
            out_reg       <= 8'd0;
            out_valid_reg <= 1'b0;
        end else begin
            if (out_valid_reg && es_ready)
                out_valid_reg <= 1'b0;

            if (state == ST_RAW_ES_PREFIX) begin
                if (can_push) begin
                    out_valid_reg <= 1'b1;
                    case (prefix_idx)
                        2'd0: begin out_reg <= 8'h00; prefix_idx <= 2'd1; end
                        2'd1: begin out_reg <= 8'h01; prefix_idx <= 2'd2; end
                        default: begin
                            out_reg <= saved_sc;
                            state   <= ST_RAW_ES;
                        end
                    endcase
                end
            end else if (state == ST_FLUSH_ES) begin
                if (can_push) begin
                    out_reg       <= flush_buf[23:16];
                    out_valid_reg <= 1'b1;
                    flush_buf     <= {flush_buf[15:0], 8'd0};
                    if (flush_cnt <= 2'd1)
                        state <= ST_VID_PAYLOAD;
                    else
                        flush_cnt <= flush_cnt - 2'd1;
                end
            end else if (in_valid && in_ready) begin
                case (state)
                    ST_SYNC: begin
                        if (in_byte == 8'h00) begin
                            zero_cnt <= (zero_cnt >= 2'd2) ? 2'd2 : (zero_cnt + 2'd1);
                        end else if (in_byte == 8'h01 && zero_cnt == 2'd2) begin
                            zero_cnt <= 2'd0;
                            state    <= ST_START_CODE;
                        end else begin
                            zero_cnt <= 2'd0;
                        end
                    end

                    ST_START_CODE: begin
                        cnt <= 16'd0;
                        if (in_byte == 8'hBA) begin
                            state <= ST_PACK_HDR;
                        end else if (in_byte >= 8'hE0 && in_byte <= 8'hEF) begin
                            state <= ST_VID_PES_LEN;
                        end else if (in_byte == 8'hB3) begin
                            // Raw .m2v elementary stream detected: replay 00 00 01 B3
                            saved_sc      <= in_byte;
                            out_reg       <= 8'h00;
                            out_valid_reg <= 1'b1;
                            prefix_idx    <= 2'd0;
                            state         <= ST_RAW_ES_PREFIX;
                        end else if (in_byte == 8'hB9) begin
                            state <= ST_SYNC;
                        end else begin
                            state <= ST_SKIP_PES_LEN;
                        end
                    end

                    ST_PACK_HDR: begin
                        if (cnt < 16'd9) begin
                            cnt <= cnt + 16'd1;
                        end else if (in_byte[2:0] == 3'd0) begin
                            state <= ST_SYNC;
                        end else begin
                            rem_bytes <= {13'd0, in_byte[2:0]};
                            state     <= ST_SKIP_BYTES;
                        end
                    end

                    ST_SKIP_PES_LEN: begin
                        if (cnt == 16'd0) begin
                            pes_len[15:8] <= in_byte;
                            cnt           <= 16'd1;
                        end else if ({pes_len[15:8], in_byte} == 16'd0) begin
                            state <= ST_SYNC;
                        end else begin
                            rem_bytes <= {pes_len[15:8], in_byte};
                            state     <= ST_SKIP_BYTES;
                        end
                    end

                    ST_SKIP_BYTES: begin
                        if (rem_bytes <= 16'd1)
                            state <= ST_SYNC;
                        else
                            rem_bytes <= rem_bytes - 16'd1;
                    end

                    ST_VID_PES_LEN: begin
                        if (cnt == 16'd0) begin
                            pes_len[15:8] <= in_byte;
                            cnt           <= 16'd1;
                        end else begin
                            rem_bytes     <= {pes_len[15:8], in_byte};
                            unbounded_pes <= ({pes_len[15:8], in_byte} == 16'd0);
                            pay_zeros     <= 2'd0;
                            pay_saw_001   <= 1'b0;
                            cnt           <= 16'd0;
                            state         <= ST_VID_PES_HDR;
                        end
                    end

                    ST_VID_PES_HDR: begin
                        if (!unbounded_pes)
                            rem_bytes <= rem_bytes - 16'd1;
                        if (cnt < 16'd2) begin
                            cnt <= cnt + 16'd1;
                        end else begin
                            ext_hdr_bytes <= in_byte;
                            if (in_byte == 8'd0)
                                state <= (!unbounded_pes && rem_bytes <= 16'd1) ? ST_SYNC : ST_VID_PAYLOAD;
                            else
                                state <= ST_VID_PES_EXT;
                        end
                    end

                    ST_VID_PES_EXT: begin
                        if (!unbounded_pes)
                            rem_bytes <= rem_bytes - 16'd1;
                        ext_hdr_bytes <= ext_hdr_bytes - 8'd1;
                        if (ext_hdr_bytes <= 8'd1)
                            state <= (!unbounded_pes && rem_bytes <= 16'd1) ? ST_SYNC : ST_VID_PAYLOAD;
                    end

                    ST_VID_PAYLOAD: begin
                        if (!unbounded_pes) begin
                            out_reg       <= in_byte;
                            out_valid_reg <= 1'b1;
                            if (rem_bytes <= 16'd1)
                                state <= ST_SYNC;
                            else
                                rem_bytes <= rem_bytes - 16'd1;
                        end else if (pay_saw_001) begin
                            pay_saw_001 <= 1'b0;
                            if (in_byte >= 8'hB9) begin
                                // Reached next Program Stream start code; strip 00 00 01 and dispatch
                                cnt <= 16'd0;
                                if (in_byte == 8'hBA)
                                    state <= ST_PACK_HDR;
                                else if (in_byte >= 8'hE0 && in_byte <= 8'hEF)
                                    state <= ST_VID_PES_LEN;
                                else if (in_byte == 8'hB9)
                                    state <= ST_SYNC;
                                else
                                    state <= ST_SKIP_PES_LEN;
                            end else begin
                                // Valid MPEG-2 Video ES start code (00..B8); flush 00 00 01 <in_byte>
                                out_reg       <= 8'h00;
                                out_valid_reg <= 1'b1;
                                flush_buf     <= {8'h00, 8'h01, in_byte};
                                flush_cnt     <= 2'd3;
                                state         <= ST_FLUSH_ES;
                            end
                        end else if (in_byte == 8'h00) begin
                            if (pay_zeros < 2'd2) begin
                                pay_zeros <= pay_zeros + 2'd1;
                            end else begin
                                out_reg       <= 8'h00;
                                out_valid_reg <= 1'b1;
                            end
                        end else if (in_byte == 8'h01 && pay_zeros == 2'd2) begin
                            pay_zeros   <= 2'd0;
                            pay_saw_001 <= 1'b1;
                        end else begin
                            pay_zeros <= 2'd0;
                            case (pay_zeros)
                                2'd0: begin
                                    out_reg       <= in_byte;
                                    out_valid_reg <= 1'b1;
                                end
                                2'd1: begin
                                    out_reg       <= 8'h00;
                                    out_valid_reg <= 1'b1;
                                    flush_buf     <= {in_byte, 16'd0};
                                    flush_cnt     <= 2'd1;
                                    state         <= ST_FLUSH_ES;
                                end
                                default: begin
                                    out_reg       <= 8'h00;
                                    out_valid_reg <= 1'b1;
                                    flush_buf     <= {8'h00, in_byte, 8'd0};
                                    flush_cnt     <= 2'd2;
                                    state         <= ST_FLUSH_ES;
                                end
                            endcase
                        end
                    end

                    ST_RAW_ES: begin
                        out_reg       <= in_byte;
                        out_valid_reg <= 1'b1;
                    end

                    default: state <= ST_SYNC;
                endcase
            end
        end
    end

endmodule