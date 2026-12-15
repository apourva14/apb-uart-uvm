#!/usr/bin/env bash
# Flattens the repo into the two files EDA Playground expects.
# Paste out/design.sv into the left pane and out/testbench.sv into the right.
# On EDA Playground choose: Tools & Simulators = Synopsys VCS, UVM / OVM = UVM 1.2,
# and put "+UVM_TESTNAME=base_test" in Run Options.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p out

cat rtl/*.sv > out/design.sv

{
  echo '`include "uvm_macros.svh"'
  cat tb/apb_if.sv tb/uart_if.sv
  echo 'package tb_pkg;'
  echo '  import uvm_pkg::*;'
  # Pull in every file the real package `includes, in the same order.
  grep -E '^\s*`include "[^u]' tb/tb_pkg.sv | sed -E 's/.*"(.*)".*/tb\/\1/' | xargs cat
  echo 'endpackage'
  cat tb/tb_top.sv
} > out/testbench.sv

echo "Wrote out/design.sv and out/testbench.sv"
