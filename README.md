REDRED


Team members -Nurbu, Nathan and Adam

Project Demo video link:https://drive.google.com/file/d/1FUrZLfii2BhF5s08OGRUPBPkyH9T5PWU/view?usp=sharing

Overview:Fpga as a media player was built using verilog on a nexys a7 fpga board. It reads an MPEG-2 video stream from a microSD card, decodes it on the FPGA, and stores the decoded frames in DDR2 memory for display over VGA. We demonstrated the system by playing Shrek on an external monitor with the goal of 1280 × 720 output at a 60 Hz refresh rate. The final demo shows video only with no output, has a lower resolution and lower refresh rate than what we had aimed for.

How to run the project:
Connect the Nexys A7 FPGA to your computer via USB and to a monitor via VGA. 
Open the Vivado project, set top as the design top and then generate the bitstream.
In Hardware Manager, program the FPGA with top.bit 
Insert the demo microSD card ( with the video formatted in mpeg 2)



Overview of the code structure: 
All the verilog module is inside sources_1/ and simulation under sim_1/

Top:
Connects the SD reader, decoder, frame buffers, clocks, and VGA output.

sd_spi_reader:	
Reads the configured range of microSD sectors over SPI and outputs one byte at a time.

mpeg2_ps_demux:
Extracts the compressed video stream from the MPEG-2 program stream.



frames_loader:	
Packs 16 compressed video bytes into one 128-bit word and holds it until the decoder accepts it.


Mpeg2_decoder:
Decodes the compressed words into pixel brightness and color values (YCbCr).

yuv420_to_rgb444_adapter:	
Converts the pixels to 12-bit RGB and centers the image within the 720p output.

ddr2_triple_buf_ctrl and ram_controller:
Manage frame buffers, schedule reads and writes, and connect to the DDR2 memory interface.

bram_3line_buf:	
Holds three scan lines on the FPGA so the display can read pixels at its own clock rate.

Vga_output:
Sends RGB pixels and horizontal and vertical synchronization signals to the monitor.
