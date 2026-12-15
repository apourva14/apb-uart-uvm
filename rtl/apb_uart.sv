// apb_uart.sv -- APB3 UART (design under test). Top level: wiring + loopback mux.
// Spec: docs/spec.md
//
//   APB -> uart_regs --push--> sync_fifo (TX) --> uart_tx --+------------> txd (1 in loopback)
//              |      <--pop-- sync_fifo (RX) <-- uart_rx <-- loopback mux
//              |                                                +-- tx line (loopback = 1)
//              |                                                +-- sync_2ff <-- rxd (loopback = 0)
//              +--> INT_STATUS / INT_EN --> irq
`timescale 1ns/1ps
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

  localparam int CW = $clog2(FIFO_DEPTH) + 1;

  // Configuration
  logic        enable, parity_en, parity_odd, two_stop, loopback;
  logic [15:0] baud_div;

  // TX path
  logic       tx_push, tx_pop, tx_full, tx_empty, tx_busy, tx_done_pulse, tx_serial;
  logic [7:0] tx_wdata, tx_dout;
  logic [CW-1:0] tx_count;

  // RX path
  logic       rx_push, rx_pop, rx_full, rx_empty, rx_valid, rx_parity_err, rx_frame_err;
  logic       rxd_sync, rx_in;
  logic [7:0] rx_data, rx_dout;
  logic [CW-1:0] rx_count;

  // Events
  logic tx_idle, tx_idle_q;

  uart_regs u_regs (
    .pclk, .presetn,
    .psel, .penable, .pwrite, .paddr, .pwdata, .prdata, .pready, .pslverr,
    .enable, .parity_en, .parity_odd, .two_stop, .loopback, .baud_div,
    .tx_push, .tx_wdata, .tx_empty, .tx_full, .tx_busy,
    .rx_pop, .rx_rdata(rx_dout), .rx_empty, .rx_full,
    .evt_rx_data   (rx_valid && !rx_full),
    .evt_tx_done   (tx_idle && !tx_idle_q),
    .evt_rx_overrun(rx_valid &&  rx_full),
    .evt_parity_err(rx_valid && rx_parity_err),
    .evt_frame_err (rx_valid && rx_frame_err),
    .irq
  );

  sync_fifo #(.WIDTH(8), .DEPTH(FIFO_DEPTH)) u_tx_fifo (
    .clk(pclk), .rst_n(presetn),
    .push(tx_push), .pop(tx_pop), .din(tx_wdata), .dout(tx_dout),
    .full(tx_full), .empty(tx_empty), .count(tx_count)
  );

  uart_tx u_tx (
    .clk(pclk), .rst_n(presetn),
    .enable, .parity_en, .parity_odd, .two_stop, .baud_div,
    .fifo_empty(tx_empty), .fifo_dout(tx_dout), .fifo_pop(tx_pop),
    .txd(tx_serial), .busy(tx_busy), .done(tx_done_pulse)
  );

  // rxd is asynchronous to pclk: synchronize before any logic uses it.
  sync_2ff #(.RESET_VAL(1'b1)) u_rxd_sync (
    .clk(pclk), .rst_n(presetn), .d(rxd), .q(rxd_sync)
  );

  // Loopback: RX listens to the TX shifter (already synchronous, no
  // synchronizer needed); the external txd line stays idle.
  assign rx_in = loopback ? tx_serial : rxd_sync;
  assign txd   = loopback ? 1'b1      : tx_serial;

  uart_rx u_rx (
    .clk(pclk), .rst_n(presetn),
    .enable, .parity_en, .parity_odd, .two_stop, .baud_div,
    .rx_in,
    .data(rx_data), .valid(rx_valid), .parity_err(rx_parity_err), .frame_err(rx_frame_err)
  );

  assign rx_push = rx_valid;   // FIFO drops it if full (-> rx_overrun)

  sync_fifo #(.WIDTH(8), .DEPTH(FIFO_DEPTH)) u_rx_fifo (
    .clk(pclk), .rst_n(presetn),
    .push(rx_push), .pop(rx_pop), .din(rx_data), .dout(rx_dout),
    .full(rx_full), .empty(rx_empty), .count(rx_count)
  );

  // tx_done: rising edge of "TX FIFO empty and shifter idle". Reset to 1 so
  // reset release is not an event.
  assign tx_idle = tx_empty && !tx_busy;
  always_ff @(posedge pclk or negedge presetn) begin
    if (!presetn) tx_idle_q <= 1'b1;
    else          tx_idle_q <= tx_idle;
  end

  // Counts and the per-frame done pulse are for debug / the testbench.
  logic unused;
  assign unused = ^{tx_count, rx_count, tx_done_pulse};

endmodule
