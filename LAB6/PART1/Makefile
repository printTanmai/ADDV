SHELL := /bin/bash
.SHELLFLAGS := -e -o pipefail -c
.DEFAULT_GOAL := help

# Run every target from LAB6/PART1. Source your existing tool environment first.
VCS ?= vcs
VERDI ?= verdi
VERILATOR ?= verilator
SURFER ?= surfer
GTKWAVE ?= gtkwave
PYTHON ?= python3
TOP := tb_matmul_uvm
TEST := matmul_apb_test
CASE ?= all
DEBUG_CASE ?= normal
VECTOR_DIR ?= vectors
SIM_ARGS ?=

# Verilator requires a compatible UVM source tree, not the VCS -ntb_opts switch.
# Example: make verilator UVM_SRC=/absolute/path/to/uvm/src
UVM_SRC ?= $(if $(UVM_HOME),$(UVM_HOME)/src)
VERILATOR_FLAGS ?= --binary --timing --trace --assert -Wno-fatal -DUVM_NO_DPI -DAPB_NO_COVERAGE

INCDIRS := +incdir+vendor/apb_vip/common +incdir+vendor/apb_vip/master +incdir+tb
RTL_SOURCES := $(shell awk 'NF && $$1 !~ /^\/\// && $$1 !~ /^\#/ {print $$1}' rtl/files.f)
DESIGN_SOURCES := $(filter-out rtl/lab3_apb_pkg.sv,$(RTL_SOURCES))
SV_SOURCES := rtl/lab3_apb_pkg.sv \
	vendor/apb_vip/common/apb_if.sv \
	vendor/apb_vip/common/apb_common_pkg.sv \
	vendor/apb_vip/master/apb_master_pkg.sv \
	tb/matmul_tb_control_if.sv \
	tb/lab6_part1_pkg.sv \
	$(DESIGN_SOURCES) \
	tb/tb_matmul_uvm.sv
