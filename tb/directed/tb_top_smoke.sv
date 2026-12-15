// tb_top_smoke.sv -- whole apb_uart driven through APB tasks (Icarus: iverilog -g2012).
// Checks reset values, loopback, the external txd->rxd path, FIFO order,
// overrun, parity / framing errors, W1C + set-wins, irq, empty DATA read,
// unmapped address PSLVERR, and the clamped BAUD_DIV.
`timescale 1ns/1ps
module tb_top_smoke;
  logic clk = 1'b0;
  logic rst_n;
  always #5 clk = ~clk;

  // Register map (docs/spec.md)
  localparam logic [7:0] DATA = 8'h00, STATUS = 8'h04, CTRL = 8'h08,
                         BAUD_DIV = 8'h0C, INT_EN = 8'h10, INT_STATUS = 8'h14;
  // CTRL bits
  localparam logic [31:0] EN = 32'h1, PAR_EN = 32'h2, PAR_ODD = 32'h4,
                          TWO_STOP = 32'h8, LOOPBACK = 32'h10;
  // STATUS bits
  localparam int TX_EMPTY = 0, TX_FULL = 1, RX_EMPTY = 2, RX_FULL = 3, TX_BUSY = 4;
  // INT_STATUS bits
  localparam logic [31:0] I_RX_DATA = 32'h1, I_TX_DONE = 32'h2, I_OVERRUN = 32'h4,
                          I_PARITY = 32'h8, I_FRAME = 32'h10;
  localparam int DIV = 8;
  localparam int FIFO_DEPTH = 16;

  logic        psel = 1'b0, penable = 1'b0, pwrite = 1'b0;
  logic [7:0]  paddr = '0;
  logic [31:0] pwdata = '0, prdata;
  logic        pready, pslverr;
  logic        txd, irq;
  logic        rxd;
  logic        ext_loop = 1'b0;          // tb wires txd back to rxd
  logic        drive_en = 1'b0, drive_val = 1'b1;

  assign rxd = drive_en ? drive_val : (ext_loop ? txd : 1'b1);

  apb_uart #(.FIFO_DEPTH(FIFO_DEPTH)) dut (
    .pclk(clk), .presetn(rst_n),
    .psel, .penable, .pwrite, .paddr, .pwdata, .prdata, .pready, .pslverr,
    .rxd, .txd, .irq
  );

  int errors = 0;
  task automatic check(input bit cond, input string what);
    if (!cond) begin
      errors++;
      $display("  ERROR at %0t: %s", $time, what);
    end
  endtask

  // ---- APB tasks (setup phase, then access phase; PREADY is always 1) -----
  logic last_slverr;

  task automatic apb_write(input [7:0] a, input [31:0] d);
    @(posedge clk); psel <= 1; pwrite <= 1; paddr <= a; pwdata <= d; penable <= 0;
    @(posedge clk); penable <= 1;
    @(posedge clk); last_slverr = pslverr; psel <= 0; penable <= 0;
  endtask

  task automatic apb_read(input [7:0] a, output [31:0] d);
    @(posedge clk); psel <= 1; pwrite <= 0; paddr <= a; penable <= 0;
    @(posedge clk); penable <= 1;
    @(posedge clk); d = prdata; last_slverr = pslverr; psel <= 0; penable <= 0;
  endtask

  task automatic expect_reg(input [7:0] a, input [31:0] exp, input string what);
    logic [31:0] d;
    apb_read(a, d);
    check(d === exp && !last_slverr,
          $sformatf("%s: reg %02h read %08h, expected %08h (pslverr=%0b)", what, a, d, exp, last_slverr));
  endtask

  task automatic wait_status(input int bitn, input logic val, input int max_polls, input string what);
    logic [31:0] d;
    int k = 0;
    do begin
      apb_read(STATUS, d);
      k++;
    end while (d[bitn] !== val && k < max_polls);
    check(d[bitn] === val, {"timeout polling STATUS: ", what});
  endtask

  // Drive one frame onto rxd from the testbench.
  task automatic send_serial(input logic [7:0] b, input bit p_en, input bit p_odd,
                             input bit bad_parity, input bit stop_val);
    drive_en <= 1'b1;
    drive_val <= 1'b0; repeat (DIV) @(posedge clk);
    for (int i = 0; i < 8; i++) begin
      drive_val <= b[i]; repeat (DIV) @(posedge clk);
    end
    if (p_en) begin
      drive_val <= (p_odd ? ~^b : ^b) ^ bad_parity; repeat (DIV) @(posedge clk);
    end
    drive_val <= stop_val; repeat (DIV) @(posedge clk);
    drive_val <= 1'b1; repeat (2 * DIV) @(posedge clk);
    drive_en <= 1'b0;
  endtask

  // txd must stay high while in loopback.
  logic txd_seen_low = 1'b0;
  always @(posedge clk) if (rst_n && txd !== 1'b1) txd_seen_low <= 1'b1;

  initial begin
    logic [31:0] d;
    longint t0, t1;

    $dumpfile("dump.vcd");
    $dumpvars(0, tb_top_smoke);
    rst_n = 1'b0;
    repeat (5) @(posedge clk);
    rst_n <= 1'b1;
    repeat (2) @(posedge clk);

    // 1. Reset values and idle outputs.
    $display("[1] reset values");
    check(txd === 1'b1 && irq === 1'b0 && pready === 1'b1, "idle outputs after reset");
    expect_reg(DATA,       32'h0,   "reset DATA (RX empty)");
    expect_reg(STATUS,     32'h5,   "reset STATUS");
    expect_reg(CTRL,       32'h0,   "reset CTRL");
    expect_reg(BAUD_DIV,   32'h364, "reset BAUD_DIV");
    expect_reg(INT_EN,     32'h0,   "reset INT_EN");
    expect_reg(INT_STATUS, 32'h0,   "reset INT_STATUS");

    // 2. Unmapped / unaligned addresses: PSLVERR, write ignored, read 0.
    $display("[2] unmapped address");
    apb_write(8'h18, 32'hFFFF_FFFF);  check(last_slverr === 1'b1, "write 0x18 -> pslverr");
    apb_read (8'h18, d);              check(last_slverr === 1'b1 && d == 0, "read 0x18 -> pslverr, 0");
    apb_write(8'h09, 32'h1F);         check(last_slverr === 1'b1, "write 0x09 (unaligned) -> pslverr");
    apb_read (8'hFC, d);              check(last_slverr === 1'b1 && d == 0, "read 0xFC -> pslverr, 0");
    expect_reg(CTRL, 32'h0, "CTRL unchanged by unaligned write");
    apb_write(STATUS, 32'h0);         check(last_slverr === 1'b0, "write STATUS (RO) -> no pslverr");
    expect_reg(STATUS, 32'h5, "STATUS unchanged by write");

    // 3. Register read-back, unused bits read 0.
    $display("[3] register read-back");
    apb_write(BAUD_DIV, 32'hDEAD_BEEF); expect_reg(BAUD_DIV, 32'h0000_BEEF, "BAUD_DIV[15:0] only");
    apb_write(INT_EN,   32'hFFFF_FFFF); expect_reg(INT_EN,   32'h1F, "INT_EN[4:0] only");
    apb_write(INT_EN,   32'h0);

    // 4. The plan's basic sequence: loopback, send A5, poll, read back.
    $display("[4] loopback 0xA5");
    apb_write(BAUD_DIV, DIV);
    apb_write(CTRL, EN | LOOPBACK);
    apb_write(DATA, 32'hA5);
    wait_status(RX_EMPTY, 1'b0, 100, "rx_empty=0 after loopback A5");
    expect_reg(DATA, 32'hA5, "loopback A5");
    expect_reg(DATA, 32'h0,  "DATA read when empty returns 0");
    expect_reg(INT_STATUS, I_RX_DATA | I_TX_DONE, "INT_STATUS after one byte (no error from empty read)");
    check(!txd_seen_low, "txd stays high in loopback");
    check(irq === 1'b0, "irq low while INT_EN = 0");

    // 5. irq and W1C.
    $display("[5] irq and W1C");
    apb_write(INT_EN, I_RX_DATA);
    @(posedge clk); check(irq === 1'b1, "irq high when rx_data enabled");
    apb_write(INT_STATUS, I_TX_DONE);
    expect_reg(INT_STATUS, I_RX_DATA, "W1C clears only the written bit");
    check(irq === 1'b1, "irq still high");
    apb_write(INT_STATUS, I_RX_DATA);
    @(posedge clk); check(irq === 1'b0, "irq low after W1C");
    expect_reg(INT_STATUS, 32'h0, "INT_STATUS clear");

    // 6. TX FIFO full (filled while disabled), write-when-full dropped,
    //    RX FIFO full, overrun on the 17th received byte, FIFO order.
    $display("[6] FIFO order, full flags, overrun");
    apb_write(CTRL, LOOPBACK);                          // disabled: TX holds data
    for (int i = 0; i < FIFO_DEPTH; i++) apb_write(DATA, 32'h20 + i);
    expect_reg(STATUS, 32'h06, "tx_full, rx_empty after 16 writes while disabled");
    apb_write(DATA, 32'hEE);                            // TX FIFO full: dropped
    check(last_slverr === 1'b0, "write to full TX FIFO: no pslverr");
    apb_write(CTRL, EN | LOOPBACK);
    wait_status(TX_EMPTY, 1'b1, 2000, "TX drains");
    wait_status(TX_BUSY,  1'b0, 100,  "TX shifter idle");
    repeat (2 * DIV) @(posedge clk);
    expect_reg(STATUS, 32'h09, "tx_empty, rx_full after 16 bytes");
    expect_reg(INT_STATUS, I_RX_DATA | I_TX_DONE, "no overrun yet: 0xEE was dropped, not sent");
    apb_write(INT_STATUS, 32'h1F);
    apb_write(DATA, 32'hEF);                            // 17th received byte: overrun
    wait_status(TX_BUSY, 1'b0, 100, "TX finishes EF");
    repeat (2 * DIV) @(posedge clk);
    expect_reg(INT_STATUS, I_TX_DONE | I_OVERRUN, "rx_overrun set, rx_data not (byte dropped)");
    for (int i = 0; i < FIFO_DEPTH; i++)
      expect_reg(DATA, 32'h20 + i, $sformatf("RX FIFO order entry %0d", i));
    expect_reg(STATUS, 32'h5, "both FIFOs empty after drain (EE, EF never stored)");
    apb_write(INT_STATUS, 32'h1F);

    // 7. Set wins over W1C in the same cycle. Clear rx_data on the exact
    //    cycle a new byte completes; the bit must stay set.
    $display("[7] hardware set wins over W1C");
    apb_write(DATA, 32'h77);
    wait (dut.u_rx.state == 3'd4);          // RX in STOP state
    wait (dut.u_rx.clk_cnt == DIV - 2);     // valid rises after the edge 2 cycles from now
    // Hand-built write so its access phase is the cycle in which rx valid is high.
    @(posedge clk); psel <= 1; pwrite <= 1; paddr <= INT_STATUS; pwdata <= I_RX_DATA; penable <= 0;
    @(posedge clk); penable <= 1;
    @(posedge clk);
    check(dut.rx_valid === 1'b1 && psel && penable, "W1C access coincides with the rx_data event");
    psel <= 0; penable <= 0;
    apb_read(INT_STATUS, d);
    check(d[0] === 1'b1, $sformatf("rx_data survives simultaneous W1C (INT_STATUS=%02h)", d));
    wait_status(TX_BUSY, 1'b0, 20, "TX idle after 77");
    expect_reg(INT_STATUS, I_RX_DATA | I_TX_DONE, "rx_data and tx_done both set");
    expect_reg(DATA, 32'h77, "byte 77");
    apb_write(INT_STATUS, 32'h1F);

    // 8. External path (loopback off, tb wires txd -> rxd) with parity + 2 stop.
    $display("[8] external txd->rxd, parity odd, 2 stop");
    txd_seen_low = 1'b0;
    ext_loop = 1'b1;
    apb_write(CTRL, EN | PAR_EN | PAR_ODD | TWO_STOP);
    for (int i = 0; i < 4; i++) apb_write(DATA, 32'h3C ^ (i * 32'h11));
    wait_status(TX_EMPTY, 1'b1, 500, "TX drains");
    wait_status(TX_BUSY, 1'b0, 200, "TX idle");
    repeat (2 * DIV) @(posedge clk);
    check(txd_seen_low, "txd toggles when loopback is off");
    for (int i = 0; i < 4; i++)
      expect_reg(DATA, 32'h3C ^ (i * 32'h11), $sformatf("external byte %0d", i));
    expect_reg(INT_STATUS, I_RX_DATA | I_TX_DONE, "no error flags on clean external frames");
    apb_write(INT_STATUS, 32'h1F);
    ext_loop = 1'b0;

    // 9. Injected parity and framing errors from the tb.
    $display("[9] parity and framing errors");
    apb_write(CTRL, EN | PAR_EN);
    send_serial(8'h96, 1'b1, 1'b0, 1'b1, 1'b1);
    apb_read(INT_STATUS, d);
    check(d[3] === 1'b1 && d[4] === 1'b0, $sformatf("parity_err set (INT_STATUS=%02h)", d));
    expect_reg(DATA, 32'h96, "parity-error byte still pushed");
    apb_write(INT_STATUS, 32'h1F);
    apb_write(CTRL, EN);
    send_serial(8'h69, 1'b0, 1'b0, 1'b0, 1'b0);
    apb_read(INT_STATUS, d);
    check(d[4] === 1'b1 && d[3] === 1'b0, $sformatf("frame_err set (INT_STATUS=%02h)", d));
    expect_reg(DATA, 32'h69, "framing-error byte still pushed");
    apb_write(INT_EN, I_FRAME);
    @(posedge clk); check(irq === 1'b1, "irq from frame_err");
    apb_write(INT_STATUS, 32'h1F);
    @(posedge clk); check(irq === 1'b0, "irq clear");
    apb_write(INT_EN, 32'h0);

    // 10. enable = 0: TX holds data, RX ignores the line.
    $display("[10] enable = 0");
    apb_write(CTRL, LOOPBACK);
    apb_write(DATA, 32'h55);
    repeat (20 * DIV) @(posedge clk);
    expect_reg(STATUS, 32'h4, "enable=0: byte waits in TX FIFO");
    apb_write(CTRL, EN | LOOPBACK);
    wait_status(RX_EMPTY, 1'b0, 100, "byte sent after enable");
    expect_reg(DATA, 32'h55, "byte 55 after enable");

    // 11. BAUD_DIV < 4 behaves as 4: measure one frame.
    $display("[11] BAUD_DIV clamp");
    apb_write(BAUD_DIV, 32'h1);
    apb_write(INT_STATUS, 32'h1F);
    apb_write(DATA, 32'hC3);
    wait (dut.tx_busy === 1'b1); t0 = $time;
    wait (dut.tx_busy === 1'b0); t1 = $time;
    check((t1 - t0) / 10 == 10 * 4, $sformatf("frame with BAUD_DIV=1 took %0d cycles, expected 40", (t1 - t0) / 10));
    wait_status(RX_EMPTY, 1'b0, 20, "clamped byte received");
    expect_reg(DATA, 32'hC3, "byte at clamped divisor");

    if (errors == 0) $display("TB_TOP_SMOKE PASS");
    else             $fatal(1, "TB_TOP_SMOKE FAIL: %0d errors", errors);
    $finish;
  end

  initial begin
    #20ms;
    $fatal(1, "TB_TOP_SMOKE FAIL: global timeout");
  end
endmodule
