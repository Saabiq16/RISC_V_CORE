
// -----------------------------------------------------------------------------
// tile_buf.sv : N x N operand tile buffer (used twice: one for A, one for B)
//
// Row-major addressing: addr = i*N + j  holds element [i][j].
//   - one write port (CPU / MMIO side)
//   - one combinational read port by address
//   - the whole tile is also exposed as a flat vector so an array/feeder can
//     read many elements in the same cycle:
//         element k  =  tile_flat[k*DATA_W +: DATA_W]   (k = i*N + j)
//     NOTE: slices of a flat vector are unsigned. Use $signed(...) when you
//     feed them to a signed PE.
//
// RESET_DATA = 0 removes the reset from the storage flops (smaller area in
// ASIC, but contents are X in simulation until written).
// -----------------------------------------------------------------------------
module tile_buf #(
  parameter int N          = 4,
  parameter int DATA_W     = 8,
  parameter bit RESET_DATA = 1'b1,
  localparam int DEPTH     = N*N,
  localparam int AW        = (DEPTH > 1) ? $clog2(DEPTH) : 1
) (
  input  logic                    clk,
  input  logic                    rst_n,
  // write port from processor / MMIO
  input  logic                    wr_en,
  input  logic [AW-1:0]           wr_addr,
  input  logic [DATA_W-1:0]       wr_data,
  // single-element read port (combinational) from decision logic
  input  logic [AW-1:0]           rd_addr,
  output logic [DATA_W-1:0]       rd_data,
  // whole tile, flat
  output logic [DEPTH*DATA_W-1:0] tile_flat
);

  logic [DATA_W-1:0] mem [0:DEPTH-1];

  generate
    // if reste_data=1 then the g_rst block will work and reset every memory location to 0
    if (RESET_DATA) begin : g_rst
      always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
          for (int k = 0; k < DEPTH; k++) mem[k] <= '0;
        end else if (wr_en && (wr_addr < DEPTH)) begin
          mem[wr_addr] <= wr_data;
        end
      end
    end else begin : g_norst
      always_ff @(posedge clk) begin
        if (wr_en && (wr_addr < DEPTH)) mem[wr_addr] <= wr_data;
      end
    end
  endgenerate

  assign rd_data = (rd_addr < DEPTH) ? mem[rd_addr] : '0;
//genvar is a special variable used in generate loops.
  genvar g;
  generate
    for (g = 0; g < DEPTH; g++) begin : g_flat
      assign tile_flat[g*DATA_W +: DATA_W] = mem[g];
    end
  endgenerate

endmodule
