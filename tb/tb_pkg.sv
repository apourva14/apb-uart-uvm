// tb_pkg.sv -- all UVM classes. Add `include lines in dependency order.
package tb_pkg;
  import uvm_pkg::*;
  `include "uvm_macros.svh"

  // TODO(week 2): agents/apb/apb_seq_item.sv, apb_driver.sv, apb_monitor.sv, apb_agent.sv
  // TODO(week 2): agents/uart/...
  // TODO(week 2-3): env/uart_reg_model.sv, uart_scoreboard.sv, uart_coverage.sv, uart_env.sv
  // TODO(week 2-3): seq/*.sv
  `include "tests/base_test.sv"
endpackage
