module instruction_memory #(
    parameter IMEM_ADDR_BITS = 10,                 // log2(number of words); 10 = 1K words = 4 KB
    parameter HEX_FILE       = "instructions.hex"  // default, overridden by +HEX=<file>
)(
    input  logic [31:0] address,
    output logic [31:0] instruction
);

    localparam NUM_WORDS = 1 << IMEM_ADDR_BITS;

    logic [31:0] memory [0:NUM_WORDS-1];
    string hex_path;

    initial begin
        if (!$value$plusargs("HEX=%s", hex_path)) hex_path = HEX_FILE;
        $readmemh(hex_path, memory);
    end

    assign instruction = memory[address[IMEM_ADDR_BITS+1:2]]; // word-aligned access

endmodule
