SHELL := /bin/bash
.SHELLFLAGS := -e -o pipefail -c
.DEFAULT_GOAL := help

# Run every target from LAB6/PART2. Source your existing tool environment first.
VCS ?= vcs
VERDI ?= verdi
VERILATOR ?= verilator
SURFER ?= surfer
GTKWAVE ?= gtkwave
PYTHON ?= python3
TOP := tb_matmul_part2
TEST := matmul_part2_test
CASE ?= all
DEBUG_CASE ?= normal
VECTOR_DIR ?= vectors
SIM_ARGS ?=

# Verilator uses the packed UVM package supplied by the course repository.
COURSE_ROOT ?= $(abspath ../..)
UVM_HOME ?= $(if $(wildcard $(COURSE_ROOT)/UVM),$(COURSE_ROOT)/UVM,$(COURSE_ROOT)-labs/UVM)
UVM_PKG ?= $(UVM_HOME)/uvm_pkg_all_v2020_3_1_nodpi.svh
OPEN_SOURCE_SETUP ?= $(UVM_HOME)/enable_surfer_verilator.sh
VERILATOR_FLAGS ?= --binary --timing --trace --assert --sv -Wno-fatal -DUVM_NO_DPI -DAPB_NO_COVERAGE

INCDIRS := +incdir+vendor/apb_vip/common +incdir+vendor/apb_vip/master +incdir+tb
RTL_SOURCES := $(shell awk 'NF && $$1 !~ /^\/\// && $$1 !~ /^\#/ {print $$1}' rtl/files.f)
DESIGN_SOURCES := $(filter-out rtl/lab3_apb_pkg.sv,$(RTL_SOURCES))
SV_SOURCES := rtl/lab3_apb_pkg.sv \
	vendor/apb_vip/common/apb_if.sv \
	vendor/apb_vip/common/apb_common_pkg.sv \
	vendor/apb_vip/master/apb_master_pkg.sv \
	tb/matrix_mem_if.sv \
	tb/matrix_mem_pkg.sv \
	tb/lab6_part2_pkg.sv \
	$(DESIGN_SOURCES) \
	tb/tb_matmul_part2.sv
