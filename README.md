# APB UART — Design and UVM Verification

An APB3 UART written in SystemVerilog, verified with a UVM testbench
(register model, scoreboard, reference model, SVA, functional coverage).

> Status: **week 1 — RTL complete.** The UART RTL is lint-clean (Verilator `-Wall`) and passes three directed
> smoke tests (Icarus). The UVM testbench is still the bring-up `base_test`; agents start in week 2.

## Repository layout
```
rtl/
  apb_uart.sv   top level: wiring + loopback mux
  uart_regs.sv  APB decode, registers, W1C, PSLVERR, FIFO strobes
  sync_fifo.sv  parameterized first-word-fall-through FIFO (TX and RX)
  uart_tx.sv    transmit FSM
  uart_rx.sv    2-flop synchronizer + receive FSM (mid-bit sampling)
tb/
  directed/     plain-SV smoke tests for Icarus (no UVM): tb_fifo, tb_tx_rx, tb_top_smoke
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
make lint                                 # free: Verilator lint of the RTL (prints nothing when clean)
make directed                             # free: Icarus directed smoke tests (needs iverilog)
make tb_tx_rx SEED=42 && surfer dump.vcd  # one test, then view its waveform
make run SIM=xcelium TEST=base_test SEED=1
```
No commercial simulator? Run `scripts/pack_for_edaplayground.sh` and paste
`out/design.sv` and `out/testbench.sv` into EDA Playground (UVM 1.2, Run Options `+UVM_TESTNAME=base_test`).

## Plan
- [x] Week 1 — spec finalised (open decisions resolved in `docs/spec.md` §4)
- [x] Week 1 — DUT RTL: FIFO, TX, RX, registers, top level; `make lint` clean
- [x] Week 1 — directed smoke tests pass (`make directed`)
- [ ] Week 1 — `base_test` passes on EDA Playground against the real design
- [ ] Week 1 — block diagram photo in `docs/block_diagram.png`
- [ ] Week 2 — APB agent, RAL model, register tests; UART agent + monitor
- [ ] Week 3 — reference model, scoreboard, SVA, remaining tests
- [ ] Week 4 — coverage closure, bug injection, results in `docs/vplan.md`

## Results
_To be filled in: functional coverage %, regressions run, injected bugs caught._
