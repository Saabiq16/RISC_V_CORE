// -----------------------------------------------------------------------------
// ref/accel_engine.sv : BEHAVIOURAL reference engine (not a real array)
//
// Computes C = A*B with plain loops and reports done after a fixed latency.
// Purpose: validate accel_shell + the testbench BEFORE the real OS / Cannon /
// WS engines exist. Replace by compiling os/accel_engine.sv etc. instead.
// Not for synthesis.
//
// Timing: start accepted in cycle S  ->  done pulse in cycle S + LATENCY + 1.
// -----------------------------------------------------------------------------
module accel_engine #(
  parameter int N       = 4,
  parameter int DATA_W  = 8,
  parameter int ACC_W   = 32,
  parameter int LATENCY = 11, //3*N-1, // 3*N-1 is the minimum latency for a real systolic array
  localparam int DEPTH  = N*N,
  localparam int AW     = (DEPTH > 1) ? $clog2(DEPTH) : 1
) (
  input  logic                     clk,
  input  logic                     rst_n,
  input  logic                     start,
  input  logic [DEPTH*DATA_W-1:0]  a_tile_flat,
  input  logic [DEPTH*DATA_W-1:0]  b_tile_flat,
  output logic                     busy,
  output logic                     done,
  output logic                     res_cap_en,
  output logic [DEPTH*ACC_W-1:0]   res_flat,
  output logic                     res_wr_en,
  output logic [AW-1:0]            res_wr_addr,
  output logic [ACC_W-1:0]         res_wr_data
);

  // C = A*B (signed), flat in/out
  always_comb begin
    logic signed [ACC_W-1:0] s;
    logic signed [DATA_W-1:0] x, y;
    res_flat = '0;
    for (int i = 0; i < N; i++)
      for (int j = 0; j < N; j++) begin
        s = '0;
        for (int k = 0; k < N; k++) begin
          x = a_tile_flat[(i*N+k)*DATA_W +: DATA_W];
          y = b_tile_flat[(k*N+j)*DATA_W +: DATA_W];
          s = s + x*y;
        end
        res_flat[(i*N+j)*ACC_W +: ACC_W] = s;
      end
  end

  assign res_wr_en   = 1'b0;
  assign res_wr_addr = '0;
  assign res_wr_data = '0;

  logic [7:0] cnt;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      busy <= 1'b0; done <= 1'b0; res_cap_en <= 1'b0; cnt <= '0;
    end else begin
      done       <= 1'b0;
      res_cap_en <= 1'b0;
      if (start && !busy) begin
        busy <= 1'b1; cnt <= '0;
      end else if (busy) begin
        cnt <= cnt + 1'b1;
        if (cnt == LATENCY-1) begin
          busy <= 1'b0; done <= 1'b1; res_cap_en <= 1'b1;
        end
      end
    end
  end

endmodule