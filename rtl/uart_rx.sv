// uart_rx.sv -- receive FSM with mid-bit sampling.
//   rx_in (already synchronous: sync_2ff output or the loopback path)
//   -> falling-edge detect -> wait div/2, confirm still low (else glitch: back
//   to IDLE) -> sample every div clocks (the middle of each bit), LSB first
//   -> check parity (if enabled) and the stop bit(s).
// frame_err = any stop bit sampled low (both are checked when two_stop = 1).
// RX returns to IDLE at the middle of the last stop bit, ready for the next
// start edge.
`timescale 1ns/1ps
module uart_rx (
  input  logic        clk,
  input  logic        rst_n,

  // Configuration (live register values; latched at the start edge)
  input  logic        enable,
  input  logic        parity_en,
  input  logic        parity_odd,
  input  logic        two_stop,
  input  logic [15:0] baud_div,

  // Serial in: must already be synchronous to clk
  input  logic        rx_in,

  // Received byte: data / parity_err / frame_err are valid while valid = 1
  output logic [7:0]  data,
  output logic        valid,       // 1-cycle pulse
  output logic        parity_err,
  output logic        frame_err
);

  // ---- Falling-edge detect ------------------------------------------------
  logic rx_prev, fall;
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) rx_prev <= 1'b1;
    else        rx_prev <= rx_in;
  end
  assign fall = rx_prev && !rx_in;

  // ---- Receive FSM ----------------------------------------------------------
  typedef enum logic [2:0] {IDLE, START, DATA, PARITY, STOP} state_t;
  state_t state;

  logic [15:0] div_q, clk_cnt;
  logic [2:0]  bit_cnt;
  logic [7:0]  shreg;
  logic        par_en_q, par_odd_q, two_stop_q, par_err_q;
  logic        stop2_q;      // sampling the second stop bit
  logic        ferr_q;       // first stop bit was low

  logic [15:0] div_clamped, half;
  logic        bit_end, half_end, par_expected;

  assign div_clamped  = (baud_div < 16'd4) ? 16'd4 : baud_div;
  assign half         = div_q >> 1;
  assign bit_end      = (clk_cnt == div_q - 16'd1);
  assign half_end     = (clk_cnt == half  - 16'd1);
  assign par_expected = par_odd_q ? ~^shreg : ^shreg;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state      <= IDLE;
      div_q      <= 16'd4;
      clk_cnt    <= '0;
      bit_cnt    <= '0;
      shreg      <= '0;
      par_en_q   <= 1'b0;
      par_odd_q  <= 1'b0;
      two_stop_q <= 1'b0;
      par_err_q  <= 1'b0;
      stop2_q    <= 1'b0;
      ferr_q     <= 1'b0;
      data       <= '0;
      valid      <= 1'b0;
      parity_err <= 1'b0;
      frame_err  <= 1'b0;
    end else begin
      valid <= 1'b0;
      case (state)
        IDLE: begin
          if (enable && fall) begin
            state      <= START;
            clk_cnt    <= '0;
            div_q      <= div_clamped;
            par_en_q   <= parity_en;
            par_odd_q  <= parity_odd;
            two_stop_q <= two_stop;
            par_err_q  <= 1'b0;
            stop2_q    <= 1'b0;
            ferr_q     <= 1'b0;
          end
        end

        START: begin
          if (half_end) begin
            clk_cnt <= '0;
            bit_cnt <= '0;
            if (rx_in) state <= IDLE;   // high again: glitch, not a start bit
            else       state <= DATA;
          end else begin
            clk_cnt <= clk_cnt + 16'd1;
          end
        end

        DATA: begin
          if (bit_end) begin
            clk_cnt <= '0;
            shreg   <= {rx_in, shreg[7:1]};   // LSB first
            if (bit_cnt != 3'd7) bit_cnt <= bit_cnt + 3'd1;
            else if (par_en_q)   state   <= PARITY;
            else                 state   <= STOP;
          end else begin
            clk_cnt <= clk_cnt + 16'd1;
          end
        end

        PARITY: begin
          if (bit_end) begin
            clk_cnt   <= '0;
            par_err_q <= (rx_in != par_expected);
            state     <= STOP;
          end else begin
            clk_cnt <= clk_cnt + 16'd1;
          end
        end

        STOP: begin
          if (bit_end) begin
            clk_cnt <= '0;
            if (two_stop_q && !stop2_q) begin
              stop2_q <= 1'b1;               // first of two stop bits
              ferr_q  <= !rx_in;
            end else begin
              data       <= shreg;
              valid      <= 1'b1;
              parity_err <= par_en_q && par_err_q;
              frame_err  <= ferr_q || !rx_in;  // any stop bit sampled low
              state      <= IDLE;
            end
          end else begin
            clk_cnt <= clk_cnt + 16'd1;
          end
        end

        default: state <= IDLE;
      endcase
    end
  end

endmodule
