// tb_fifo.sv -- directed smoke test for sync_fifo (Icarus: iverilog -g2012).
// Fill to full, push one more (ignored), drain and check order, pop when
// empty (ignored), then push+pop in the same cycle. Runs for DEPTH = 16
// (the design's value) and DEPTH = 5 (non-power-of-2 wrap).
`timescale 1ns/1ps
module tb_fifo;
  logic clk = 1'b0;
  logic rst_n;
  always #5 clk = ~clk;

  int errors = 0;

  initial begin
    $dumpfile("dump.vcd");
    $dumpvars(0, tb_fifo);
    rst_n = 1'b0;
    repeat (3) @(posedge clk);
    rst_n <= 1'b1;
  end

  fifo_check #(.DEPTH(16)) c16 (.clk, .rst_n);
  fifo_check #(.DEPTH(5))  c5  (.clk, .rst_n);

  initial begin
    wait (rst_n === 1'b1);
    fork
      c16.run();
      c5.run();
    join
    errors = c16.errors + c5.errors;
    if (errors == 0) $display("TB_FIFO PASS");
    else             $fatal(1, "TB_FIFO FAIL: %0d errors", errors);
    $finish;
  end
endmodule

// One FIFO instance plus the checks for it.
module fifo_check #(parameter int DEPTH = 16) (input logic clk, input logic rst_n);
  localparam int CW = $clog2(DEPTH) + 1;

  logic       push = 1'b0, pop = 1'b0;
  logic [7:0] din = '0, dout;
  logic       full, empty;
  logic [CW-1:0] count;
  int errors = 0;

  sync_fifo #(.WIDTH(8), .DEPTH(DEPTH)) dut (
    .clk, .rst_n, .push, .pop, .din, .dout, .full, .empty, .count
  );

  task automatic check(input bit cond, input string what);
    if (!cond) begin
      errors++;
      $display("  [DEPTH=%0d] ERROR at %0t: %s (count=%0d full=%0b empty=%0b dout=%02h)",
               DEPTH, $time, what, count, full, empty, dout);
    end
  endtask

  // Drive one cycle of push/pop; returns the dout seen before the edge.
  task automatic cycle(input bit do_push, input bit do_pop, input logic [7:0] d,
                       output logic [7:0] seen);
    push <= do_push; pop <= do_pop; din <= d;
    @(posedge clk);
    seen = dout;
    #1;
    push <= 1'b0; pop <= 1'b0;
  endtask

  task automatic run();
    logic [7:0] seen;
    int n;

    check(empty && !full && count == 0, "reset: empty, count 0");

    // 1. Fill to full.
    for (int i = 0; i < DEPTH; i++) cycle(1, 0, 8'h10 + 8'(i), seen);
    check(full && !empty && count == CW'(DEPTH), "full after DEPTH pushes");

    // 2. Push when full: ignored.
    cycle(1, 0, 8'hEE, seen);
    check(full && count == CW'(DEPTH), "push when full ignored");
    check(dout == 8'h10, "head unchanged after push-when-full");

    // 3. Drain, check order.
    for (int i = 0; i < DEPTH; i++) begin
      cycle(0, 1, 8'h00, seen);
      check(seen == 8'h10 + 8'(i), $sformatf("drain order: entry %0d", i));
    end
    check(empty && count == 0, "empty after drain");

    // 4. Pop when empty: ignored (count must not underflow).
    cycle(0, 1, 8'h00, seen);
    check(empty && !full && count == 0, "pop when empty ignored");

    // 5. Push + pop in the same cycle, FIFO neither empty nor full.
    cycle(1, 0, 8'hA0, seen);
    cycle(1, 0, 8'hA1, seen);
    n = 2;
    for (int i = 0; i < 3 * DEPTH; i++) begin       // wraps pointers several times
      cycle(1, 1, 8'hB0 + 8'(i), seen);
      check(count == CW'(n), "count constant during push+pop");
      if (i == 0) check(seen == 8'hA0, "push+pop: popped A0");
      if (i == 1) check(seen == 8'hA1, "push+pop: popped A1");
      if (i >= 2) check(seen == 8'hB0 + 8'(i - 2), $sformatf("push+pop: popped B%0d", i - 2));
    end

    // 6. Push + pop when empty: push happens, pop ignored.
    for (int i = 0; i < n; i++) cycle(0, 1, 8'h00, seen);
    check(empty, "drained before empty push+pop");
    cycle(1, 1, 8'hC3, seen);
    check(count == 1 && dout == 8'hC3, "push+pop when empty: only push happens");

    // 7. Push + pop when full: pop happens, push ignored.
    for (int i = 1; i < DEPTH; i++) cycle(1, 0, 8'hD0 + 8'(i), seen);
    check(full, "full again");
    cycle(1, 1, 8'hFF, seen);
    check(seen == 8'hC3 && count == CW'(DEPTH - 1) && !full,
          "push+pop when full: only pop happens");

    $display("  [DEPTH=%0d] done, %0d errors", DEPTH, errors);
  endtask
endmodule
