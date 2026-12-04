`timescale 1ns / 1ps

module ram_controller #(
    parameter integer DDR2_DQ_WIDTH  = 16,
    parameter integer DDR2_DQS_WIDTH = 2,
    parameter integer DDR2_ADR_WIDTH = 13,
    parameter integer DDR2_BA_WIDTH  = 3,
    parameter integer DDR2_DM_WIDTH  = 2,
    parameter integer APP_ADDR_WIDTH = 27,
    parameter integer APP_CMD_WIDTH  = 3,
    parameter integer APP_DATA_WIDTH = 128,
    parameter integer APP_MASK_WIDTH = 16
) (
    input  wire                        clk_200MHz,               // 200 MHz clock from clk_wiz_0
    input  wire                        locked,
    output wire                        w_ui_clk,            // MIG user interface clock (~83.33 MHz)
    output wire                        ui_clk_sync_rst,     // Synchronous reset from MIG
    output wire                        init_calib_complete, // DDR2 PHY calibration done

    // MIG User Interface (driven by / read by external buffer controller)
    input  wire [APP_ADDR_WIDTH-1:0]   app_addr,
    input  wire [APP_CMD_WIDTH-1:0]    app_cmd,
    input  wire                        app_en,
    input  wire [APP_DATA_WIDTH-1:0]   app_wdf_data,
    input  wire                        app_wdf_end,
    input  wire                        app_wdf_wren,
    input  wire [APP_MASK_WIDTH-1:0]   app_wdf_mask,
    output wire [APP_DATA_WIDTH-1:0]   app_rd_data,
    output wire                        app_rd_data_valid,
    output wire                        app_rdy,
    output wire                        app_wdf_rdy,

    // Physical DDR2 pins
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

    // 200 MHz reference clock for MIG via clk_wiz_1
    wire sys_clk = clk_200MHz;
    wire sys_rst = locked; // Active-low reset per MIG IP configuration

//    clk_wiz_0 m0 (
//        .clk_in1  (w_clk),
//        .reset    (1'b0),
//        .clk_out1 (),
//        .clk_out2 (sys_clk),
//        .locked   (locked)
//    );

    // Optional debug probes (32-bit padded address & status count)
    wire [31:0] vio_addr = {{(32-APP_ADDR_WIDTH){1'b0}}, app_addr};
    reg  [31:0] r_txn_cnt = 32'd0;

    always @(posedge w_ui_clk) begin
        if (ui_clk_sync_rst)
            r_txn_cnt <= 32'd0;
        else if (app_en && app_rdy)
            r_txn_cnt <= r_txn_cnt + 32'd1;
    end

    vio_0 vio0 (
        .clk        (w_ui_clk),
        .probe_in0  (vio_addr),
        .probe_in1  (r_txn_cnt)
    );

    // Xilinx 7-Series MIG DDR2 Controller
    mig_7series_0 mig (
        // Physical DDR2 pins
        .ddr2_addr           (ddr2_addr),
        .ddr2_ba             (ddr2_ba),
        .ddr2_cas_n          (ddr2_cas_n),
        .ddr2_ck_n           (ddr2_ck_n),
        .ddr2_ck_p           (ddr2_ck_p),
        .ddr2_cke            (ddr2_cke),
        .ddr2_ras_n          (ddr2_ras_n),
        .ddr2_we_n           (ddr2_we_n),
        .ddr2_dq             (ddr2_dq),
        .ddr2_dqs_n          (ddr2_dqs_n),
        .ddr2_dqs_p          (ddr2_dqs_p),
        .ddr2_cs_n           (ddr2_cs_n),
        .ddr2_dm             (ddr2_dm),
        .ddr2_odt            (ddr2_odt),
        // User Interface (UI)
        .app_addr            (app_addr),
        .app_cmd             (app_cmd),
        .app_en              (app_en),
        .app_wdf_data        (app_wdf_data),
        .app_wdf_end         (app_wdf_end),
        .app_wdf_wren        (app_wdf_wren),
        .app_wdf_mask        (app_wdf_mask),
        .app_rd_data         (app_rd_data),
        .app_rd_data_valid   (app_rd_data_valid),
        .app_rd_data_end     (),
        .app_rdy             (app_rdy),
        .app_wdf_rdy         (app_wdf_rdy),
        .app_sr_req          (1'b0),
        .app_ref_req         (1'b0),
        .app_zq_req          (1'b0),
        .app_sr_active       (),
        .app_ref_ack         (),
        .app_zq_ack          (),
        .ui_clk              (w_ui_clk),
        .ui_clk_sync_rst     (ui_clk_sync_rst),
        .init_calib_complete (init_calib_complete),
        .sys_clk_i           (sys_clk),
        .sys_rst             (sys_rst)
    );

endmodule