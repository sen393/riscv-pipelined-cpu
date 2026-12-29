# ============================================================
# RISC-V Pipelined Processor Build Makefile
# ============================================================

.DEFAULT_GOAL := lint

VERILATOR   := verilator
VCS         ?= vcs
UVM_VERSION ?= uvm-1.2
UVM_TEST ?=

PYTHON ?= python3
URG    ?= urg

VCS_COV_METRICS ?= line+cond+tgl+fsm+branch+assert

UART_COV_DB       := uart_subsys.vdb
UART_COV_REPORT   := uart_subsys_coverage.rpt
UART_REGRESS_LOGS := uart_regression_logs

# ------------------------------------------------------------
# Directories
# ------------------------------------------------------------

ROOT      := ..
RTL_DIR   := $(ROOT)/rtl
IP_DIR    := $(ROOT)/ip
VERIF_DIR := $(ROOT)/verif
UVM_DIR   := $(VERIF_DIR)/uvm

# ------------------------------------------------------------
# RTL sources
# ------------------------------------------------------------

# Package and interface definitions must come first
PKG    := $(RTL_DIR)/riscv_pkg.sv
BUS_IF := $(IP_DIR)/memory/mem_bus_if.sv

# Automatically discover remaining RTL and IP sources
RTL_FILES := $(shell find $(RTL_DIR) -name "*.sv" \
             ! -name "riscv_pkg.sv" | sort)

IP_FILES := $(shell find $(IP_DIR) -name "*.sv" \
            ! -name "mem_bus_if.sv" | sort)

# Complete source list
RTL_SRCS := $(PKG) $(BUS_IF) $(RTL_FILES) $(IP_FILES)

# ------------------------------------------------------------
# Top-level modules
# ------------------------------------------------------------

SYSTEM_TOP    := riscv_system
CORE_LINT_TOP := riscv_core_ifbus_lint_top
CORE_LINT_SRC := $(VERIF_DIR)/$(CORE_LINT_TOP).sv

# ------------------------------------------------------------
# BRAM system testbench
# ------------------------------------------------------------

BRAM_TB_TOP  := processor_bram_tb
BRAM_TB_SRC  := $(VERIF_DIR)/$(BRAM_TB_TOP).sv
BRAM_OBJ_DIR := obj_dir_bram
BRAM_SIM_BIN := $(BRAM_OBJ_DIR)/V$(BRAM_TB_TOP)

# ------------------------------------------------------------
# Processor UART testbench
# ------------------------------------------------------------

UART_CPU_TB_TOP  := processor_uart_tb
UART_CPU_TB_SRC  := $(VERIF_DIR)/$(UART_CPU_TB_TOP).sv
UART_CPU_OBJ_DIR := obj_dir_uart
UART_CPU_SIM_BIN := $(UART_CPU_OBJ_DIR)/V$(UART_CPU_TB_TOP)
UART_CPU_HEX     := $(VERIF_DIR)/programs/uart_transform.hex

# ------------------------------------------------------------
# UART subsystem UVM verification
# ------------------------------------------------------------

UART_UVM_TOP := uart_subsys_tb
UART_UVM_BIN := simv_uart_subsys
UART_UVM_OBJ := csrc_uart_subsys

UART_UVM_SRCS := \
	$(VERIF_DIR)/ip/mem_bus_protocol_assertions.sv \
	$(VERIF_DIR)/ip/uart_mmio_assertions.sv \
	$(VERIF_DIR)/ip/uart_tx_assertions.sv \
	$(UVM_DIR)/interfaces/reset_if.sv \
    $(UVM_DIR)/interfaces/uart_serial_if.sv \
    $(UVM_DIR)/agents/mem_bus/mem_bus_pkg.sv \
	$(UVM_DIR)/agents/uart/uart_pkg.sv \
	$(UVM_DIR)/uart_subsys/uart_boundary_if.sv \
	$(UVM_DIR)/uart_subsys/uart_subsys_pkg.sv \
    $(UVM_DIR)/uart_subsys/uart_subsys_tb.sv

UART_UVM_INCDIRS := \
    +incdir+$(UVM_DIR)/agents/mem_bus \
	+incdir+$(UVM_DIR)/agents/uart \
	+incdir+$(UVM_DIR)/uart_subsys

