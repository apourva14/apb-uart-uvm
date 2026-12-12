// apb_uart.sv -- APB3 UART (design under test)
// Spec: docs/spec.md
// STATUS: port list only. Outputs are tied off so the testbench compiles.
//         Replace the tie-offs with the real design in week 1.

// Remove this lint_off once the FIFOs use FIFO_DEPTH.
/* verilator lint_off UNUSEDPARAM */
module apb_uart #(
  parameter int FIFO_DEPTH = 16
) (
  input  logic        pclk,
  input  logic        presetn,

  // APB3 slave
  input  logic        psel,
  input  logic        penable,
  input  logic        pwrite,
  input  logic [7:0]  paddr,
  input  logic [31:0] pwdata,
  output logic [31:0] prdata,
  output logic        pready,
  output logic        pslverr,

  // Serial line
  input  logic        rxd,
  output logic        txd,

  // Interrupt (level, active high)
  output logic        irq
);

  // TODO(week 1): register block, TX/RX FIFOs, baud generator,
  //               TX shifter, RX sampler (mid-bit), interrupt logic.
  assign prdata  = '0;
  assign pready  = 1'b1;   // spec: no wait states
  assign pslverr = 1'b0;
  assign txd     = 1'b1;   // line idles high
  assign irq     = 1'b0;

  // Silence unused-input lint until the real design exists.
  logic unused;
  assign unused = ^{pclk, presetn, psel, penable, pwrite, paddr, pwdata, rxd};

endmodule
