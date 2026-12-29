# ============================================================
# RISC-V Pipelined Processor Build Makefile
# ============================================================

.DEFAULT_GOAL := lint

# ------------------------------------------------------------
# Tools and configuration
# ------------------------------------------------------------

VERILATOR   ?= verilator
VCS         ?= vcs
URG         ?= urg
PYTHON      ?= python3

UVM_VERSION ?= uvm-1.2
UVM_TEST    ?=

VCS_COV_METRICS ?= line+cond+tgl+fsm+branch+assert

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

# Package and interface definitions must come first.
PKG    := $(RTL_DIR)/riscv_pkg.sv
BUS_IF := $(IP_DIR)/memory/mem_bus_if.sv

RTL_FILES := $(shell find $(RTL_DIR) -name "*.sv" \
             ! -name "riscv_pkg.sv" | sort)

IP_FILES := $(shell find $(IP_DIR) -name "*.sv" \
            ! -name "mem_bus_if.sv" | sort)

RTL_SRCS := $(PKG) $(BUS_IF) $(RTL_FILES) $(IP_FILES)

# ------------------------------------------------------------
# Lint configuration
# ------------------------------------------------------------

SYSTEM_TOP    := riscv_system
CORE_LINT_TOP := riscv_core_lint_top
CORE_LINT_SRC := $(VERIF_DIR)/$(CORE_LINT_TOP).sv

# ------------------------------------------------------------
# Standalone core simulation configuration
# ------------------------------------------------------------

MEM_MODEL := $(VERIF_DIR)/ip/mem_bus_memory_model.sv

CORE_TESTS := \
    test-ifbus \
    test-dualbus \
    test-stall-forwarding \
    test-id-ex-hold

test-ifbus:            TB_TOP := processor_ifbus_tb
test-dualbus:          TB_TOP := processor_dualbus_tb
test-stall-forwarding: TB_TOP := processor_stall_forwarding_tb
test-id-ex-hold:       TB_TOP := id_ex_hold_tb

# ------------------------------------------------------------
# BRAM system simulation configuration
# ------------------------------------------------------------

BRAM_TB_TOP  := processor_bram_tb
BRAM_TB_SRC  := $(VERIF_DIR)/$(BRAM_TB_TOP).sv
BRAM_HEX     := $(VERIF_DIR)/programs/bram_system.hex
BRAM_OBJ_DIR := obj_dir_bram
BRAM_SIM_BIN := $(BRAM_OBJ_DIR)/V$(BRAM_TB_TOP)

# ------------------------------------------------------------
# Processor UART simulation configuration
# ------------------------------------------------------------

UART_CPU_TB_TOP  := processor_uart_tb
UART_CPU_TB_SRC  := $(VERIF_DIR)/$(UART_CPU_TB_TOP).sv
UART_CPU_HEX     := $(VERIF_DIR)/programs/uart_transform.hex
UART_CPU_OBJ_DIR := obj_dir_uart
UART_CPU_SIM_BIN := $(UART_CPU_OBJ_DIR)/V$(UART_CPU_TB_TOP)

# ------------------------------------------------------------
# UART subsystem UVM configuration
# ------------------------------------------------------------

UART_UVM_TOP := uart_subsys_tb
UART_UVM_BIN := simv_uart_subsys
UART_UVM_OBJ := csrc_uart_subsys

UART_COV_DB       := uart_subsys.vdb
UART_COV_REPORT   := uart_subsys_coverage.rpt
UART_REGRESS_LOGS := uart_regression_logs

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
# Simulator flags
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
        $(CORE_TESTS) test-core \
        test-bram test-processor-uart regress-processor \
        build-uart test-uart regress-uart coverage-uart \
        clean clean-reports

# ------------------------------------------------------------
# Lint
# ------------------------------------------------------------

lint: lint-system

lint-system:
	$(VERILATOR) $(LINT_FLAGS) \
		--top-module $(SYSTEM_TOP) \
		$(RTL_SRCS)

lint-core:
	$(VERILATOR) $(LINT_FLAGS) \
		--top-module $(CORE_LINT_TOP) \
		$(RTL_SRCS) \
		$(CORE_LINT_SRC)

# ------------------------------------------------------------
# Standalone core simulation
# ------------------------------------------------------------

$(CORE_TESTS):
	$(VERILATOR) $(SIM_FLAGS) \
		--top-module $(TB_TOP) \
		--Mdir obj_dir_$(TB_TOP) \
		$(RTL_SRCS) \
		$(MEM_MODEL) \
		$(VERIF_DIR)/$(TB_TOP).sv
	./obj_dir_$(TB_TOP)/V$(TB_TOP)

test-core: $(CORE_TESTS)

# ------------------------------------------------------------
# BRAM system simulation
# ------------------------------------------------------------

$(BRAM_SIM_BIN): $(RTL_SRCS) $(BRAM_TB_SRC) $(BRAM_HEX) Makefile
	$(VERILATOR) $(SIM_FLAGS) \
		--top-module $(BRAM_TB_TOP) \
		--Mdir $(BRAM_OBJ_DIR) \
		$(RTL_SRCS) \
		$(BRAM_TB_SRC)

test-bram: $(BRAM_SIM_BIN)
	./$(BRAM_SIM_BIN)

# ------------------------------------------------------------
# Processor UART simulation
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
# Processor regression
# ------------------------------------------------------------

regress-processor: test-core test-bram test-processor-uart

# ------------------------------------------------------------
# UART subsystem UVM simulation
# ------------------------------------------------------------

# ------------------------------------------------------------
# UART subsystem verification (UVM)
# ------------------------------------------------------------

build-uart:
	$(VCS) $(VCS_UVM_FLAGS) \
		$(UART_UVM_INCDIRS) \
		$(RTL_SRCS) \
		$(UART_UVM_SRCS) \
		-top $(UART_UVM_TOP) \
		-Mdir=$(UART_UVM_OBJ) \
		-o $(UART_UVM_BIN)

test-uart: build-uart
	@test -n "$(UVM_TEST)" || { \
		echo "Specify a test using UVM_TEST=<test_name>"; \
		exit 1; \
	}
	./$(UART_UVM_BIN) \
		+UVM_TESTNAME=$(UVM_TEST) \
		-cm $(VCS_COV_METRICS) \
		-cm_dir $(UART_COV_DB) \
		-cm_name $(UVM_TEST)

regress-uart:
	rm -rf $(UART_COV_DB)
	$(MAKE) build-uart
	$(PYTHON) $(UVM_DIR)/uart_subsys/run_regression.py \
		--sim ./$(UART_UVM_BIN) \
		--vdb $(UART_COV_DB) \
		--cm $(VCS_COV_METRICS) \
		--log-dir $(UART_REGRESS_LOGS)

coverage-uart:
	$(URG) \
		-dir $(UART_COV_DB) \
		-format both \
		-report $(UART_COV_REPORT)

# ------------------------------------------------------------
# Cleanup
# ------------------------------------------------------------

# Remove compiled simulation artifacts.
clean:
	rm -rf $(BRAM_OBJ_DIR) \
		$(UART_CPU_OBJ_DIR) \
		obj_dir_processor_ifbus_tb \
		obj_dir_processor_dualbus_tb \
		obj_dir_processor_stall_forwarding_tb \
		obj_dir_id_ex_hold_tb \
		$(UART_UVM_OBJ) \
		$(UART_UVM_BIN) \
		$(UART_UVM_BIN).daidir

# Remove coverage databases, reports and regression logs.
clean-reports:
	rm -rf $(UART_COV_DB) \
		$(UART_COV_REPORT) \
		$(UART_REGRESS_LOGS)
