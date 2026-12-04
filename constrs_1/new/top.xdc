## ============================================================================
## 1. Clock and Reset Constraints
## ============================================================================
set_property -dict { PACKAGE_PIN E3    IOSTANDARD LVCMOS33 } [get_ports { clock_100mhz }]; #IO_L12P_T1_MRCC_35 Sch=clk100mhz
create_clock -add -name sys_clk_pin -period 10.00 -waveform {0 5} [get_ports {clock_100mhz}];

set_property -dict { PACKAGE_PIN REPLACE_WITH_RST_PIN IOSTANDARD LVCMOS33 } [get_ports reset]

## ============================================================================
## 2. Status LEDs (w_led[3:0])
## ============================================================================
set_property -dict { PACKAGE_PIN REPLACE_WITH_LED0_PIN IOSTANDARD LVCMOS33 } [get_ports {w_led[0]}]
set_property -dict { PACKAGE_PIN REPLACE_WITH_LED1_PIN IOSTANDARD LVCMOS33 } [get_ports {w_led[1]}]
set_property -dict { PACKAGE_PIN REPLACE_WITH_LED2_PIN IOSTANDARD LVCMOS33 } [get_ports {w_led[2]}]
set_property -dict { PACKAGE_PIN REPLACE_WITH_LED3_PIN IOSTANDARD LVCMOS33 } [get_ports {w_led[3]}]

## ============================================================================
## 3. VGA Output Pins (4-bit RGB + HSYNC/VSYNC + TB_VGA_CLOCK)
## ============================================================================
set_property -dict { PACKAGE_PIN REPLACE_WITH_VGA_R0 IOSTANDARD LVCMOS33 } [get_ports {vga_red[0]}]
set_property -dict { PACKAGE_PIN REPLACE_WITH_VGA_R1 IOSTANDARD LVCMOS33 } [get_ports {vga_red[1]}]
set_property -dict { PACKAGE_PIN REPLACE_WITH_VGA_R2 IOSTANDARD LVCMOS33 } [get_ports {vga_red[2]}]
set_property -dict { PACKAGE_PIN REPLACE_WITH_VGA_R3 IOSTANDARD LVCMOS33 } [get_ports {vga_red[3]}]

set_property -dict { PACKAGE_PIN REPLACE_WITH_VGA_G0 IOSTANDARD LVCMOS33 } [get_ports {vga_green[0]}]
set_property -dict { PACKAGE_PIN REPLACE_WITH_VGA_G1 IOSTANDARD LVCMOS33 } [get_ports {vga_green[1]}]
set_property -dict { PACKAGE_PIN REPLACE_WITH_VGA_G2 IOSTANDARD LVCMOS33 } [get_ports {vga_green[2]}]
set_property -dict { PACKAGE_PIN REPLACE_WITH_VGA_G3 IOSTANDARD LVCMOS33 } [get_ports {vga_green[3]}]

set_property -dict { PACKAGE_PIN REPLACE_WITH_VGA_B0 IOSTANDARD LVCMOS33 } [get_ports {vga_blue[0]}]
set_property -dict { PACKAGE_PIN REPLACE_WITH_VGA_B1 IOSTANDARD LVCMOS33 } [get_ports {vga_blue[1]}]
set_property -dict { PACKAGE_PIN REPLACE_WITH_VGA_B2 IOSTANDARD LVCMOS33 } [get_ports {vga_blue[2]}]
set_property -dict { PACKAGE_PIN REPLACE_WITH_VGA_B3 IOSTANDARD LVCMOS33 } [get_ports {vga_blue[3]}]

set_property -dict { PACKAGE_PIN REPLACE_WITH_HSYNC  IOSTANDARD LVCMOS33 } [get_ports vga_hsync]
set_property -dict { PACKAGE_PIN REPLACE_WITH_VSYNC  IOSTANDARD LVCMOS33 } [get_ports vga_vsync]


## ============================================================================
## 5. Asynchronous Clock Domain Crossing (CDC)
## ============================================================================
set_clock_groups -asynchronous \
    -group [get_clocks -of_objects [get_pins -hierarchical -filter {NAME =~ "*m0*clk_out1*"}]] \
    -group [get_clocks -of_objects [get_pins -hierarchical -filter {NAME =~ "*u_ram_ctrl*ui_clk*"}]] \
    -group [get_clocks -of_objects [get_pins -hierarchical -filter {NAME =~ "*u_vga*"}]]