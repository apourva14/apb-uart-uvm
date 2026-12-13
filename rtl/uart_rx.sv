// uart_rx.sv -- receive FSM with input synchronizer and mid-bit sampling.
//   rxd_async -> 2-flop synchronizer -> falling-edge detect -> wait div/2,
//   confirm still low (else glitch: back to IDLE) -> sample every div clocks.
// Checks only the first stop bit and returns to IDLE at its center (spec 3).
module uart_rx (
  input  logic        clk,
  input  logic        rst_n,

  // Configuration (live register values; latched at the start edge)
  input  logic        enable,
  input  logic        parity_en,
  input  logic        parity_odd,
  input  logic [15:0] baud_div,

  // Serial in (asynchronous to clk)
  input  logic        rxd_async,

  // Received byte: data / parity_err / frame_err are valid while valid = 1
  output logic [7:0]  data,
  output logic        valid,
  output logic        parity_err,
  output logic        frame_err
);

  // ---- Synchronizer -------------------------------------------------------
  // rxd is asynchronous to clk: two flops before any logic uses it, so a
  // metastable first flop has a full cycle to resolve. Reset to 1 (idle line)
  // so reset release never looks like a start bit.
  logic rx_meta, rx_sync, rx_prev;
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      rx_meta <= 1'b1;
      rx_sync <= 1'b1;
      rx_prev <= 1'b1;
    end else begin
      rx_meta <= rxd_async;
      rx_sync <= rx_meta;
      rx_prev <= rx_sync;
    end
  end

  logic fall;
  assign fall = rx_prev && !rx_sync;

  // ---- Receive FSM ----------------------------------------------------------
  typedef enum logic [2:0] {IDLE, START, DATA, PARITY, STOP} state_t;
  state_t state;

  logic [15:0] div_q, clk_cnt;
  logic [2:0]  bit_cnt;
  logic [7:0]  shreg;
  logic        par_en_q, par_odd_q, par_err_q;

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
      par_err_q  <= 1'b0;
      data       <= '0;
      valid      <= 1'b0;
      parity_err <= 1'b0;
      frame_err  <= 1'b0;
    end else begin
      valid <= 1'b0;
      case (state)
        IDLE: begin
          if (enable && fall) begin
            state     <= START;
            clk_cnt   <= '0;
            div_q     <= div_clamped;
            par_en_q  <= parity_en;
            par_odd_q <= parity_odd;
            par_err_q <= 1'b0;
          end
        end

        START: begin
          if (half_end) begin
            clk_cnt <= '0;
            bit_cnt <= '0;
            if (rx_sync) state <= IDLE;   // high again: glitch, not a start bit
            else         state <= DATA;
          end else begin
            clk_cnt <= clk_cnt + 16'd1;
          end
        end

        DATA: begin
          if (bit_end) begin
            clk_cnt <= '0;
            shreg   <= {rx_sync, shreg[7:1]};  // LSB first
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
            par_err_q <= (rx_sync != par_expected);
            state     <= STOP;
          end else begin
            clk_cnt <= clk_cnt + 16'd1;
          end
        end

        STOP: begin
          if (bit_end) begin
            clk_cnt    <= '0;
            data       <= shreg;
            valid      <= 1'b1;
            parity_err <= par_en_q && par_err_q;
            frame_err  <= !rx_sync;            // stop bit sampled low
            state      <= IDLE;
          end else begin
            clk_cnt <= clk_cnt + 16'd1;
          end
        end

        default: state <= IDLE;
      endcase
    end
  end

endmodule
