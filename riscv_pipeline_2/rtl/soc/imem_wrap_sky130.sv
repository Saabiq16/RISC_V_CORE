`timescale 1ns/1ps

// imem_wrap_sky130: instruction memory built on the OpenRAM macro
// sky130_sram_2kbyte_1rw1r_32x512_8 (512 words x 32 bit), using its two ports
// for two different jobs, so no mux is needed:
//   port 0 = loader, write only (all four bytes), enabled by load_en
//   port 1 = fetch,  read only, switched off while load_en = 1
// The macro uses active-low csb/web. Power pins vccd1/vssd1 are not in this
// module: the PDN stage connects them.
// Read timing is the same as mem_wrap_sky130: address sampled at a rising
// edge, data valid in the second half of the next cycle.
module imem_wrap_sky130 #(
    parameter AW = 9
)(
    input  logic          clk,
    // loader side
    input  logic          load_en,
    input  logic [AW-1:0] load_addr,
    input  logic [31:0]   load_data,
    // fetch side
    input  logic [AW-1:0] fetch_addr,
    output logic [31:0]   fetch_data
);
    // the macro has exactly 512 words (simulation check only, skipped by synthesis)
`ifndef SYNTHESIS
    initial if (AW != 9) $error("imem_wrap_sky130 needs AW = 9 (2 KB macro)");
`endif

    logic [31:0] dout0_unused;

    sky130_sram_2kbyte_1rw1r_32x512_8 u_sram (
        // port 0: loader (write all four bytes while load_en = 1)
        .clk0   (clk),
        .csb0   (~load_en),
        .web0   (~load_en),
        .wmask0 (4'b1111),
        .addr0  (load_addr),
        .din0   (load_data),
        .dout0  (dout0_unused),
        // port 1: core fetch (read only, off while loading)
        .clk1   (clk),
        .csb1   (load_en),
        .addr1  (fetch_addr),
        .dout1  (fetch_data)
    );
endmodule
