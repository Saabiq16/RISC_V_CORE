// mbox_stage2_reduce.sv
// Stage 2 combinational logic: first block of Wallace CSA levels.
// 18 -> 12 -> 8 -> 6 rows (17 partial products + 1 neg-correction row). This 3-level split (vs. Stage 3's remaining
// 3 levels) is the placeholder even split -- confirm against real STA
// numbers once Stage 4's adder is synthesized; Stage 4 may end up the
// deeper stage regardless of how this split lands.

module mbox_stage2_reduce #(
  parameter int NDIG  = 17,
  parameter int WIDTH = 68
) (
  input  logic [NDIG*WIDTH-1:0] pp_in_flat,
  input  logic [NDIG-1:0]       neg_in,        // +1 correction for row i, weight 2^(2i)
  output logic [6*WIDTH-1:0]    rows_out_flat   // 6 rows after 3 levels
);

  // All-flat wiring between chained levels -- no unpack/pack needed here
  // since mbox_wallace_level's ports are themselves flat vectors.
  logic [12*WIDTH-1:0] level1_out; // 18 -> 12
  logic [8*WIDTH-1:0]  level2_out; // 12 -> 8

  // Correction row: neg_in[i] at bit 2i. Positions never overlap, so all
  // NDIG corrections fit in a single row.
  logic [WIDTH-1:0] corr_row;
  always_comb begin
    corr_row = '0;
    for (int i = 0; i < NDIG; i++) corr_row[2*i] = neg_in[i];
  end

  mbox_wallace_level #(.NIN(NDIG+1), .WIDTH(WIDTH)) u_lvl1 (
    .rows_in_flat  ({corr_row, pp_in_flat}),
    .rows_out_flat (level1_out)
  );

  mbox_wallace_level #(.NIN(12), .WIDTH(WIDTH)) u_lvl2 (
    .rows_in_flat  (level1_out),
    .rows_out_flat (level2_out)
  );

  mbox_wallace_level #(.NIN(8), .WIDTH(WIDTH)) u_lvl3 (
    .rows_in_flat  (level2_out),
    .rows_out_flat (rows_out_flat)      // 8 -> 6
  );

endmodule
