# Usage (run inside sim/):
#   make lint                          # Verilator lint of the RTL (free, runs anywhere)
#   make directed                      # Icarus directed smoke tests (free, runs anywhere)
#   make tb_tx_rx SEED=42              # one directed test (writes dump.vcd -> surfer dump.vcd)
#   make run SIM=vcs     TEST=base_test SEED=1      # main simulator (ecelinux / EDA Playground)
#   make run SIM=xcelium TEST=base_test SEED=1
#   make run SIM=questa  TEST=base_test
# The commercial simulators are what Cornell's ECE servers or EDA Playground provide.

SIM  ?= vcs
TEST ?= base_test
SEED ?= 1

lint:
	@verilator --lint-only -Wall --quiet ../rtl/*.sv

# ---- Directed tests (Icarus, plain SystemVerilog, no UVM) -------------------
DIRECTED = tb_fifo tb_uart_tx tb_tx_rx tb_top_smoke
IVERILOG = iverilog -g2012 -Wall -Wno-timescale -Wno-implicit-dimensions

directed: $(DIRECTED)

tb_fifo:
	$(IVERILOG) -o $@.out ../tb/directed/$@.sv ../rtl/sync_fifo.sv && vvp -n $@.out +seed=$(SEED)
tb_uart_tx:
	$(IVERILOG) -o $@.out ../tb/directed/$@.sv ../rtl/uart_tx.sv && vvp -n $@.out +seed=$(SEED)
tb_tx_rx:
	$(IVERILOG) -o $@.out ../tb/directed/$@.sv ../rtl/uart_tx.sv ../rtl/uart_rx.sv && vvp -n $@.out +seed=$(SEED)
tb_top_smoke:
	$(IVERILOG) -o $@.out ../tb/directed/$@.sv ../rtl/*.sv && vvp -n $@.out +seed=$(SEED)

# ---- UVM (commercial simulators) ---------------------------------------------
run: run_$(SIM)

run_xcelium:
	xrun -sv -uvm -uvmhome CDNS-1.2 -f files.f -top tb_top \
	     +UVM_TESTNAME=$(TEST) -svseed $(SEED) -access +rwc \
	     -coverage all -covoverwrite -l $(TEST)_$(SEED).log

COV = line+cond+fsm+tgl+branch+assert

run_vcs:
	vcs -full64 -sverilog -ntb_opts uvm-1.2 -timescale=1ns/1ps \
	    -f files.f -top tb_top -debug_access+all -cm $(COV) -l compile.log
	./simv +UVM_TESTNAME=$(TEST) +ntb_random_seed=$(SEED) \
	    -cm $(COV) -cm_name $(TEST)_$(SEED) -l $(TEST)_$(SEED).log

run_questa:
	vlib work
	vlog -sv -f files.f -l compile.log
	vsim -c tb_top +UVM_TESTNAME=$(TEST) -sv_seed $(SEED) \
	     -do "run -all; quit -f" -l $(TEST)_$(SEED).log

clean:
	rm -rf xcelium.d INCA_libs xrun.* csrc simv* *.daidir ucli.key work \
	       transcript *.log *.wlf *.vcd *.fsdb cov_work *.ucdb *.vdb waves.shm *.out

.PHONY: lint directed $(DIRECTED) run run_xcelium run_vcs run_questa clean
