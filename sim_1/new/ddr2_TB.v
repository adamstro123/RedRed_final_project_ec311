`timescale 1ns / 1ps
`default_nettype none

module tb_minimal_ddr2;

    reg w_clk = 1'b0;
    always #5 w_clk = ~w_clk; // 100 MHz clock (10 ns period)

    wire [3:0]  w_led;
    wire [15:0] ddr2_dq;
    wire [1:0]  ddr2_dm;
    wire [1:0]  ddr2_dqs_n;
    wire [1:0]  ddr2_dqs_p;
    wire [12:0] ddr2_addr;
    wire [0:0]  ddr2_ck_p;
    wire [0:0]  ddr2_ck_n;
    wire [2:0]  ddr2_ba;
    wire        ddr2_ras_n;
    wire        ddr2_cas_n;
    wire        ddr2_we_n;
    wire [0:0]  ddr2_cke;
    wire [0:0]  ddr2_odt;
    wire [0:0]  ddr2_cs_n;

    test_ddr2 dut (
        .w_clk      (w_clk),
        .w_led      (w_led),
        .ddr2_dq    (ddr2_dq),
        .ddr2_dm    (ddr2_dm),
        .ddr2_dqs_n (ddr2_dqs_n),
        .ddr2_dqs_p (ddr2_dqs_p),
        .ddr2_addr  (ddr2_addr),
        .ddr2_ck_p  (ddr2_ck_p),
        .ddr2_ck_n  (ddr2_ck_n),
        .ddr2_ba    (ddr2_ba),
        .ddr2_ras_n (ddr2_ras_n),
        .ddr2_cas_n (ddr2_cas_n),
        .ddr2_we_n  (ddr2_we_n),
        .ddr2_cke   (ddr2_cke),
        .ddr2_odt   (ddr2_odt),
        .ddr2_cs_n  (ddr2_cs_n)
    );

    integer cycle_limit = 2000;
    integer cycles      = 0;

    always @(posedge dut.w_ui_clk) begin
        cycles <= cycles + 1;
        if (dut.r_state == dut.S_DONE) begin
            $display("PASS at t=%0t | state=S_DONE | r_app_addr=0x%07h | r_sum=%0d (0x%08h) | w_led=%b",
                     $time, dut.r_app_addr, dut.r_sum, dut.r_sum, w_led);
           // $finish;
        end else if (cycles >= cycle_limit) begin
            $display("TIMEOUT at t=%0t | state=%0d | locked=%b sys_rst=%b ui_rst=%b cal=%b | addr=0x%07h | sum=%0d | w_led=%b",
                     $time, dut.r_state, dut.locked, dut.sys_rst, dut.ui_clk_sync_rst,
                     dut.init_calib_complete, dut.r_app_addr, dut.r_sum, w_led);
            //$finish;
        end
    end

endmodule

// ---------------------------------------------------------------------------
// Minimal Behavioral Stubs (active-low sys_rst)
// ---------------------------------------------------------------------------

module clk_wiz_1 (
    input  wire clk_in1,
    input  wire reset,
    output reg  clk_out1 = 1'b0,
    output reg  locked   = 1'b0
);
    always #2.5 clk_out1 = ~clk_out1; // 200 MHz

    initial begin
        locked = 1'b0;
        #30;
        if (!reset)
            locked = 1'b1;
    end
endmodule

module vio_0 (
    input  wire        clk,
    input  wire [26:0] probe_in0,
    input  wire [31:0] probe_in1
);
endmodule

module mig_7series_0 (
    output wire [12:0]  ddr2_addr,
    output wire [2:0]   ddr2_ba,
    output wire         ddr2_cas_n,
    output wire [0:0]   ddr2_ck_n,
    output wire [0:0]   ddr2_ck_p,
    output wire [0:0]   ddr2_cke,
    output wire         ddr2_ras_n,
    output wire         ddr2_we_n,
    inout  wire [15:0]  ddr2_dq,
    inout  wire [1:0]   ddr2_dqs_n,
    inout  wire [1:0]   ddr2_dqs_p,
    output wire [0:0]   ddr2_cs_n,
    output wire [1:0]   ddr2_dm,
    output wire [0:0]   ddr2_odt,

    input  wire [26:0]  app_addr,
    input  wire [2:0]   app_cmd,
    input  wire         app_en,
    input  wire [127:0] app_wdf_data,
    input  wire         app_wdf_end,
    input  wire         app_wdf_wren,
    input  wire [15:0]  app_wdf_mask,
    output reg  [127:0] app_rd_data = 128'd0,
    output reg          app_rd_data_valid = 1'b0,
    output wire         app_rd_data_end,
    output wire         app_rdy,
    output wire         app_wdf_rdy,

    input  wire         app_sr_req,
    input  wire         app_ref_req,
    input  wire         app_zq_req,
    output wire         app_sr_active,
    output wire         app_ref_ack,
    output wire         app_zq_ack,

    output reg          ui_clk = 1'b0,
    output reg          ui_clk_sync_rst = 1'b1,
    output reg          init_calib_complete = 1'b0,
    input  wire         sys_clk_i,
    input  wire         sys_rst
);
    always #6 ui_clk = ~ui_clk; // ~83.33 MHz

    assign app_rd_data_end = app_rd_data_valid;
    assign app_rdy         = init_calib_complete && !ui_clk_sync_rst;
    assign app_wdf_rdy     = init_calib_complete && !ui_clk_sync_rst;
    assign app_sr_active   = 1'b0;
    assign app_ref_ack     = 1'b0;
    assign app_zq_ack      = 1'b0;

    assign ddr2_addr  = 13'd0;
    assign ddr2_ba    = 3'd0;
    assign ddr2_cas_n = 1'b1;
    assign ddr2_ck_n  = 1'b1;
    assign ddr2_ck_p  = 1'b0;
    assign ddr2_cke   = 1'b0;
    assign ddr2_ras_n = 1'b1;
    assign ddr2_we_n  = 1'b1;
    assign ddr2_cs_n  = 1'b1;
    assign ddr2_dm    = 2'b00;
    assign ddr2_odt   = 1'b0;

    reg [127:0] mem [0:255];
    reg         rd_pending = 1'b0;
    reg [26:0]  rd_addr_q  = 27'd0;

    // Active-low sys_rst: reset when !sys_rst, operate when sys_rst == 1'b1
    always @(posedge ui_clk) begin
        if (!sys_rst) begin
            ui_clk_sync_rst     <= 1'b1;
            init_calib_complete <= 1'b0;
            app_rd_data_valid   <= 1'b0;
            rd_pending          <= 1'b0;
        end else begin
            ui_clk_sync_rst     <= 1'b0;
            init_calib_complete <= 1'b1;

            app_rd_data_valid <= 1'b0;
            if (rd_pending) begin
                app_rd_data       <= mem[rd_addr_q[26:3] & 24'h00_00ff];
                app_rd_data_valid <= 1'b1;
                rd_pending        <= 1'b0;
            end

            if (app_en && app_rdy) begin
                if (app_cmd == 3'b000 && app_wdf_wren && app_wdf_rdy) begin
                    mem[app_addr[26:3] & 24'h00_00ff] <= app_wdf_data;
                end else if (app_cmd == 3'b001) begin
                    rd_addr_q  <= app_addr;
                    rd_pending <= 1'b1;
                end
            end
        end
    end
endmodule

`default_nettype wire