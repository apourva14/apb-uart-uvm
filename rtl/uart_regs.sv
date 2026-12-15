// uart_regs.sv -- APB3 slave: address decode, registers, W1C interrupt
// status, PSLVERR, and the TX-push / RX-pop strobes. Register map: docs/spec.md.
// PREADY is always 1, so the access phase is exactly one cycle: prdata and
// pslverr are combinational in that cycle, and a DATA read pops the RX FIFO
// for exactly one cycle.
`timescale 1ns/1ps
module uart_regs (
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

  // Configuration out
  output logic        enable,
  output logic        parity_en,
  output logic        parity_odd,
  output logic        two_stop,
  output logic        loopback,
  output logic [15:0] baud_div,

  // TX FIFO write side
  output logic        tx_push,
  output logic [7:0]  tx_wdata,
  input  logic        tx_empty,
  input  logic        tx_full,
  input  logic        tx_busy,

  // RX FIFO read side
  output logic        rx_pop,
  input  logic [7:0]  rx_rdata,
  input  logic        rx_empty,
  input  logic        rx_full,

  // Hardware events (one-cycle pulses)
  input  logic        evt_rx_data,
  input  logic        evt_tx_done,
  input  logic        evt_rx_overrun,
  input  logic        evt_parity_err,
  input  logic        evt_frame_err,

  output logic        irq
);

  localparam logic [7:0] A_DATA       = 8'h00;
  localparam logic [7:0] A_STATUS     = 8'h04;
  localparam logic [7:0] A_CTRL       = 8'h08;
  localparam logic [7:0] A_BAUD_DIV   = 8'h0C;
  localparam logic [7:0] A_INT_EN     = 8'h10;
  localparam logic [7:0] A_INT_STATUS = 8'h14;

  logic [4:0]  ctrl_q;
  logic [15:0] baud_q;
  logic [4:0]  int_en_q;
  logic [4:0]  int_status_q;

  logic access, wr_en, rd_en, addr_hit;
  logic [4:0] evt, w1c;

  assign access = psel && penable;
  assign wr_en  = access &&  pwrite;
  assign rd_en  = access && !pwrite;

  always_comb begin
    case (paddr)
      A_DATA, A_STATUS, A_CTRL, A_BAUD_DIV, A_INT_EN, A_INT_STATUS: addr_hit = 1'b1;
      default:                                                      addr_hit = 1'b0;
    endcase
  end

  assign pready  = 1'b1;
  assign pslverr = access && !addr_hit;

  // ---- Register writes ------------------------------------------------------
  always_ff @(posedge pclk or negedge presetn) begin
    if (!presetn) begin
      ctrl_q   <= '0;
      baud_q   <= 16'h0364;
      int_en_q <= '0;
    end else if (wr_en) begin
      case (paddr)
        A_CTRL:     ctrl_q   <= pwdata[4:0];
        A_BAUD_DIV: baud_q   <= pwdata[15:0];
        A_INT_EN:   int_en_q <= pwdata[4:0];
        default:    ;  // DATA: FIFO strobe below; STATUS: RO; INT_STATUS: below
      endcase
    end
  end

  // ---- INT_STATUS: sticky, W1C, hardware set wins over software clear -----
  assign evt = {evt_frame_err, evt_parity_err, evt_rx_overrun, evt_tx_done, evt_rx_data};
  assign w1c = (wr_en && paddr == A_INT_STATUS) ? pwdata[4:0] : 5'b0;

  always_ff @(posedge pclk or negedge presetn) begin
    if (!presetn) int_status_q <= '0;
    else          int_status_q <= (int_status_q & ~w1c) | evt;
  end

  assign irq = |(int_status_q & int_en_q);

  // ---- FIFO strobes -----------------------------------------------------------
  assign tx_push  = wr_en && (paddr == A_DATA);   // FIFO drops it if full
  assign tx_wdata = pwdata[7:0];
  assign rx_pop   = rd_en && (paddr == A_DATA) && !rx_empty;

  // ---- Read mux (combinational, valid in the access phase) ------------------
  always_comb begin
    prdata = '0;
    if (rd_en) begin
      case (paddr)
        A_DATA:       prdata = rx_empty ? 32'h0 : {24'h0, rx_rdata};
        A_STATUS:     prdata = {27'h0, tx_busy, rx_full, rx_empty, tx_full, tx_empty};
        A_CTRL:       prdata = {27'h0, ctrl_q};
        A_BAUD_DIV:   prdata = {16'h0, baud_q};
        A_INT_EN:     prdata = {27'h0, int_en_q};
        A_INT_STATUS: prdata = {27'h0, int_status_q};
        default:      prdata = '0;
      endcase
    end
  end

  assign enable     = ctrl_q[0];
  assign parity_en  = ctrl_q[1];
  assign parity_odd = ctrl_q[2];
  assign two_stop   = ctrl_q[3];
  assign loopback   = ctrl_q[4];
  assign baud_div   = baud_q;

  // pwdata[31:16] is never stored (spec: unused bits ignore writes).
  logic unused;
  assign unused = ^pwdata[31:16];

endmodule
