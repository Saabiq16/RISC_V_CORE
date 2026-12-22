// -----------------------------------------------------------------------------
// result_buf.sv : N x N result buffer (32-bit entries), row-major addressing
//
// Two ways to fill it, so one buffer serves all three dataflows:
//   cap_en = 1 : capture ALL N*N values in parallel from cap_flat
//                (OS and Cannon: the accumulators hold the finished tile)
//   wr_en  = 1 : write ONE value (WS: results leave the array one by one)
// cap_en has priority. The engine should not assert both in the same cycle.
//
// Read: rd_data = C[i][j] for rd_addr = i*N + j (combinational).
// Values are two's complement; interpret as signed.
// -----------------------------------------------------------------------------
module result_buf #(
  parameter int N      = 4,
  parameter int ACC_W  = 32,
  localparam int DEPTH = N*N,
  localparam int AW    = (DEPTH > 1) ? $clog2(DEPTH) : 1
) (
  input  logic                    clk,
  input  logic                    rst_n,
  // parallel capture
  input  logic                    cap_en,
  input  logic [DEPTH*ACC_W-1:0]  cap_flat,
  // single write
  input  logic                    wr_en,
  input  logic [AW-1:0]           wr_addr,
  input  logic [ACC_W-1:0]        wr_data,
  // read
  input  logic [AW-1:0]           rd_addr,
  output logic [ACC_W-1:0]        rd_data
);

  logic [ACC_W-1:0] mem [0:DEPTH-1];

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      for (int k = 0; k < DEPTH; k++) mem[k] <= '0;
    end else if (cap_en) begin
      for (int k = 0; k < DEPTH; k++) mem[k] <= cap_flat[k*ACC_W +: ACC_W]; // for cannon and OS, capture all N*N values in parallel from cap_flat
    end else if (wr_en && (wr_addr < DEPTH)) begin
      mem[wr_addr] <= wr_data; // for WS, write one value at a time
    end
  end

  assign rd_data = (rd_addr < DEPTH) ? mem[rd_addr] : '0;

endmodule