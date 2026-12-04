`timescale 1ns / 1ps

module tb_vga_output;

    // Inputs to UUT
    reg clock_100mhz;
    reg reset;

    // Outputs from UUT
    wire [3:0] red;
    wire [3:0] green;
    wire [3:0] blue;
    wire hsync;
    wire vsync;
    wire test_clock;

    // Instantiate the Unit Under Test (UUT)
    vga_output uut (
        .clock_100mhz(clock_100mhz),
        .reset(reset),
        .red(red),
        .green(green),
        .blue(blue),
        .hsync(hsync),
        .vsync(vsync),
        // .TB_VGA_CLOCK(test_clock)
    );

    // 100 MHz clock generator (10 ns period -> toggle every 5 ns)
    initial begin
        clock_100mhz = 0;
        forever #5 clock_100mhz = ~clock_100mhz;
    end

    // Stimulus and simulation control
    initial begin
        // Assert reset initially
        reset = 1;
        #100;
        
        // Release reset
        reset = 0;

        // Wait for clk_wiz_0 to lock (MMCM/PLL takes ~1-5 us in simulation)
        wait(uut.locked == 1'b1);
        $display("[%0t ns] clk_wiz_0 locked! clock_vga is running.", $time);

        // Run long enough to observe multiple horizontal lines
        // (1 line @ 25 MHz = 800 * 40 ns = 32,000 ns = 32 us)
        // Note: 1 full frame (525 lines) takes ~16.8 ms (16,800,000 ns)
        #100000; // Run for 100 us (~3 scanlines)

        $display("[%0t ns] Simulation finished.", $time);
        $finish;
    end

endmodule