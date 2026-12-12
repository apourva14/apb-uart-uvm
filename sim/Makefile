# Usage (run inside sim/):
#   make lint                          # Verilator lint of the RTL (free, runs anywhere)
#   make run SIM=xcelium TEST=base_test SEED=1
#   make run SIM=vcs     TEST=base_test SEED=random
#   make run SIM=questa  TEST=base_test
# The commercial simulators are what Cornell's ECE servers or EDA Playground provide.

SIM  ?= xcelium
TEST ?= base_test
SEED ?= 1

lint:
	verilator --lint-only -Wall ../rtl/*.sv

run: run_$(SIM)

run_xcelium:
	xrun -sv -uvm -uvmhome CDNS-1.2 -f files.f -top tb_top \
	     +UVM_TESTNAME=$(TEST) -svseed $(SEED) -access +rwc \
	     -coverage all -covoverwrite -l $(TEST)_$(SEED).log

run_vcs:
	vcs -full64 -sverilog -ntb_opts uvm-1.2 -timescale=1ns/1ps \
	    -f files.f -top tb_top -cm line+cond+fsm+tgl+assert -l compile.log
	./simv +UVM_TESTNAME=$(TEST) +ntb_random_seed=$(SEED) \
	    -cm line+cond+fsm+tgl+assert -l $(TEST)_$(SEED).log

run_questa:
	vlib work
	vlog -sv -f files.f -l compile.log
	vsim -c tb_top +UVM_TESTNAME=$(TEST) -sv_seed $(SEED) \
	     -do "run -all; quit -f" -l $(TEST)_$(SEED).log

clean:
	rm -rf xcelium.d INCA_libs xrun.* csrc simv* *.daidir ucli.key work \
	       transcript *.log *.wlf *.vcd *.fsdb cov_work *.ucdb *.vdb waves.shm

.PHONY: lint run run_xcelium run_vcs run_questa clean