HEADERS := $(wildcard vendor/apb_vip/common/*.svh vendor/apb_vip/master/*.svh tb/*.svh)
VCS_FLAGS := -full64 -sverilog -timescale=1ns/1ps -ntb_opts uvm \
	-top $(TOP) -debug_access+all -kdb -lca $(INCDIRS)

.PHONY: help all check_preserved compile compile_vcd compile-vcd sim sim_vcd sim-vcd \
	regress waves waves_vcd surfer gtkwave verilator sim_verilator check_uvm \
	check_open_source_tools open_source_demo \
	debug_topology debug_db debug_component debug_object debug_objections \
	debug_phases debug_verbose clean

help:
	@echo 'VCS: make compile; make sim; make waves'
	@echo 'VCD: make compile_vcd; make sim_vcd CASE=normal; make waves_vcd'
	@echo 'Debug: debug_topology debug_db debug_component debug_object'
	@echo '       debug_objections debug_phases debug_verbose (DEBUG_CASE=normal)'
	@echo 'Open source: source ../../UVM/enable_surfer_verilator.sh'
	@echo '             make sim_verilator CASE=normal; make surfer; make gtkwave'
	@echo 'Checks: make check_preserved; make clean (generated build/ and logs/ only)'

all: sim

build logs:
	mkdir -p $@

check_preserved:
	$(PYTHON) tools/check_preserved_baseline.py

compile: build/simv

build/simv: $(SV_SOURCES) $(HEADERS) rtl/files.f Makefile | build logs
	$(PYTHON) tools/check_preserved_baseline.py
	$(VCS) $(VCS_FLAGS) $(SV_SOURCES) -Mdir=build/csrc -o build/simv 2>&1 | tee logs/vcs_compile.log

compile-vcd: compile_vcd
compile_vcd: build/simv_vcd

build/simv_vcd: $(SV_SOURCES) $(HEADERS) rtl/files.f Makefile | build logs
	$(PYTHON) tools/check_preserved_baseline.py
	$(VCS) $(VCS_FLAGS) $(SV_SOURCES) -Mdir=build/csrc_vcd -o build/simv_vcd 2>&1 | tee logs/vcs_vcd_compile.log

# Check the log because UVM fatals may return a zero shell status.
# Arguments: simulator, case, extra plusargs, log name.
define run_checked
	./$(1) +UVM_TESTNAME=$(TEST) +case=$(2) +vectors=$(VECTOR_DIR) $(3) $(SIM_ARGS) 2>&1 | tee logs/$(4).log
	@awk '/^[[:space:]]*UVM_(ERROR|FATAL)[[:space:]]*:/ {if ($$NF+0 > 0) bad=1; next} /^[[:space:]]*UVM_(ERROR|FATAL)[[:space:]]/ {bad=1} /Error-\[|^[[:space:]]*(Error|Fatal):/ {bad=1} END {exit bad}' logs/$(4).log || { echo 'FAIL: simulator/UVM errors; inspect logs/$(4).log'; exit 1; }
	@grep -q 'PASS: Part 2 end-to-end' logs/$(4).log || { echo 'FAIL: missing end-to-end completion; inspect logs/$(4).log'; exit 1; }
endef

sim: compile | build logs
	$(call run_checked,build/simv,$(CASE),,sim_$(CASE))

sim-vcd: sim_vcd
sim_vcd: compile_vcd | build logs
	$(call run_checked,build/simv_vcd,$(CASE),,sim_vcd_$(CASE))

regress:
	$(MAKE) sim CASE=all

# Run each UVM debug option separately.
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
	@test -d build/simv.daidir -a -f build/part2.vcd || { echo 'Run make sim first.'; exit 1; }
	$(VERDI) -dbdir build/simv.daidir -vcd build/part2.vcd -nologo

waves_vcd:
	@test -d build/simv_vcd.daidir -a -f build/part2.vcd || { echo 'Run make sim_vcd first.'; exit 1; }
	$(VERDI) -dbdir build/simv_vcd.daidir -vcd build/part2.vcd -nologo

check_uvm:
	@test -f "$(UVM_PKG)" -a -f "$(UVM_HOME)/uvm_macros.svh" || { echo 'Packed course UVM not found. Set UVM_HOME to the repository UVM directory or override UVM_PKG.'; exit 1; }

check_open_source_tools:
	@test -f "$(OPEN_SOURCE_SETUP)" || { echo 'Course setup script not found: $(OPEN_SOURCE_SETUP). Set OPEN_SOURCE_SETUP to UVM/enable_surfer_verilator.sh.'; exit 1; }
	@command -v bash >/dev/null || { echo 'Bash is required to source the course setup script.'; exit 1; }

# Use the course Verilator/UVM setup.
verilator: check_uvm check_open_source_tools check_preserved | build logs
	@source "$(OPEN_SOURCE_SETUP)" && { $(VERILATOR) $(VERILATOR_FLAGS) --top-module $(TOP) --Mdir build/verilator \
		+incdir+$(UVM_HOME) $(INCDIRS) "$(UVM_PKG)" $(SV_SOURCES) \
		> logs/verilator_compile.log 2>&1 || { tail -n 80 logs/verilator_compile.log; exit 1; }; }

sim_verilator: verilator | build logs
	$(call run_checked,build/verilator/V$(TOP),$(CASE),,verilator_$(CASE))

surfer:
	@test -f build/part2.vcd || { echo 'Run make sim_verilator or make sim_vcd first.'; exit 1; }
	@source "$(OPEN_SOURCE_SETUP)" && $(SURFER) build/part2.vcd

gtkwave:
	@test -f build/part2.vcd || { echo 'Run make sim_verilator or make sim_vcd first.'; exit 1; }
	$(GTKWAVE) build/part2.vcd

open_source_demo: sim_verilator
	@source "$(OPEN_SOURCE_SETUP)" && $(SURFER) build/part2.vcd
	$(GTKWAVE) build/part2.vcd

# Only these two generated directories are removed. No source/vector cleanup.
clean:
	rm -rf build logs
