// tb_top.sv -- clock, reset, interfaces, DUT, and run_test().
`timescale 1ns/1ps
module tb_top;
  import uvm_pkg::*;
  import tb_pkg::*;

  logic pclk = 1'b0;
  logic presetn;
  always #5 pclk = ~pclk;   // 100 MHz

  initial begin
    presetn = 1'b0;
    repeat (5) @(posedge pclk);
    presetn = 1'b1;
  end

  apb_if  apb  (.pclk(pclk), .presetn(presetn));
  uart_if uart (.pclk(pclk), .presetn(presetn));

  // Until the UART agent drives it, keep the RX line idle.
  initial uart.rxd = 1'b1;
  initial begin
    apb.psel = 1'b0; apb.penable = 1'b0; apb.pwrite = 1'b0;
    apb.paddr = '0;  apb.pwdata = '0;
  end

  apb_uart dut (
    .pclk(pclk), .presetn(presetn),
    .psel(apb.psel), .penable(apb.penable), .pwrite(apb.pwrite),
    .paddr(apb.paddr), .pwdata(apb.pwdata), .prdata(apb.prdata),
    .pready(apb.pready), .pslverr(apb.pslverr),
    .rxd(uart.rxd), .txd(uart.txd), .irq(uart.irq)
  );

  initial begin
    uvm_config_db#(virtual apb_if)::set(null, "uvm_test_top*", "apb_vif", apb);
    uvm_config_db#(virtual uart_if)::set(null, "uvm_test_top*", "uart_vif", uart);
    run_test("base_test");
  end
endmodule