HEADERS := $(wildcard vendor/apb_vip/common/*.svh vendor/apb_vip/master/*.svh tb/*.svh)
VCS_FLAGS := -full64 -sverilog -timescale=1ns/1ps -ntb_opts uvm \
	-top $(TOP) -debug_access+all -kdb -lca $(INCDIRS)

.PHONY: help all check_preserved compile compile_vcd compile-vcd sim sim_vcd sim-vcd \
	regress waves waves_vcd surfer gtkwave verilator sim_verilator check_uvm \
	debug_topology debug_db debug_component debug_object debug_objections \
	debug_phases debug_verbose clean

help:
	@echo 'VCS: make compile; make sim CASE=all; make waves'
	@echo 'VCD: make compile_vcd; make sim_vcd CASE=normal; make waves_vcd'
	@echo 'Debug: debug_topology debug_db debug_component debug_object'
	@echo '       debug_objections debug_phases debug_verbose (DEBUG_CASE=normal)'
	@echo 'Open source: make sim_verilator UVM_SRC=/path/to/uvm/src; make surfer; make gtkwave'
	@echo 'Checks: make check_preserved; make clean (generated build/ and logs/ only)'

all: sim

build logs:
	mkdir -p $@

check_preserved:
	$(PYTHON) tools/check_preserved_baseline.py

compile: build/simv

build/simv: $(SV_SOURCES) $(HEADERS) rtl/files.f Makefile | build logs
	$(PYTHON) tools/check_preserved_baseline.py
	$(VCS) $(VCS_FLAGS) +define+FSDB $(SV_SOURCES) -Mdir=build/csrc -o build/simv 2>&1 | tee logs/vcs_compile.log

compile-vcd: compile_vcd
compile_vcd: build/simv_vcd

build/simv_vcd: $(SV_SOURCES) $(HEADERS) rtl/files.f Makefile | build logs
	$(PYTHON) tools/check_preserved_baseline.py
	$(VCS) $(VCS_FLAGS) $(SV_SOURCES) -Mdir=build/csrc_vcd -o build/simv_vcd 2>&1 | tee logs/vcs_vcd_compile.log

# UVM may print a fatal error but return a zero shell status. Check its log too.
# Arguments: simulator path, selected case, extra plusargs, log basename.
define run_checked
	./$(1) +UVM_TESTNAME=$(TEST) +case=$(2) +vectors=$(VECTOR_DIR) $(3) $(SIM_ARGS) 2>&1 | tee logs/$(4).log
	@awk '/^[[:space:]]*UVM_(ERROR|FATAL)[[:space:]]*:/ {if ($$NF+0 > 0) bad=1; next} /^[[:space:]]*UVM_(ERROR|FATAL)[[:space:]]/ {bad=1} /Error-\[|^[[:space:]]*(Error|Fatal):/ {bad=1} END {exit bad}' logs/$(4).log || { echo 'FAIL: simulator/UVM errors; inspect logs/$(4).log'; exit 1; }
	@grep -q 'PASS: Part 1 end-to-end' logs/$(4).log || { echo 'FAIL: missing end-to-end completion; inspect logs/$(4).log'; exit 1; }
endef

sim: compile | build logs
	$(call run_checked,build/simv,$(CASE),,sim_$(CASE))

sim-vcd: sim_vcd
sim_vcd: compile_vcd | build logs
	$(call run_checked,build/simv_vcd,$(CASE),,sim_vcd_$(CASE))

regress:
	$(MAKE) sim CASE=all

# Each feature has its own run and terminal log for the seven report screenshots.
debug_topology: compile | build logs
	$(call run_checked,build/simv,$(DEBUG_CASE),+PRINT_TOPOLOGY,debug_topology)

debug_db: compile | build logs
	$(call run_checked,build/simv,$(DEBUG_CASE),+UVM_CONFIG_DB_TRACE +UVM_RESOURCE_DB_TRACE +PRINT_RESOURCE_POOL,debug_db)

debug_component: compile | build logs
	$(call run_checked,build/simv,$(DEBUG_CASE),+PRINT_COMPONENT,debug_component)

debug_object: compile | build logs
	$(call run_checked,build/simv,$(DEBUG_CASE),+PRINT_OBJECT,debug_object)

debug_objections: compile | build logs
	$(call run_checked,build/simv,$(DEBUG_CASE),+UVM_OBJECTION_TRACE,debug_objections)

debug_phases: compile | build logs
	$(call run_checked,build/simv,$(DEBUG_CASE),+UVM_PHASE_TRACE,debug_phases)

debug_verbose: compile | build logs
	$(call run_checked,build/simv,$(DEBUG_CASE),+UVM_VERBOSITY=UVM_HIGH,debug_verbose)

waves:
	@test -d build/simv.daidir -a -f build/part1.fsdb || { echo 'Run make sim first.'; exit 1; }
	$(VERDI) -dbdir build/simv.daidir -ssf build/part1.fsdb -nologo

waves_vcd:
	@test -d build/simv_vcd.daidir -a -f build/part1.vcd || { echo 'Run make sim_vcd first.'; exit 1; }
	$(VERDI) -dbdir build/simv_vcd.daidir -vcd build/part1.vcd -nologo

check_uvm:
	@test -n "$(UVM_SRC)" -a -f "$(UVM_SRC)/uvm_pkg.sv" || { echo 'Set UVM_SRC=/absolute/path/to/compatible/uvm/src (or UVM_HOME to its parent).'; exit 1; }

# Use the course-provided Verilator/UVM environment; see README compatibility note.
verilator: check_uvm check_preserved | build logs
	$(VERILATOR) $(VERILATOR_FLAGS) --top-module $(TOP) --Mdir build/verilator \
		+incdir+$(UVM_SRC) $(INCDIRS) $(UVM_SRC)/uvm_pkg.sv $(SV_SOURCES) \
		> logs/verilator_compile.log 2>&1 || { tail -n 80 logs/verilator_compile.log; exit 1; }

sim_verilator: verilator | build logs
	$(call run_checked,build/verilator/V$(TOP),$(CASE),,verilator_$(CASE))

surfer:
	@test -f build/part1.vcd || { echo 'Run make sim_verilator or make sim_vcd first.'; exit 1; }
	$(SURFER) build/part1.vcd

gtkwave:
	@test -f build/part1.vcd || { echo 'Run make sim_verilator or make sim_vcd first.'; exit 1; }
	$(GTKWAVE) build/part1.vcd

# Only these two generated directories are removed. No source/vector cleanup.
clean:
	rm -rf build logs
