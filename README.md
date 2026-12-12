# APB UART — Design and UVM Verification

An APB3 UART written in SystemVerilog, verified with a UVM testbench
(register model, scoreboard, reference model, SVA, functional coverage).

> Status: **week 1 — skeleton.** The DUT is a port-list stub; `base_test` checks that the UVM flow runs.

## Repository layout
```
rtl/            design under test (apb_uart.sv)
tb/
  apb_if.sv     APB interface (+ protocol assertions)
  uart_if.sv    serial interface (+ framing assertions)
  tb_pkg.sv     UVM package; `includes every class
  tb_top.sv     clock, reset, DUT, run_test()
  agents/apb/   seq_item, driver, monitor, agent
  agents/uart/  seq_item, driver, monitor, agent
  env/          register model, scoreboard, coverage, env
  seq/          sequences
  tests/        tests (base_test.sv first)
sim/            files.f + Makefile (Xcelium / VCS / Questa, Verilator lint)
scripts/        pack_for_edaplayground.sh
docs/           spec.md, vplan.md
```

## Running
```bash
cd sim
make lint                                 # free: Verilator lint of the RTL
make run SIM=xcelium TEST=base_test SEED=1
```
No commercial simulator? Run `scripts/pack_for_edaplayground.sh` and paste
`out/design.sv` and `out/testbench.sv` into EDA Playground (UVM 1.2, Run Options `+UVM_TESTNAME=base_test`).

## Plan
- [ ] Week 1 — spec finalised, DUT RTL, `base_test` passes
- [ ] Week 2 — APB agent, RAL model, register tests; UART agent + monitor
- [ ] Week 3 — reference model, scoreboard, SVA, remaining tests
- [ ] Week 4 — coverage closure, bug injection, results in `docs/vplan.md`

## Results
_To be filled in: functional coverage %, regressions run, injected bugs caught._