# ------------------------------------------------------------
# Verilator flags
# ------------------------------------------------------------

LINT_FLAGS := \
    --lint-only \
    --sv \
    -Wall \
    -Wno-fatal

SIM_FLAGS := \
    --binary \
    --timing \
    --sv \
    -Wall \
    -Wno-fatal

# ------------------------------------------------------------
# VCS flags
# ------------------------------------------------------------

VCS_UVM_FLAGS := \
    -full64 \
    -sverilog \
    -ntb_opts $(UVM_VERSION) \
    -timescale=1ns/1ps \
    -cm $(VCS_COV_METRICS) \
    -cm_dir $(UART_COV_DB)

# ------------------------------------------------------------
# Phony targets
# ------------------------------------------------------------

.PHONY: lint lint-system lint-core \
        test-bram build-uvm test-uvm \
		regress-uvm coverage-uvm test-processor-uart clean

# ------------------------------------------------------------
# Lint
# ------------------------------------------------------------

# Default: Complete processor system
lint: lint-system

lint-system:
	$(VERILATOR) $(LINT_FLAGS) \
		--top-module $(SYSTEM_TOP) \
		$(RTL_SRCS)

# Standalone bus-enabled core
lint-core:
	$(VERILATOR) $(LINT_FLAGS) \
		--top-module $(CORE_LINT_TOP) \
		$(RTL_SRCS) \
		$(CORE_LINT_SRC)

# ------------------------------------------------------------
# BRAM system simulation
# ------------------------------------------------------------

$(BRAM_SIM_BIN): $(RTL_SRCS) $(BRAM_TB_SRC) Makefile
	$(VERILATOR) $(SIM_FLAGS) \
		--top-module $(BRAM_TB_TOP) \
		--Mdir $(BRAM_OBJ_DIR) \
		$(RTL_SRCS) \
		$(BRAM_TB_SRC)

test-bram: $(BRAM_SIM_BIN)
	./$(BRAM_SIM_BIN)

# ------------------------------------------------------------
# UART subsystem UVM simulation
# ------------------------------------------------------------

build-uvm:
	$(VCS) $(VCS_UVM_FLAGS) \
		$(UART_UVM_INCDIRS) \
		$(RTL_SRCS) \
		$(UART_UVM_SRCS) \
		-top $(UART_UVM_TOP) \
		-Mdir=$(UART_UVM_OBJ) \
		-o $(UART_UVM_BIN)

test-uvm: build-uvm
	@test -n "$(UVM_TEST)" || { \
		echo "Specify a test using UVM_TEST=<test_name>"; \
		exit 1; \
	}
	./$(UART_UVM_BIN) \
		+UVM_TESTNAME=$(UVM_TEST) \
		-cm $(VCS_COV_METRICS) \
		-cm_dir $(UART_COV_DB) \
		-cm_name $(UVM_TEST)

regress-uvm:
	rm -rf $(UART_COV_DB)
	$(MAKE) build-uvm
	$(PYTHON) $(UVM_DIR)/uart_subsys/run_regression.py \
		--sim ./$(UART_UVM_BIN) \
		--vdb $(UART_COV_DB) \
		--cm $(VCS_COV_METRICS) \
		--log-dir $(UART_REGRESS_LOGS)

coverage-uvm:
	$(URG) \
		-dir $(UART_COV_DB) \
		-format both \
		-report $(UART_COV_REPORT)

# ------------------------------------------------------------
# Processor
# ------------------------------------------------------------

$(UART_CPU_SIM_BIN): $(RTL_SRCS) $(UART_CPU_TB_SRC) $(UART_CPU_HEX) Makefile
	$(VERILATOR) $(SIM_FLAGS) \
		--top-module $(UART_CPU_TB_TOP) \
		--Mdir $(UART_CPU_OBJ_DIR) \
		$(RTL_SRCS) \
		$(UART_CPU_TB_SRC)

test-processor-uart: $(UART_CPU_SIM_BIN)
	./$(UART_CPU_SIM_BIN)

# ------------------------------------------------------------
# Clean
# ------------------------------------------------------------

clean:
	rm -rf $(BRAM_OBJ_DIR) \
		$(UART_UVM_OBJ) \
		$(UART_UVM_BIN) \
		$(UART_CPU_OBJ_DIR) \
		$(UART_UVM_BIN).daidir
