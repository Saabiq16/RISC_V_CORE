// mem_wrap_sky130: same ports as mem_wrap_sim, built on the OpenRAM macro
// sky130_sram_2kbyte_1rw1r_32x512_8 (512 words x 32 bit, 4 byte masks).
// Port 0 (read/write) serves the core.
// Port 1 (read only) is a read-back port: while rb_en = 1, word rb_addr is
// read and appears on rb_data. It lets a tester read data memory from outside.
// The macro uses active-low csb/web, so en, we and rb_en are inverted here.
// Power pins vccd1/vssd1 are not in this module: the PDN stage connects them.
module mem_wrap_sky130 #(
    parameter AW = 9
)(
    input  logic          clk,
    input  logic          en,
    input  logic          we,
    input  logic [3:0]    be,
    input  logic [AW-1:0] addr,
    input  logic [31:0]   wdata,
    output logic [31:0]   rdata,
    input  logic          rb_en,
    input  logic [AW-1:0] rb_addr,
    output logic [31:0]   rb_data
);
    // the macro has exactly 512 words (simulation check only, skipped by synthesis)
`ifndef SYNTHESIS
    initial if (AW != 9) $error("mem_wrap_sky130 needs AW = 9 (2 KB macro)");
`endif

    sky130_sram_2kbyte_1rw1r_32x512_8 u_sram (
        .clk0   (clk),
        .csb0   (~en),
        .web0   (~we),
        .wmask0 (be),
        .addr0  (addr),
        .din0   (wdata),
        .dout0  (rdata),
        .clk1   (clk),
        .csb1   (~rb_en),
        .addr1  (rb_addr),
        .dout1  (rb_data)
    );
endmodule
