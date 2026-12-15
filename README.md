# APB UART — Design and UVM Verification

An APB3 UART written in SystemVerilog, verified with a UVM testbench
(register model, scoreboard, reference model, SVA, functional coverage).

> Status: **Phase 1 (design) complete.** The UART RTL is lint-clean (Verilator `-Wall`) and passes four
> directed tests (Icarus). The UVM testbench is still the bring-up `base_test`; the class-based and UVM
> testbenches come next.

![Block diagram](docs/block_diagram.png)

## Repository layout
```
rtl/
  apb_uart.sv   top level: wiring + loopback mux
  uart_regs.sv  APB decode, registers, W1C, PSLVERR, FIFO strobes
  sync_fifo.sv  parameterized first-word-fall-through FIFO (TX and RX)
  sync_2ff.sv   2-flop synchronizer for the asynchronous rxd input
  uart_tx.sv    transmit FSM
  uart_rx.sv    receive FSM: glitch rejection, mid-bit sampling, parity/stop checks
tb/
  directed/     plain-SV tests for Icarus (no UVM):
                  tb_fifo       FIFO full/empty/order/simultaneous push+pop (DEPTH 16 and 5)
                  tb_uart_tx    txd checked cycle-by-cycle against an independent frame model
                  tb_tx_rx      uart_tx -> uart_rx: random bytes/configs, line-error injection
                  tb_top_smoke  whole UART over APB: registers, loopback, FIFOs, W1C, irq, errors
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
scripts/        pack_for_edaplayground.sh, block_diagram.py (regenerates docs/block_diagram.png)
docs/           spec.md, vplan.md, block_diagram.png
```

## Running
```bash
cd sim
make lint                                 # free: Verilator lint of the RTL (prints nothing when clean)
make directed                             # free: Icarus directed smoke tests (needs iverilog)
make tb_tx_rx SEED=42 && surfer dump.vcd  # one test, then view its waveform
make run SIM=vcs TEST=base_test SEED=1    # main simulator (Cornell ecelinux)
```
No commercial simulator? Run `scripts/pack_for_edaplayground.sh` and paste
`out/design.sv` and `out/testbench.sv` into EDA Playground (Synopsys VCS, UVM 1.2,
Run Options `+UVM_TESTNAME=base_test`).

## Plan
- [ ] Phase 0 — tools set up; `base_test` passes on VCS (ecelinux or EDA Playground)
- [x] Phase 1 — spec decisions resolved (`docs/spec.md` §4), block diagram
- [x] Phase 1 — RTL: FIFO, TX, RX, synchronizer, registers, top level; `make lint` clean
- [x] Phase 1 — directed tests pass (`make directed`), incl. the APB loopback smoke test
- [ ] Phase 1 — `base_test` still passes on VCS with the real design
- [ ] Phase 2 — class-based FIFO testbench (no UVM); 100% FIFO coverage
- [ ] Phase 3 — UVM APB agent + RAL; reset and bit-bash pass over 20 seeds
- [ ] Phase 4 — UART agent + scoreboard; all 7 tests pass
- [ ] Phase 5 — assertions + coverage report with numbers
- [ ] Phase 6 — coverage closed; bug-injection table; README results

## Results
_To be filled in: functional coverage %, regressions run, injected bugs caught._
