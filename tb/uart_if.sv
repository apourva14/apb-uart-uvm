// uart_if.sv -- serial-side interface. Add framing assertions here (week 3).
interface uart_if (input logic pclk, input logic presetn);
  logic rxd;   // driven by the testbench UART agent into the DUT
  logic txd;   // driven by the DUT, observed by the UART monitor
  logic irq;
endinterface
