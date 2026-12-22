// -----------------------------------------------------------------------------
// accel_shell.sv : common accelerator shell and its external port list
//
//   +---------------- accel_shell ------------------+
//   | tile_buf A --\                                |
//   |               >-- accel_engine --> result_buf |  --> rd_data
//   | tile_buf B --/   (per dataflow)               |
//   +-----------------------------------------------+
//
// EXTERNAL PORTS (the accelerator "interface"; later wrapped by MMIO regs):
//   wr_en, wr_sel, wr_addr, wr_data : load A (wr_sel=0) or B (wr_sel=1),
//                                     row-major, addr = i*N + j. Ignored while busy.
//   start                           : pulse; ignored while busy.
//   busy                            : high while the engine is computing.
//   done                            : sticky; set when a run finishes,
//                                     cleared by the next accepted start.
//   rd_addr, rd_data                : read C[i][j] at rd_addr = i*N + j (signed).
//
// ENGINE CONTRACT (what every dataflow's accel_engine must provide):
//   inputs : clk, rst_n, start (1-cycle pulse, only when idle),
//            a_tile_flat, b_tile_flat (stable while busy)
//   outputs: busy
//            done        1-cycle pulse when finished
//            res_cap_en  1-cycle pulse, res_flat valid in that cycle (OS, Cannon)
//            res_wr_*    single-result write port                     (WS)
//   Results must be written no later than the cycle of the done pulse.
//
// Each dataflow folder supplies its own file that defines module accel_engine.
// Compile exactly one of them with this shell. Same TB for all.
// -----------------------------------------------------------------------------
module accel_shell #(
  parameter int N      = 4,
  parameter int DATA_W = 8,
  parameter int ACC_W  = 32,
  localparam int DEPTH = N*N,
  localparam int AW    = (DEPTH > 1) ? $clog2(DEPTH) : 1
) (
  input  logic               clk,
  input  logic               rst_n,
  // operand load
  input  logic               wr_en,
  input  logic               wr_sel,     // 0 = A, 1 = B
  input  logic [AW-1:0]      wr_addr,
  input  logic [DATA_W-1:0]  wr_data,
  // control / status
  input  logic               start,
  output logic               busy,
  output logic               done,
  // result read
  input  logic [AW-1:0]      rd_addr,
  output logic [ACC_W-1:0]   rd_data
);

  logic start_fire, wr_ok;
  assign start_fire = start && !busy;
  assign wr_ok      = wr_en && !busy;

  // ---------------- operand tiles ----------------
  logic [DEPTH*DATA_W-1:0] a_tile_flat, b_tile_flat;
  logic [DATA_W-1:0]       unused_rd_a, unused_rd_b;

  tile_buf #(.N(N), .DATA_W(DATA_W)) u_a (
    .clk(clk), .rst_n(rst_n),
    .wr_en(wr_ok && !wr_sel), .wr_addr(wr_addr), .wr_data(wr_data),
    .rd_addr('0), .rd_data(unused_rd_a),
    .tile_flat(a_tile_flat)
  );

  tile_buf #(.N(N), .DATA_W(DATA_W)) u_b (
    .clk(clk), .rst_n(rst_n),
    .wr_en(wr_ok && wr_sel), .wr_addr(wr_addr), .wr_data(wr_data),
    .rd_addr('0), .rd_data(unused_rd_b),
    .tile_flat(b_tile_flat)
  );

  // ---------------- engine (dataflow specific) ----------------
  logic                   eng_done, res_cap_en, res_wr_en;
  //res_cap_en	Enable parallel result capture
  //res_wr_en	Enable single result write
  logic [DEPTH*ACC_W-1:0] res_flat; // for OS and Cannon 
  logic [AW-1:0]          res_wr_addr; // for WS
  logic [ACC_W-1:0]       res_wr_data;

  accel_engine #(.N(N), .DATA_W(DATA_W), .ACC_W(ACC_W)) u_eng (
    .clk(clk), .rst_n(rst_n),
    .start(start_fire),
    .a_tile_flat(a_tile_flat), .b_tile_flat(b_tile_flat),
    .busy(busy), .done(eng_done),
    .res_cap_en(res_cap_en), .res_flat(res_flat),
    .res_wr_en(res_wr_en), .res_wr_addr(res_wr_addr), .res_wr_data(res_wr_data)
  );

  // ---------------- results ----------------
  result_buf #(.N(N), .ACC_W(ACC_W)) u_res (
    .clk(clk), .rst_n(rst_n),
    .cap_en(res_cap_en), .cap_flat(res_flat),
    .wr_en(res_wr_en), .wr_addr(res_wr_addr), .wr_data(res_wr_data),
    .rd_addr(rd_addr), .rd_data(rd_data)
  );

  // sticky done
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n)          done <= 1'b0;
    else if (start_fire) done <= 1'b0;
    else if (eng_done)   done <= 1'b1;
  end

endmodule