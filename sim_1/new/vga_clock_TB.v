`timescale 1ns / 1ps

module vga_clock_TB;

    reg reset;
    reg clock_in;

    wire clock_out;
    wire locked;

    clk_wiz_0 c0 (
        .reset(reset),
        .clk_in1(clock_in),
        .clk_out1(clock_out),
        .locked(locked)
    );

    // 1. Free-running 100 MHz clock (10 ns period)
    initial clock_in = 0;
    always #5 clock_in = ~clock_in;

    // 2. Clean reset sequence and simulation runtime
    initial begin
        reset = 1;
        #100;          // Hold reset high for 100 ns (10 clock cycles)
        reset = 0;     // Release reset

        // Wait until the PLL/MMCM locks (takes a few microseconds)
        wait(locked == 1'b1);
        $display("[%0t ns] Locked! clock_out is now active.", $time);

        #500;          // Observe clock_out toggling for 500 ns
        $finish;
    end

endmodule