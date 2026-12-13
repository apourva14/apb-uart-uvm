// uart_tx.sv -- transmit FSM: IDLE -> START -> DATA x8 -> PARITY? -> STOP x1/2.
// Pops the TX FIFO (first-word fall-through) when it starts a byte, and latches
// that frame's configuration at the same moment (spec section 4).
// While the FIFO has data, frames go back-to-back (STOP -> START directly).
module uart_tx (
  input  logic        clk,
  input  logic        rst_n,

  // Configuration (live register values; latched per frame)
  input  logic        enable,
  input  logic        parity_en,
  input  logic        parity_odd,
  input  logic        two_stop,
  input  logic [15:0] baud_div,

  // TX FIFO
  input  logic        fifo_empty,
  input  logic [7:0]  fifo_dout,
  output logic        fifo_pop,

  // Serial out and status
  output logic        txd,    // registered, idles high
  output logic        busy,   // a frame is in flight
  output logic        done    // one-cycle pulse at the end of each frame
);

  typedef enum logic [2:0] {IDLE, START, DATA, PARITY, STOP} state_t;
  state_t state;

  logic [15:0] div_q;       // latched, clamped clocks-per-bit
  logic [15:0] clk_cnt;     // counts clocks within one bit: 0 .. div_q-1
  logic [2:0]  bit_cnt;     // data bit index 0..7
  logic [7:0]  shreg;       // data shifter; shreg[0] is the bit on the line
  logic        par_en_q, two_stop_q, par_bit_q;
  logic        stop2_q;     // currently sending the second stop bit

  logic [15:0] div_clamped;
  logic        bit_end, last_stop, can_start;

  assign div_clamped = (baud_div < 16'd4) ? 16'd4 : baud_div;
  assign bit_end     = (state != IDLE) && (clk_cnt == div_q - 16'd1);
  assign last_stop   = !two_stop_q || stop2_q;
  assign can_start   = enable && !fifo_empty;
  assign fifo_pop    = can_start &&
                       ((state == IDLE) || (state == STOP && bit_end && last_stop));
  assign busy        = (state != IDLE);

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state      <= IDLE;
      txd        <= 1'b1;
      done       <= 1'b0;
      div_q      <= 16'd4;
      clk_cnt    <= '0;
      bit_cnt    <= '0;
      shreg      <= '0;
      par_en_q   <= 1'b0;
      two_stop_q <= 1'b0;
      par_bit_q  <= 1'b0;
      stop2_q    <= 1'b0;
    end else begin
      done <= 1'b0;
      if (state != IDLE) clk_cnt <= bit_end ? '0 : clk_cnt + 16'd1;

      if (fifo_pop) begin
        // Start a frame: latch data and configuration, drive the start bit.
        if (state == STOP) done <= 1'b1;   // previous frame just ended
        state      <= START;
        txd        <= 1'b0;
        shreg      <= fifo_dout;
        par_bit_q  <= parity_odd ? ~^fifo_dout : ^fifo_dout;
        par_en_q   <= parity_en;
        two_stop_q <= two_stop;
        div_q      <= div_clamped;
        clk_cnt    <= '0;
        bit_cnt    <= '0;
        stop2_q    <= 1'b0;
      end else if (bit_end) begin
        case (state)
          START: begin
            state <= DATA;
            txd   <= shreg[0];
          end
          DATA: begin
            if (bit_cnt == 3'd7) begin
              if (par_en_q) begin
                state <= PARITY;
                txd   <= par_bit_q;
              end else begin
                state <= STOP;
                txd   <= 1'b1;
              end
            end else begin
              bit_cnt <= bit_cnt + 3'd1;
              shreg   <= shreg >> 1;
              txd     <= shreg[1];
            end
          end
          PARITY: begin
            state <= STOP;
            txd   <= 1'b1;
          end
          STOP: begin
            if (!last_stop) begin
              stop2_q <= 1'b1;
            end else begin
              state <= IDLE;
              done  <= 1'b1;
            end
          end
          default: state <= IDLE;
        endcase
      end
    end
  end

endmodule
