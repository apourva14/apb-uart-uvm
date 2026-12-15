// sync_2ff.sv -- two-flop synchronizer for a single asynchronous input bit.
// The first flop may go metastable when d changes near a clock edge; the
// second flop gives it a full clock cycle to resolve before any logic sees it.
// RESET_VAL is the line's idle level (1 for a UART line), so reset release
// never looks like an edge.
`timescale 1ns/1ps
module sync_2ff #(
  parameter logic RESET_VAL = 1'b1
) (
  input  logic clk,
  input  logic rst_n,
  input  logic d,      // asynchronous
  output logic q       // synchronous to clk, 2 cycles later
);
  logic meta;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      meta <= RESET_VAL;
      q    <= RESET_VAL;
    end else begin
      meta <= d;
      q    <= meta;
    end
  end
endmodule
