/** main.v for Nexys A7 (xc7a100tcsg324-1)              ArchLab, Institute of Science Tokyo **/
/** DDR2 SDRAM: MT47H64M16HR-25E (128MB) of Nexys A7                                        **/
/*********************************************************************************************/
`default_nettype none

module test_ddr2 #(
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
    input  wire                        w_clk,      // 100 MHz board clock
    output wire [3:0]                  w_led,      // Status LEDs
    
    //EVERYTHING UNDER THIS LINE IS NECESSARY FOR DDR2 RAM
    //YOU WILL NEVER INTERACT WITH THESE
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

    // MIG User Interface Commands & Word Addressing (128-bit word = 8 x 16-bit DDR2 beats)
    localparam [APP_CMD_WIDTH-1:0]  CMD_WRITE = 3'b000;
    localparam [APP_CMD_WIDTH-1:0]  CMD_READ  = 3'b001;
    localparam [APP_ADDR_WIDTH-1:0] ADDR_STEP = 27'd8;
    localparam [23:0]               MAX_WORD  = 24'hff_ffff; // 2^24 words * 8B = 128 MB

    // FSM States (lower 3 bits match original w_led[2:0] encoding)
    localparam [3:0] S_WRITE_CMD  = 4'd0,
                     S_WRITE_WAIT = 4'd1,
                     S_READ_INIT  = 4'd2,
                     S_READ_CMD   = 4'd3,
                     S_READ_WAIT  = 4'd4,
                     S_DONE       = 4'd5;

    // Clocking & Reset
    wire sys_clk;             // 200 MHz reference clock for MIG
    wire locked;              // MMCM lock indicator
    wire sys_rst = locked;   // Hold MIG in reset until 200 MHz clock stabilizes
    wire w_ui_clk;            // 83.33 MHz MIG user interface clock (333.33 MHz / 4)
    wire ui_clk_sync_rst;     // Synchronous reset from MIG
    wire init_calib_complete; // DDR2 PHY calibration done

    clk_wiz_1 m0 (
        .clk_in1  (w_clk),
        .reset    (1'b0),
        .clk_out1 (sys_clk),
        .locked   (locked)
    );

    // MIG User Interface Signals
    reg  [APP_ADDR_WIDTH-1:0] r_app_addr     = {APP_ADDR_WIDTH{1'b0}};
    reg  [APP_CMD_WIDTH-1:0]  r_app_cmd      = CMD_WRITE;
    reg                       r_app_en       = 1'b0;
    reg                       r_app_wdf_wren = 1'b0;
    wire [APP_DATA_WIDTH-1:0] w_app_wdf_data = {4{32'h0000_0001}};
    wire [APP_MASK_WIDTH-1:0] w_app_wdf_mask = {APP_MASK_WIDTH{1'b0}};

    wire [APP_DATA_WIDTH-1:0] app_rd_data;
    wire                      app_rd_data_valid;
    wire                      app_rdy;
    wire                      app_wdf_rdy;

    // Test FSM Registers
    reg [3:0]  r_state = S_WRITE_CMD;
    reg [31:0] r_sum   = 32'd0;

    // Independent channel handshake completion flags
    wire cmd_done = !r_app_en       || app_rdy;
    wire wdf_done = !r_app_wdf_wren || app_wdf_rdy;

    always @(posedge w_ui_clk) begin
        if (ui_clk_sync_rst || !init_calib_complete) begin
            r_state        <= S_WRITE_CMD;
            r_app_addr     <= {APP_ADDR_WIDTH{1'b0}};
            r_app_cmd      <= CMD_WRITE;
            r_app_en       <= 1'b0;
            r_app_wdf_wren <= 1'b0;
            r_sum          <= 32'd0;
        end else begin
            case (r_state)
                // 1. Assert write command and write data simultaneously
                S_WRITE_CMD: begin
                    r_app_cmd      <= CMD_WRITE;
                    r_app_en       <= 1'b1;
                    r_app_wdf_wren <= 1'b1;
                    r_state        <= S_WRITE_WAIT;
                end

                // 2. Deassert command & data channels independently as each is accepted
                S_WRITE_WAIT: begin
                    if (r_app_en && app_rdy)
                        r_app_en <= 1'b0;
                    if (r_app_wdf_wren && app_wdf_rdy)
                        r_app_wdf_wren <= 1'b0;

                    if (cmd_done && wdf_done) begin
                        if (r_app_addr[26:3] == MAX_WORD) begin
                            r_state <= S_READ_INIT;
                        end else begin
                            r_app_addr <= r_app_addr + ADDR_STEP;
                            r_state    <= S_WRITE_CMD;
                        end
                    end
                end

                // 3. Reset address pointer before read sweep
                S_READ_INIT: begin
                    r_app_addr <= {APP_ADDR_WIDTH{1'b0}};
                    r_state    <= S_READ_CMD;
                end

                // 4. Issue read command
                S_READ_CMD: begin
                    r_app_cmd <= CMD_READ;
                    r_app_en  <= 1'b1;
                    r_state   <= S_READ_WAIT;
                end

                // 5. Deassert app_en once accepted; wait for read data to return
                S_READ_WAIT: begin
                    if (r_app_en && app_rdy)
                        r_app_en <= 1'b0;

                    if (app_rd_data_valid) begin
                        r_sum <= r_sum + app_rd_data[31:0];
                        if (r_app_addr[26:3] == MAX_WORD) begin
                            r_state <= S_DONE;
                        end else begin
                            r_app_addr <= r_app_addr + ADDR_STEP;
                            r_state    <= S_READ_CMD;
                        end
                    end
                end

                // 6. Done (expected r_sum = 2^24 * 1 = 32'h0100_0000)
                S_DONE: begin
                    r_app_en       <= 1'b0;
                    r_app_wdf_wren <= 1'b0;
                end

                default: r_state <= S_WRITE_CMD;
            endcase
        end
    end

    reg [25:0] r_hb = 26'd0;
    always @(posedge w_ui_clk) r_hb <= r_hb + 1'b1;
    
    assign w_led = {locked, ui_clk_sync_rst, init_calib_complete, r_hb[25]};

    // Virtual Input/Output debug core (clk, probe_in0, probe_in1)
    vio_0 vio0 (w_ui_clk, r_app_addr, r_sum);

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
        //EVERYTHING YOU CHANGE IS UNDER HERE DONT ASK WHY
        .app_addr            (r_app_addr),
        .app_cmd             (r_app_cmd),
        .app_en              (r_app_en),
        .app_wdf_data        (w_app_wdf_data),
        .app_wdf_end         (r_app_wdf_wren),
        .app_wdf_wren        (r_app_wdf_wren),
        .app_wdf_mask        (w_app_wdf_mask),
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
        //.device_temp_i       (12'd0),
        .sys_clk_i           (sys_clk),
        .sys_rst             (sys_rst)
    );

endmodule

`default_nettype wire