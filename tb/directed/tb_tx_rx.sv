// tb_tx_rx.sv -- uart_tx wired straight into uart_rx (Icarus: iverilog -g2012).
//   1. 50 random bytes, each with random parity / stop bits / divisor
//      (including divisors < 4, which must behave as 4); each must arrive
//      unchanged, with no error flags and the exact frame length.
//   2. 20 bytes back-to-back: no idle time between frames.
//   3. Config changed mid-frame: the frame in flight is unaffected.
//   4. Injected errors on the line: parity error, framing error (first or
//      second stop bit low), glitch, break, and enable = 0.
// Run: iverilog -g2012 -o txrx.out tb/directed/tb_tx_rx.sv rtl/uart_tx.sv rtl/uart_rx.sv
//      vvp txrx.out +seed=123
`timescale 1ns/1ps
module tb_tx_rx;
  logic clk = 1'b0;
  logic rst_n;
  always #5 clk = ~clk;

  // ---- Configuration (shared by TX and RX, as in the real design) ---------
  logic        enable = 1'b1, parity_en = 1'b0, parity_odd = 1'b0, two_stop = 1'b0;
  logic [15:0] baud_div = 16'd8;

  // ---- TX FIFO model: array + indices (first-word fall-through) -----------
  logic [7:0] q [0:255];
  int         q_wr = 0, q_rd = 0;
  logic       fifo_empty, fifo_pop;
  logic [7:0] fifo_dout;
  assign fifo_empty = (q_wr == q_rd);
  assign fifo_dout  = q[q_rd[7:0]];

  // ---- DUTs ---------------------------------------------------------------
  logic txd, busy, done;
  logic line, force_en = 1'b0, force_val = 1'b1;
  logic [7:0] rx_data;
  logic rx_valid, rx_perr, rx_ferr;

  assign line = force_en ? force_val : txd;

  uart_tx u_tx (
    .clk, .rst_n, .enable, .parity_en, .parity_odd, .two_stop, .baud_div,
    .fifo_empty, .fifo_dout, .fifo_pop, .txd, .busy, .done
  );

  uart_rx u_rx (
    .clk, .rst_n, .enable, .parity_en, .parity_odd, .two_stop, .baud_div,
    .rx_in(line),
    .data(rx_data), .valid(rx_valid), .parity_err(rx_perr), .frame_err(rx_ferr)
  );

  // ---- Bookkeeping: cycle counter, pops, received bytes, frame timing ------
  longint cyc = 0;
  longint t_pop [0:255];
  longint t_done [0:255];
  int     n_done = 0;
  logic [7:0] got_data [0:255];
  logic       got_perr [0:255];
  logic       got_ferr [0:255];
  int         n_got = 0;

  always @(posedge clk) begin
    cyc <= cyc + 1;
    if (fifo_pop) begin
      t_pop[q_rd[7:0]] = cyc;
      q_rd <= q_rd + 1;
    end
    if (done) begin
      t_done[n_done[7:0]] = cyc;
      n_done <= n_done + 1;
    end
    if (rx_valid) begin
      got_data[n_got[7:0]] = rx_data;
      got_perr[n_got[7:0]] = rx_perr;
      got_ferr[n_got[7:0]] = rx_ferr;
      n_got <= n_got + 1;
    end
  end

  // ---- Helpers ------------------------------------------------------------
  int errors = 0;
  int seed   = 1;

  task automatic check(input bit cond, input string what);
    if (!cond) begin
      errors++;
      $display("  ERROR at %0t: %s", $time, what);
    end
  endtask

  function automatic int rnd(input int n);   // 0 .. n-1
    rnd = $unsigned($random(seed)) % n;
  endfunction

  function automatic int clamp(input logic [15:0] d);
    clamp = (d < 16'd4) ? 4 : int'(d);
  endfunction

  // Bits in one frame: start + 8 data + parity? + stop(s).
  function automatic int frame_bits(input bit p, input bit s2);
    frame_bits = 1 + 8 + (p ? 1 : 0) + (s2 ? 2 : 1);
  endfunction

  task automatic wait_rx(input int target, input int max_cycles, input string what);
    int k = 0;
    while (n_got < target && k < max_cycles) begin
      @(posedge clk);
      k++;
    end
    check(n_got >= target, {"timeout waiting for RX byte: ", what});
  endtask

  task automatic wait_tx_idle();
    while (!fifo_empty || busy) @(posedge clk);
    repeat (3) @(posedge clk);
  endtask

  // Drive one frame on the line directly (bypasses uart_tx).
  task automatic send_raw(input logic [7:0] b, input bit p_en, input bit p_odd,
                          input bit flip_parity, input bit stop_val, input int div,
                          input bit s2 = 1'b0, input bit stop2_val = 1'b1);
    logic pbit;
    pbit = (p_odd ? ~^b : ^b) ^ flip_parity;
    force_en <= 1'b1;
    force_val <= 1'b0; repeat (div) @(posedge clk);
    for (int i = 0; i < 8; i++) begin
      force_val <= b[i]; repeat (div) @(posedge clk);
    end
    if (p_en) begin
      force_val <= pbit; repeat (div) @(posedge clk);
    end
    force_val <= stop_val; repeat (div) @(posedge clk);
    if (s2) begin
      force_val <= stop2_val; repeat (div) @(posedge clk);
    end
    force_val <= 1'b1; repeat (div) @(posedge clk);
  endtask

  // ---- Test ---------------------------------------------------------------
  initial begin
    logic [7:0] b;
    int base, n, bits, div, exp_len;
    logic [15:0] divs [0:7];

    if ($value$plusargs("seed=%d", seed)) ;
    $display("tb_tx_rx: seed=%0d", seed);
    $dumpfile("dump.vcd");
    $dumpvars(0, tb_tx_rx);

    divs[0] = 0; divs[1] = 3; divs[2] = 4; divs[3] = 5;
    divs[4] = 7; divs[5] = 8; divs[6] = 8; divs[7] = 13;

    rst_n = 1'b0;
    repeat (3) @(posedge clk);
    rst_n <= 1'b1;
    repeat (3) @(posedge clk);
    check(txd === 1'b1, "txd idles high after reset");
    check(n_got == 0,   "no RX byte after reset");

    // 1. 50 random bytes, random config per byte.
    $display("[1] 50 random bytes, random parity/stop/divisor");
    for (int i = 0; i < 50; i++) begin
      parity_en  = rnd(2);
      parity_odd = rnd(2);
      two_stop   = rnd(2);
      baud_div   = divs[rnd(8)];
      b          = rnd(256);
      base       = n_got;
      q[q_wr[7:0]] = b;
      q_wr       = q_wr + 1;
      div        = clamp(baud_div);
      bits       = frame_bits(parity_en, two_stop);
      wait_rx(base + 1, 2 * bits * div + 20, $sformatf("byte %0d", i));
      wait_tx_idle();
      check(got_data[base[7:0]] === b,
            $sformatf("byte %0d: sent %02h got %02h (p=%0b odd=%0b 2s=%0b div=%0d)",
                      i, b, got_data[base[7:0]], parity_en, parity_odd, two_stop, baud_div));
      check(got_perr[base[7:0]] === 1'b0 && got_ferr[base[7:0]] === 1'b0,
            $sformatf("byte %0d: unexpected error flag", i));
      // done is registered: it is seen one cycle after the last stop bit ends.
      exp_len = bits * div + 1;
      check(t_done[(n_done - 1) & 255] - t_pop[(q_rd - 1) & 255] == exp_len,
            $sformatf("byte %0d: frame length %0d cycles, expected %0d", i,
                      t_done[(n_done - 1) & 255] - t_pop[(q_rd - 1) & 255], exp_len));
    end

    // 2. Back-to-back: 20 bytes queued at once, one config.
    $display("[2] 20 bytes back-to-back");
    parity_en = 1'b1; parity_odd = 1'b1; two_stop = 1'b1; baud_div = 16'd8;
    base = n_got;
    n    = 20;
    for (int i = 0; i < n; i++) begin
      q[q_wr[7:0]] = 8'(rnd(256));
      q_wr = q_wr + 1;
    end
    bits = frame_bits(1, 1);
    wait_rx(base + n, n * bits * 8 + 50, "back-to-back burst");
    wait_tx_idle();
    for (int i = 0; i < n; i++)
      check(got_data[(base + i) & 255] === q[(q_wr - n + i) & 255] &&
            !got_perr[(base + i) & 255] && !got_ferr[(base + i) & 255],
            $sformatf("burst byte %0d", i));
    check(t_done[(n_done - 1) & 255] - t_pop[(q_wr - n) & 255] == n * bits * 8 + 1,
          "burst: frames are back-to-back with no idle time");

    // 3. Config written mid-frame does not affect the frame in flight.
    $display("[3] config change mid-frame");
    parity_en = 1'b0; parity_odd = 1'b0; two_stop = 1'b0; baud_div = 16'd8;
    base = n_got;
    q[q_wr[7:0]] = 8'h5A; q_wr = q_wr + 1;
    repeat (8 * 3) @(posedge clk);                  // inside data bit 2
    parity_en = 1'b1; two_stop = 1'b1; baud_div = 16'd13;
    wait_rx(base + 1, 400, "mid-frame config byte");
    wait_tx_idle();
    check(got_data[base[7:0]] === 8'h5A && !got_perr[base[7:0]] && !got_ferr[base[7:0]],
          "mid-frame config: byte unchanged, no errors");
    check(t_done[(n_done - 1) & 255] - t_pop[(q_rd - 1) & 255] == frame_bits(0, 0) * 8 + 1,
          "mid-frame config: frame used the config latched at the start bit");

    // 4a. Parity error (even and odd).
    $display("[4] injected line errors");
    baud_div = 16'd8; two_stop = 1'b0; parity_en = 1'b1;
    for (int odd = 0; odd < 2; odd++) begin
      parity_odd = odd[0];
      base = n_got;
      send_raw(8'hC6, 1'b1, odd[0], 1'b1, 1'b1, 8);
      wait_rx(base + 1, 50, "parity-error byte");
      check(got_data[base[7:0]] === 8'hC6 && got_perr[base[7:0]] === 1'b1 &&
            got_ferr[base[7:0]] === 1'b0,
            $sformatf("parity error flagged (odd=%0d), byte still delivered", odd));
      base = n_got;
      send_raw(8'hC7, 1'b1, odd[0], 1'b0, 1'b1, 8);
      wait_rx(base + 1, 50, "good parity byte");
      check(got_data[base[7:0]] === 8'hC7 && !got_perr[base[7:0]] && !got_ferr[base[7:0]],
            $sformatf("correct parity accepted (odd=%0d)", odd));
    end

    // 4b. Framing error: stop bit low.
    parity_en = 1'b0;
    base = n_got;
    send_raw(8'h3C, 1'b0, 1'b0, 1'b0, 1'b0, 8);
    wait_rx(base + 1, 50, "frame-error byte");
    check(got_data[base[7:0]] === 8'h3C && got_ferr[base[7:0]] === 1'b1 &&
          got_perr[base[7:0]] === 1'b0, "framing error flagged, byte still delivered");
    base = n_got;
    send_raw(8'h81, 1'b0, 1'b0, 1'b0, 1'b1, 8);
    wait_rx(base + 1, 50, "byte after framing error");
    check(got_data[base[7:0]] === 8'h81 && !got_ferr[base[7:0]], "RX recovers after framing error");

    // 4b'. Two stop bits: either one low is a framing error.
    two_stop = 1'b1;
    for (int k = 0; k < 3; k++) begin
      base = n_got;
      // k=0: both stop bits good; k=1: first low; k=2: second low
      send_raw(8'hA6 + 8'(k), 1'b0, 1'b0, 1'b0, (k != 1), 8, 1'b1, (k != 2));
      wait_rx(base + 1, 50, "two-stop byte");
      check(got_data[base[7:0]] === 8'hA6 + 8'(k) && got_ferr[base[7:0]] === (k != 0),
            $sformatf("two stop bits, case %0d: frame_err=%0b expected %0b",
                      k, got_ferr[base[7:0]], (k != 0)));
    end
    two_stop = 1'b0;
    force_val <= 1'b1; repeat (16) @(posedge clk);

    // 4c. Glitches shorter than half a bit are ignored.
    base = n_got;
    force_en <= 1'b1;
    force_val <= 1'b0; @(posedge clk);   force_val <= 1'b1; repeat (40) @(posedge clk);
    force_val <= 1'b0; repeat (3) @(posedge clk); force_val <= 1'b1; repeat (200) @(posedge clk);
    check(n_got == base, "glitches (1 and 3 cycles, div=8) produce no byte");
    send_raw(8'h42, 1'b0, 1'b0, 1'b0, 1'b1, 8);
    wait_rx(base + 1, 50, "byte after glitches");
    check(got_data[base[7:0]] === 8'h42 && !got_ferr[base[7:0]], "RX works after glitches");

    // 4d. Break: line held low for 30 bit times -> one frame_err byte of 0,
    //     then nothing until the line goes high and a new start bit arrives.
    base = n_got;
    force_val <= 1'b0; repeat (30 * 8) @(posedge clk);
    check(n_got == base + 1, $sformatf("break gives exactly one byte (got %0d)", n_got - base));
    check(got_data[base[7:0]] === 8'h00 && got_ferr[base[7:0]] === 1'b1, "break byte = 00 with frame_err");
    force_val <= 1'b1; repeat (20) @(posedge clk);
    base = n_got;
    send_raw(8'hE7, 1'b0, 1'b0, 1'b0, 1'b1, 8);
    wait_rx(base + 1, 50, "byte after break");
    check(got_data[base[7:0]] === 8'hE7 && !got_ferr[base[7:0]], "RX recovers after break");
    force_en <= 1'b0;

    // 4e. enable = 0: TX does not start, RX ignores the line.
    enable = 1'b0;
    base = n_got;
    q[q_wr[7:0]] = 8'h99; q_wr = q_wr + 1;
    repeat (200) @(posedge clk);
    check(!fifo_empty && !busy && txd === 1'b1, "enable=0: TX does not start a frame");
    send_raw(8'h11, 1'b0, 1'b0, 1'b0, 1'b1, 8);
    force_en <= 1'b0;
    check(n_got == base, "enable=0: RX ignores the line");
    enable = 1'b1;
    wait_rx(base + 1, 200, "queued byte after enable");
    check(got_data[base[7:0]] === 8'h99, "enable=1: queued byte is sent");
    wait_tx_idle();

    if (errors == 0) $display("TB_TX_RX PASS (%0d bytes received)", n_got);
    else             $fatal(1, "TB_TX_RX FAIL: %0d errors", errors);
    $finish;
  end

  initial begin
    #50ms;
    $fatal(1, "TB_TX_RX FAIL: global timeout");
  end
endmodule
