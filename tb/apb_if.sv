// apb_if.sv -- APB3 interface. Add SVA protocol checks here (week 3).
interface apb_if (input logic pclk, input logic presetn);
  logic        psel;
  logic        penable;
  logic        pwrite;
  logic [7:0]  paddr;
  logic [31:0] pwdata;
  logic [31:0] prdata;
  logic        pready;
  logic        pslverr;

  // TODO(week 3): assertions, e.g.
  //   - PENABLE rises exactly one cycle after PSEL
  //   - PADDR/PWRITE/PWDATA stable while PSEL is high
endinterface
