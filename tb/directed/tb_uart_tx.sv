// tb_uart_tx.sv -- uart_tx on its own (Icarus: iverilog -g2012).
// Checks txd cycle by cycle against a frame the testbench builds itself, so
// it does not depend on uart_rx (a TX+RX pair can share a bug and still agree).
//   1. 0xA5, BAUD_DIV = 8, no parity, 1 stop bit (the guide's Day 3 test).
//   2. All 8 parity/stop combinations x random bytes, various divisors,
//      including divisors < 4 (behave as 4) and odd divisors.
//   3. Three bytes back-to-back: no idle cycles between frames; one done pulse.
//   4. Config changed mid-frame (both directions): the frame uses the config
//      latched at its start.
//   5. enable = 0 mid-frame: the frame finishes; the next byte waits.
`timescale 1ns/1ps
module tb_uart_tx;
  logic clk = 1'b0;
  logic rst_n;
  always #5 clk = ~clk;

  logic        enable = 1'b1, parity_en = 1'b0, parity_odd = 1'b0, two_stop = 1'b0;
  logic [15:0] baud_div = 16'd8;

  // TX FIFO model (first-word fall-through)
  logic [7:0] q [0:255];
  int         q_wr = 0, q_rd = 0;
  logic       fifo_empty, fifo_pop;
  logic [7:0] fifo_dout;
  assign fifo_empty = (q_wr == q_rd);
  assign fifo_dout  = q[q_rd[7:0]];

  logic txd, busy, done;
  int   n_pop = 0, n_done = 0;

  uart_tx dut (
    .clk, .rst_n, .enable, .parity_en, .parity_odd, .two_stop, .baud_div,
    .fifo_empty, .fifo_dout, .fifo_pop, .txd, .busy, .done
  );

  always @(posedge clk) begin
    if (fifo_pop) begin
      q_rd  <= q_rd + 1;
      n_pop <= n_pop + 1;
    end
    if (done) n_done <= n_done + 1;
  end

  int errors = 0;
  int seed   = 1;

  task automatic check(input bit cond, input string what);
    if (!cond) begin
      errors++;
      $display("  ERROR at %0t: %s", $time, what);
    end
  endtask

  function automatic int rnd(input int n);
    rnd = $unsigned($random(seed)) % n;
  endfunction

  task automatic push(input logic [7:0] b);
    q[q_wr[7:0]] = b;
    q_wr = q_wr + 1;
  endtask

  // Expected line bits for one frame, in time order: bit [0] is the start bit.
  function automatic logic [11:0] frame_bits(input logic [7:0] b, input bit p,
                                             input bit odd, input bit s2);
    logic [11:0] bits;
    int n;
    bits = '1;
    n = 0;
    bits[n] = 1'b0; n++;                                     // start
    for (int i = 0; i < 8; i++) begin bits[n] = b[i]; n++; end  // data, LSB first
    if (p) begin bits[n] = odd ? ~^b : ^b; n++; end          // parity
    // remaining bits stay 1: stop bit(s)
    frame_bits = bits;
  endfunction

  function automatic int frame_len(input bit p, input bit s2);
    frame_len = 1 + 8 + (p ? 1 : 0) + (s2 ? 2 : 1);
  endfunction

  // Samples txd one time step after each rising edge. Waits for the start bit
  // (or requires it immediately when back_to_back = 1), then checks every
  // cycle of every bit. Returns with the last stop-bit cycle as the current sample.
  task automatic expect_frame(input logic [7:0] b, input bit p, input bit odd,
                              input bit s2, input int div, input bit back_to_back,
                              input string tag);
    logic [11:0] bits;
    int n, k, bad;
    bits = frame_bits(b, p, odd, s2);
    n    = frame_len(p, s2);
    @(posedge clk); #1;
    if (back_to_back) begin
      check(txd === 1'b0, {tag, ": start bit did not follow the previous stop bit immediately"});
    end else begin
      k = 0;
      while (txd !== 1'b0 && k < 100) begin
        check(txd === 1'b1, {tag, ": line not idle-high before start bit"});
        @(posedge clk); #1;
        k++;
      end
      check(txd === 1'b0, {tag, ": no start bit"});
    end
    bad = 0;
    for (int i = 0; i < n; i++) begin
      for (int c = 0; c < div; c++) begin
        if (busy !== 1'b1 && bad < 3) begin
          bad++;
          check(1'b0, $sformatf("%s: busy low during bit %0d cycle %0d", tag, i, c));
        end
        if (txd !== bits[i] && bad < 3) begin
          bad++;
          check(1'b0, $sformatf("%s: bit %0d cycle %0d: txd=%b expected %b (byte %02h p=%0b odd=%0b 2s=%0b div=%0d)",
                                tag, i, c, txd, bits[i], b, p, odd, s2, div));
        end
        if (!(i == n - 1 && c == div - 1)) begin
          @(posedge clk); #1;
        end
      end
    end
  endtask

  // Call right after expect_frame for a frame that is NOT followed by another:
  // on the next cycle the shifter must be idle, and done must pulse only if the
  // FIFO is empty (spec: done = frame finished and FIFO empty).
  task automatic expect_end(input bit exp_done, input string tag);
    @(posedge clk); #1;
    check(!busy && txd === 1'b1, {tag, ": busy/txd not idle on the cycle after the last stop bit"});
    check(done === exp_done, $sformatf("%s: done=%b on the cycle after the frame, expected %b",
                                       tag, done, exp_done));
  endtask

  initial begin
    logic [7:0] b;
    int div, d0, p0, n_done0;
    logic [15:0] divs [0:5];

    if ($value$plusargs("seed=%d", seed)) ;
    $display("tb_uart_tx: seed=%0d", seed);
    $dumpfile("dump.vcd");
    $dumpvars(0, tb_uart_tx);
    divs[0] = 0; divs[1] = 3; divs[2] = 4; divs[3] = 7; divs[4] = 8; divs[5] = 16;

    rst_n = 1'b0;
    repeat (3) @(posedge clk);
    rst_n <= 1'b1;
    repeat (3) @(posedge clk);
    check(txd === 1'b1 && !busy && !done, "after reset: txd=1, not busy, no done");

    // 1. Guide's Day 3 test.
    $display("[1] 0xA5, div 8, 8N1");
    push(8'hA5);
    expect_frame(8'hA5, 0, 0, 0, 8, 0, "A5");
    @(posedge clk); #1;
    check(txd === 1'b1 && !busy, "A5: idle after the stop bit");
    check(done === 1'b1, "A5: done pulses right after the last stop bit");
    @(posedge clk); #1;
    check(done === 1'b0, "A5: done is a one-cycle pulse");
    check(n_pop == 1 && n_done == 1, $sformatf("A5: pops=%0d dones=%0d, expected 1/1", n_pop, n_done));

    // 2. Every parity/stop combination, random bytes and divisors.
    $display("[2] 8 config combinations x 4 bytes");
    for (int cfg = 0; cfg < 8; cfg++) begin
      for (int j = 0; j < 4; j++) begin
        parity_en  = cfg[0];
        parity_odd = cfg[1];
        two_stop   = cfg[2];
        baud_div   = divs[rnd(6)];
        div        = (baud_div < 4) ? 4 : int'(baud_div);
        b          = 8'(rnd(256));
        n_done0    = n_done;
        push(b);
        expect_frame(b, parity_en, parity_odd, two_stop, div, 0,
                     $sformatf("cfg%0d.%0d", cfg, j));
        expect_end(1'b1, $sformatf("cfg%0d.%0d", cfg, j));
        repeat (1) @(posedge clk); #1;
        check(n_done == n_done0 + 1, "one done pulse per isolated frame");
      end
    end

    // 3. Back-to-back: three bytes queued at once.
    $display("[3] back-to-back");
    parity_en = 1; parity_odd = 0; two_stop = 0; baud_div = 5;
    n_done0 = n_done;
    push(8'h01); push(8'h80); push(8'hFF);
    expect_frame(8'h01, 1, 0, 0, 5, 0, "b2b0");
    expect_frame(8'h80, 1, 0, 0, 5, 1, "b2b1");
    expect_frame(8'hFF, 1, 0, 0, 5, 1, "b2b2");
    repeat (2) @(posedge clk); #1;
    check(n_done == n_done0 + 1, $sformatf("back-to-back: %0d done pulses, expected 1 (FIFO empty only at the end)",
                                           n_done - n_done0));
    check(!busy && txd === 1'b1, "idle after burst");

    // 3b. Back-to-back with parity + two stop bits: the next start bit must
    //     come only after the second stop bit.
    parity_en = 1; parity_odd = 1; two_stop = 1; baud_div = 4;
    push(8'hC3); push(8'h3C);
    expect_frame(8'hC3, 1, 1, 1, 4, 0, "b2b2s0");
    expect_frame(8'h3C, 1, 1, 1, 4, 1, "b2b2s1");
    repeat (2) @(posedge clk); #1;
    check(!busy && txd === 1'b1, "idle after two-stop burst");

    // 4. Config change mid-frame.
    $display("[4] config change mid-frame");
    parity_en = 0; parity_odd = 0; two_stop = 0; baud_div = 8;
    push(8'h3C);
    fork
      expect_frame(8'h3C, 0, 0, 0, 8, 0, "midcfg");
      begin
        repeat (8 * 3) @(posedge clk);
        parity_en = 1; parity_odd = 1; two_stop = 1; baud_div = 12;
      end
    join
    expect_end(1'b1, "midcfg");
    // ...and the other direction: parity + 2 stop at the start, all off mid-frame.
    parity_en = 1; parity_odd = 0; two_stop = 1; baud_div = 6;
    push(8'hE1);
    fork
      expect_frame(8'hE1, 1, 0, 1, 6, 0, "midcfg2");
      begin
        repeat (6 * 4) @(posedge clk);
        parity_en = 0; parity_odd = 1; two_stop = 0; baud_div = 4;
      end
    join
    expect_end(1'b1, "midcfg2");
    parity_en = 0; parity_odd = 0; two_stop = 0; baud_div = 8;

    // 5. enable = 0 mid-frame: frame completes, next byte waits.
    $display("[5] enable = 0 mid-frame");
    p0 = n_pop;
    push(8'h5A); push(8'h6B);
    fork
      expect_frame(8'h5A, 0, 0, 0, 8, 0, "dis");
      begin
        repeat (8 * 2) @(posedge clk);
        enable = 0;
      end
    join
    expect_end(1'b0, "dis (FIFO not empty: no done)");
    repeat (100) @(posedge clk);
    check(n_pop == p0 + 1 && !busy && txd === 1'b1 && !fifo_empty,
          "enable=0: second byte not started");
    enable = 1;
    expect_frame(8'h6B, 0, 0, 0, 8, 0, "reenable");
    expect_end(1'b1, "reenable");

    repeat (5) @(posedge clk);
    if (errors == 0) $display("TB_UART_TX PASS");
    else             $fatal(1, "TB_UART_TX FAIL: %0d errors", errors);
    $finish;
  end

  initial begin
    #5ms;
    $fatal(1, "TB_UART_TX FAIL: global timeout");
  end
endmodule
