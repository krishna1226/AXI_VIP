# ==============================================================================
# KRISHNA.P / UVM TESTBENCH MAKEFILE
# Project: AXI_VIP
# Target: QuestaSim / ModelSim 3-Step Flow (vlog -> vopt -> vsim)
# Standard: IEEE 1800.2 UVM 1.2 / UVM 1.1d Compliant
# ==============================================================================

# 1. RTL File (No RTL - Standalone VIP testbench)
RTL          ?=

# 2. Testbench Files in Compilation Order
#    - Interfaces first
#    - Agent packages
#    - UVC environment packages
#    - Verification environment package
#    - Test package
#    - Top module
TB           ?= ../ENV/axi_defines.sv                                           \
                ../ENV/MASTER_AGENT_UVC/axi_master_if.sv                        \
                ../ENV/SLAVE_AGENT_UVC/axi_slave_if.sv                          \
                ../ENV/MASTER_AGENT_UVC/axi_master_pkg.sv                      \
                ../ENV/SLAVE_AGENT_UVC/axi_slave_pkg.sv                        \
                ../ENV/axi_env_pkg.sv                                           \
                ../TEST/axi_test_pkg.sv                                         \
                ../TOP/axi_tb_top.sv

# 3. Include Directories (auto-converted to +incdir+ flags)
INCDIRS      ?= ../ENV/MASTER_AGENT_UVC                                         \
                ../ENV/SLAVE_AGENT_UVC                                          \
                ../ENV                                                          \
                ../TEST                                                         \
                ../TEST/SEQS                                                    \
                ../TEST/VSEQS                                                   \
                ../TEST/TESTCASES                                               \
                ../TOP

# 4. Testbench Top Module & vopt Elaboration Names
TB_TOP       ?= axi_tb_top
OPT_TOP      ?= $(TB_TOP)_opt
DESIGN_BIN   ?= design.bin

# 5. UVM Library Specification in QuestaSim
#    mtiUvm binds explicitly to Questa's precompiled UVM package.
UVM_LIB      ?= mtiUvm

# 6. Default Individual Test Name & Seed
TEST         ?= axi_sanity_test
SEED         ?= 100

# 7. Comprehensive Regression Test Suite
REGRESS_LIST ?= axi_base_test axi_sanity_test axi_burst_fixed_test axi_burst_wrap_test axi_burst_incr_long_test axi_4k_boundary_test axi_wstrb_exact_test axi_wstrb_sparse_test axi_pipelined_depth_test axi_raw_hazard_test axi_ready_backpressure_test axi_resp_latency_test axi_ooo_interleave_test axi_multi_agent_test axi_passive_cfg_test axi_direct_vs_storage_test axi_random_burst_mix_test axi_random_strobe_test axi_random_id_test axi_random_concurrency_test axi_full_feature_test axi_err_resp_test axi_sva_violation_test axi_orphan_fatality_test axi_sva_burst_and_id_err_test axi_sva_resp_handshake_err_test axi_partial_drop_and_fifo_limit_test axi_stress_zero_gap_test axi_stress_mid_reset_pipelined_test axi_stress_multi_agent_flood_test axi_stress_reset_matrix_test axi_stress_clock_boundary_test axi_w_before_aw_test axi_master_ready_backpressure_test axi_same_id_ordering_ooo_test axi_zero_strb_unwritten_mem_test axi_param_width_64b_test axi_exokay_storage_test axi_oob_addr_wrap_test axi_sva_illegal_size_burst_xz_test axi_sva_resp_order_and_overrun_test axi_slave_fifo_overflow_test axi_stress_1agent_backpressure_test axi_axi3_w_interleave_test axi_param_width_16b_32a64d_test axi_param_width_128b_and_env_api_test axi_uvc_isolation_cfg_test axi_master_only_iso_test axi_seq_modes_and_strb_table_test axi_rd_exp_orphan_fatality_test axi_stress_reset_phase_corners_test axi_wrap_fixed_raw_hazard_test axi_multi_lane_passive_cfg_test axi_multi_lane_cov_closure_test

# 8. UVM 1.1d Runtime Controls (overridable on the command line)
#    Examples:
#      make sim TEST=axi_base_test
#      make sim +UVM_TESTNAME=axi_base_test
#      make sim +UVM_VERBOSITY=UVM_NONE
#      make sim +UVM_TIMEOUT=10000000
#      make sim +UVM_MAX_QUIT_COUNT=5
#      make sim +SEED=200 +my_custom_flag=1

# Check if +UVM_TESTNAME or UVM_TESTNAME was passed (via Make variable or MAKECMDGOALS)
ifneq ($(origin +UVM_TESTNAME),undefined)
  TEST := $(+UVM_TESTNAME)
else ifdef UVM_TESTNAME
  TEST := $(UVM_TESTNAME)
else
  PLUS_TEST := $(patsubst +UVM_TESTNAME=%,%,$(filter +UVM_TESTNAME=%, $(MAKECMDGOALS)))
  ifneq ($(PLUS_TEST),)
    TEST := $(PLUS_TEST)
  endif
endif

# Check if +UVM_VERBOSITY or UVM_VERBOSITY was passed (via Make variable or MAKECMDGOALS)
ifneq ($(origin +UVM_VERBOSITY),undefined)
  VERBOSITY := $(+UVM_VERBOSITY)
else ifdef UVM_VERBOSITY
  VERBOSITY := $(UVM_VERBOSITY)
else
  PLUS_VERB := $(patsubst +UVM_VERBOSITY=%,%,$(filter +UVM_VERBOSITY=%, $(MAKECMDGOALS)))
  ifneq ($(PLUS_VERB),)
    VERBOSITY := $(PLUS_VERB)
  endif
endif

# Check if +UVM_TIMEOUT was passed (via Make variable or MAKECMDGOALS)
ifneq ($(origin +UVM_TIMEOUT),undefined)
  UVM_TIMEOUT := $(+UVM_TIMEOUT)
else
  PLUS_TIMEOUT := $(patsubst +UVM_TIMEOUT=%,%,$(filter +UVM_TIMEOUT=%, $(MAKECMDGOALS)))
  ifneq ($(PLUS_TIMEOUT),)
    UVM_TIMEOUT := $(PLUS_TIMEOUT)
  endif
endif

# Check if +UVM_MAX_QUIT_COUNT was passed (via Make variable or MAKECMDGOALS)
ifneq ($(origin +UVM_MAX_QUIT_COUNT),undefined)
  UVM_MAX_QUIT := $(+UVM_MAX_QUIT_COUNT)
else
  PLUS_QUIT := $(patsubst +UVM_MAX_QUIT_COUNT=%,%,$(filter +UVM_MAX_QUIT_COUNT=%, $(MAKECMDGOALS)))
  ifneq ($(PLUS_QUIT),)
    UVM_MAX_QUIT := $(PLUS_QUIT)
  endif
endif

# Check if +SEED was passed (via Make variable)
ifneq ($(origin +SEED),undefined)
  SEED := $(+SEED)
endif

# Check if AXI_VERSION or +AXI_VERSION was passed
ifneq ($(origin +AXI_VERSION),undefined)
  AXI_VERSION := $(+AXI_VERSION)
else
  PLUS_AXI_VER := $(patsubst +AXI_VERSION=%,%,$(filter +AXI_VERSION=%, $(MAKECMDGOALS)))
  ifneq ($(PLUS_AXI_VER),)
    AXI_VERSION := $(PLUS_AXI_VER)
  endif
endif

# Check if NUM_AGENTS or +NUM_AGENTS was passed
ifneq ($(origin +NUM_AGENTS),undefined)
  NUM_AGENTS := $(+NUM_AGENTS)
else
  PLUS_NUM_A := $(patsubst +NUM_AGENTS=%,%,$(filter +NUM_AGENTS=%, $(MAKECMDGOALS)))
  ifneq ($(PLUS_NUM_A),)
    NUM_AGENTS := $(PLUS_NUM_A)
  endif
endif

# Check if WAVE_MODE or +WAVE_MODE or WAVE_TYPE was passed
WAVE_MODE ?= master
ifneq ($(origin +WAVE_MODE),undefined)
  WAVE_MODE := $(+WAVE_MODE)
else ifdef WAVE_TYPE
  WAVE_MODE := $(WAVE_TYPE)
else
  PLUS_WAVE := $(patsubst +WAVE_MODE=%,%,$(filter +WAVE_MODE=%, $(MAKECMDGOALS)))
  ifneq ($(PLUS_WAVE),)
    WAVE_MODE := $(PLUS_WAVE)
  endif
endif
export WAVE_MODE

# AXI runtime plusargs building
AXI_PLUSARGS :=
ifdef AXI_VERSION
  AXI_PLUSARGS += +AXI_VERSION=$(AXI_VERSION)
endif
ifdef NUM_AGENTS
  AXI_PLUSARGS += +NUM_AGENTS=$(NUM_AGENTS)
endif
ifdef CLK_PERIOD_NS
  AXI_PLUSARGS += +CLK_PERIOD_NS=$(CLK_PERIOD_NS)
endif
ifdef CLK_HALF_PERIOD_NS
  AXI_PLUSARGS += +CLK_HALF_PERIOD_NS=$(CLK_HALF_PERIOD_NS)
endif
ifdef CLK_FREQ_MHZ
  AXI_PLUSARGS += +CLK_FREQ_MHZ=$(CLK_FREQ_MHZ)
endif
ifdef RESET_CYCLES
  AXI_PLUSARGS += +RESET_CYCLES=$(RESET_CYCLES)
endif
ifdef DRAIN_CYCLES
  AXI_PLUSARGS += +DRAIN_CYCLES=$(DRAIN_CYCLES)
endif
ifdef DRAIN_NS
  AXI_PLUSARGS += +DRAIN_NS=$(DRAIN_NS)
endif

VERBOSITY    ?= UVM_MEDIUM
# Note: With timescale 1ns/1ps, UVM evaluates integer timeout in simulator precision units (1ps).
# 1000000000 ps = 1 ms = 100,000 clock cycles (sufficient for long test sequences).
UVM_TIMEOUT  ?= 1000000000
UVM_MAX_QUIT ?= 10

# Capture any additional arbitrary plusargs passed directly on the command line
# Handled from MAKEOVERRIDES (args with =) and MAKECMDGOALS (args without =)
FILTER_PATTERNS := +UVM_TESTNAME=% +UVM_VERBOSITY=% +UVM_TIMEOUT=% +UVM_MAX_QUIT_COUNT=% +SEED=% \
                   +AXI_VERSION=% +NUM_AGENTS=% +WAVE_MODE=% +WAVE_TYPE=%
FILTER_GOALS    := +UVM_TESTNAME% +UVM_VERBOSITY% +UVM_TIMEOUT% +UVM_MAX_QUIT_COUNT% +SEED% \
                   +AXI_VERSION% +NUM_AGENTS% +WAVE_MODE% +WAVE_TYPE%
CMD_PLUS_VARS  := $(filter-out $(FILTER_PATTERNS), $(filter +%, $(MAKEOVERRIDES)))
CMD_PLUS_GOALS := $(filter-out $(FILTER_GOALS), $(filter +%, $(MAKECMDGOALS)))
EXTRA_ARGS     ?= $(CMD_PLUS_VARS) $(CMD_PLUS_GOALS)

# 9. Environment & Tool Configuration
BROWSER      ?= firefox
WORK_DIR     ?= work
WORK_500MHZ  ?= work_500mhz
WORK_64B     ?= work_64b
WORK_16B     ?= work_16b
WORK_32A_64D ?= work_32a_64d
WORK_128B    ?= work_128b
LOG_DIR      ?= logs
MERGED_UCDB  ?= merged.ucdb
COV_DIR      ?= covhtmlreport

# ==============================================================================
# COMPILER, OPTIMIZER & SIMULATOR FLAGS (UVM 1.1d)
# ==============================================================================
INC_FLAGS  = $(addprefix +incdir+, $(INCDIRS))

# vlog: SystemVerilog compile with explicit timescale, full visibility & coverage instrumentation
VLOG_BASE_FLAGS = -sv -timescale 1ns/1ps +acc -coveropt 3 +cover $(INC_FLAGS)
VLOG_FLAGS      = $(VLOG_BASE_FLAGS) -work $(WORK_DIR)

# vopt: Static elaboration with explicit UVM 1.1d binding & coverage (fast, no Visualizer DB overhead)
VOPT_FLAGS     ?= -L $(UVM_LIB) +acc -coveropt 3 $(TB_TOP) -o $(OPT_TOP)

# vopt: Static elaboration with Visualizer design database generation
VOPT_VIS_FLAGS ?= -L $(UVM_LIB) +acc -coveropt 3 -designfile $(DESIGN_BIN) $(TB_TOP) -o $(OPT_TOP)

# vsim base flags: UVM 1.1d binding + assertions + coverage + random seed
VSIM_FLAGS = -L $(UVM_LIB) -assertdebug -coverage -sv_seed $(SEED)

# UVM 1.1d plusargs:
#   -uvmcontrol=none    -> Disable Questa automated UVM transaction tracing overhead
#   +UVM_NO_RELNOTES    -> Suppresses the verbose UVM 1.1d release notes header in logs
#   +UVM_VERBOSITY      -> Global verbosity threshold (UVM_LOW, UVM_MEDIUM, UVM_HIGH, etc.)
#   +UVM_TIMEOUT        -> Simulation timeout in ns with override flag (,YES)
#   +UVM_MAX_QUIT_COUNT -> Max UVM_ERROR count before abort with override flag (,YES)
#   $(EXTRA_ARGS)       -> Pass arbitrary additional plusargs from the command line
UVM_FLAGS  = -uvmcontrol=none \
             +UVM_NO_RELNOTES \
             +UVM_VERBOSITY=$(VERBOSITY) \
             +UVM_TIMEOUT=$(UVM_TIMEOUT),YES \
             +UVM_MAX_QUIT_COUNT=$(UVM_MAX_QUIT),YES \
             $(AXI_PLUSARGS) \
             $(EXTRA_ARGS)

# ==============================================================================
# PHONY TARGETS DECLARATION
# ==============================================================================
.PHONY: all comp comp_vis comp_500mhz comp_16b comp_32a_64d comp_64b comp_128b \
        sim sim_vis sim_500mhz sim_16b sim_32a_64d sim_64b sim_128b gui vis_live vis \
        regress regress_gui regress_vis merge cov report del help

.DEFAULT_GOAL := help

# Catch-all pattern rule for plusargs passed directly on command line (e.g. +UVM_VERBOSITY=..., +UVM_PHASE_TRACE)
+%:
	@:

all: comp sim

# ==============================================================================
# TARGETS & COMMANDS
# ==============================================================================

## Create working library if it does not already exist
$(WORK_DIR):
	vlib $(WORK_DIR)
	vmap work $(WORK_DIR)

## Create logs directory if it does not already exist
$(LOG_DIR):
	mkdir -p $(LOG_DIR)

## =============================================================================
## 1. Standard Compilation & Static Elaboration (Fast / Non-Visualizer)
## =============================================================================
comp: $(WORK_DIR) $(LOG_DIR)
	@echo "//================== Standard Compilation & Elaboration =====================//"
	vlog $(VLOG_FLAGS) -l $(LOG_DIR)/compile.log $(RTL) $(TB)
	vopt $(VOPT_FLAGS) -l $(LOG_DIR)/elaborate.log
	@echo "//================= Standard Compilation Complete ============================//"

## =============================================================================
## 1b. Dedicated Visualizer Compilation & Static Elaboration
## =============================================================================
comp_vis: $(WORK_DIR) $(LOG_DIR)
	@echo "//================ Visualizer Compilation & Elaboration ======================//"
	vlog $(VLOG_FLAGS) -l $(LOG_DIR)/compile.log $(RTL) $(TB)
	vopt $(VOPT_VIS_FLAGS) -l $(LOG_DIR)/elaborate_vis.log
	@echo "//================ Visualizer Compilation Complete ===========================//"

## =============================================================================
## 1c. Dedicated 500 MHz Clock Boundary Compilation (AXI_CLOCK_HALF_PERIOD=1ns)
## =============================================================================
comp_500mhz: $(LOG_DIR)
	@echo "//================ 500 MHz Compilation & Elaboration =====================//"
	@rm -rf $(WORK_500MHZ) && vlib $(WORK_500MHZ)
	vlog $(VLOG_BASE_FLAGS) -work $(WORK_500MHZ) +define+AXI_CLOCK_HALF_PERIOD=1ns -l $(LOG_DIR)/compile_500mhz.log $(RTL) $(TB)
	vopt -L $(UVM_LIB) -work $(WORK_500MHZ) +acc -coveropt 3 $(WORK_500MHZ).$(TB_TOP) -o $(OPT_TOP) -l $(LOG_DIR)/elaborate_500mhz.log
	@echo "//================ 500 MHz Compilation Complete ==========================//"

sim_500mhz:
	@if [ ! -d "$(WORK_500MHZ)" ]; then \
		echo "Error: $(WORK_500MHZ) not found. Run 'make comp_500mhz' first."; \
		exit 1; \
	fi
	@echo "//================ 500 MHz Simulation Starts: $(TEST) ==================//"
	vsim $(VSIM_FLAGS) $(UVM_FLAGS) +EXPECT_500MHZ=1 -work $(WORK_500MHZ) $(WORK_500MHZ).$(OPT_TOP) \
		-l $(LOG_DIR)/sim_500mhz_$(TEST).log \
		-c -do "coverage save -onexit -directive -cvg -codeall $(TEST).ucdb; run -all; exit" \
		+UVM_TESTNAME=$(TEST)
	@echo "//================ 500 MHz Simulation Ended: $(TEST) ===================//"

## =============================================================================
## 1d. Dedicated 64-Bit Width Parameterization Compilation (64b/64b/6b)
## =============================================================================
comp_64b: $(LOG_DIR)
	@echo "//================ 64-Bit Compilation & Elaboration ========================//"
	@rm -rf $(WORK_64B) && vlib $(WORK_64B)
	vlog $(VLOG_BASE_FLAGS) -work $(WORK_64B) +define+AXI_DEFAULT_ADDR_WIDTH=64 +define+AXI_DEFAULT_DATA_WIDTH=64 +define+AXI_DEFAULT_ID_WIDTH=6 -l $(LOG_DIR)/compile_64b.log $(RTL) $(TB)
	vopt -L $(UVM_LIB) -work $(WORK_64B) +acc -coveropt 3 $(WORK_64B).$(TB_TOP) -o $(OPT_TOP) -l $(LOG_DIR)/elaborate_64b.log
	@echo "//================ 64-Bit Compilation Complete ============================//"

sim_64b:
	@if [ ! -d "$(WORK_64B)" ]; then \
		echo "Error: $(WORK_64B) not found. Run 'make comp_64b' first."; \
		exit 1; \
	fi
	@echo "//================ 64-Bit Simulation Starts: $(TEST) ====================//"
	vsim $(VSIM_FLAGS) $(UVM_FLAGS) +EXPECT_64B=1 -work $(WORK_64B) $(WORK_64B).$(OPT_TOP) \
		-l $(LOG_DIR)/sim_64b_$(TEST).log \
		-c -do "coverage save -onexit -directive -cvg -codeall $(TEST).ucdb; run -all; exit" \
		+UVM_TESTNAME=$(TEST)
	@echo "//================ 64-Bit Simulation Ended: $(TEST) =====================//"

## =============================================================================
## 1e. Parameterized Narrow, Asymmetric, and Wide Compilation/Simulation Targets
## =============================================================================
comp_16b: $(LOG_DIR)
	@echo "//================ 16-Bit Narrow Compilation & Elaboration ================//"
	@rm -rf $(WORK_16B) && vlib $(WORK_16B)
	vlog $(VLOG_BASE_FLAGS) -work $(WORK_16B) +define+AXI_DEFAULT_ADDR_WIDTH=16 +define+AXI_DEFAULT_DATA_WIDTH=16 +define+AXI_DEFAULT_ID_WIDTH=4 -l $(LOG_DIR)/compile_16b.log $(RTL) $(TB)
	vopt -L $(UVM_LIB) -work $(WORK_16B) +acc -coveropt 3 $(WORK_16B).$(TB_TOP) -o $(OPT_TOP) -l $(LOG_DIR)/elaborate_16b.log
	@echo "//================ 16-Bit Narrow Compilation Complete =====================//"

sim_16b:
	@if [ ! -d "$(WORK_16B)" ]; then \
		echo "Error: $(WORK_16B) not found. Run 'make comp_16b' first."; \
		exit 1; \
	fi
	@echo "//================ 16-Bit Narrow Simulation Starts: $(TEST) ==============//"
	vsim $(VSIM_FLAGS) $(UVM_FLAGS) +EXPECT_16B=1 -work $(WORK_16B) $(WORK_16B).$(OPT_TOP) \
		-l $(LOG_DIR)/sim_16b_$(TEST).log \
		-c -do "coverage save -onexit -directive -cvg -codeall $(TEST).ucdb; run -all; exit" \
		+UVM_TESTNAME=$(TEST)
	@echo "//================ 16-Bit Narrow Simulation Ended: $(TEST) ===============//"

comp_32a_64d: $(LOG_DIR)
	@echo "//================ 32A/64D Asymmetric Compilation & Elaboration ==========="
	@rm -rf $(WORK_32A_64D) && vlib $(WORK_32A_64D)
	vlog $(VLOG_BASE_FLAGS) -work $(WORK_32A_64D) +define+AXI_DEFAULT_ADDR_WIDTH=32 +define+AXI_DEFAULT_DATA_WIDTH=64 +define+AXI_DEFAULT_ID_WIDTH=4 -l $(LOG_DIR)/compile_32a_64d.log $(RTL) $(TB)
	vopt -L $(UVM_LIB) -work $(WORK_32A_64D) +acc -coveropt 3 $(WORK_32A_64D).$(TB_TOP) -o $(OPT_TOP) -l $(LOG_DIR)/elaborate_32a_64d.log
	@echo "//================ 32A/64D Asymmetric Compilation Complete ===============//"

sim_32a_64d:
	@if [ ! -d "$(WORK_32A_64D)" ]; then \
		echo "Error: $(WORK_32A_64D) not found. Run 'make comp_32a_64d' first."; \
		exit 1; \
	fi
	@echo "//================ 32A/64D Asymmetric Simulation Starts: $(TEST) ========//"
	vsim $(VSIM_FLAGS) $(UVM_FLAGS) +EXPECT_32A_64D=1 -work $(WORK_32A_64D) $(WORK_32A_64D).$(OPT_TOP) \
		-l $(LOG_DIR)/sim_32a_64d_$(TEST).log \
		-c -do "coverage save -onexit -directive -cvg -codeall $(TEST).ucdb; run -all; exit" \
		+UVM_TESTNAME=$(TEST)
	@echo "//================ 32A/64D Asymmetric Simulation Ended: $(TEST) =========//"

comp_128b: $(LOG_DIR)
	@echo "//================ 128-Bit Wide Compilation & Elaboration ================//"
	@rm -rf $(WORK_128B) && vlib $(WORK_128B)
	vlog $(VLOG_BASE_FLAGS) -work $(WORK_128B) +define+AXI_DEFAULT_ADDR_WIDTH=64 +define+AXI_DEFAULT_DATA_WIDTH=128 +define+AXI_DEFAULT_ID_WIDTH=8 -l $(LOG_DIR)/compile_128b.log $(RTL) $(TB)
	vopt -L $(UVM_LIB) -work $(WORK_128B) +acc -coveropt 3 $(WORK_128B).$(TB_TOP) -o $(OPT_TOP) -l $(LOG_DIR)/elaborate_128b.log
	@echo "//================ 128-Bit Wide Compilation Complete ====================//"

sim_128b:
	@if [ ! -d "$(WORK_128B)" ]; then \
		echo "Error: $(WORK_128B) not found. Run 'make comp_128b' first."; \
		exit 1; \
	fi
	@echo "//================ 128-Bit Wide Simulation Starts: $(TEST) ==============//"
	vsim $(VSIM_FLAGS) $(UVM_FLAGS) +EXPECT_128B=1 -work $(WORK_128B) $(WORK_128B).$(OPT_TOP) \
		-l $(LOG_DIR)/sim_128b_$(TEST).log \
		-c -do "coverage save -onexit -directive -cvg -codeall $(TEST).ucdb; run -all; exit" \
		+UVM_TESTNAME=$(TEST)
	@echo "//================ 128-Bit Wide Simulation Ended: $(TEST) ===============//"

## =============================================================================
## 2. Single Simulation - Batch Mode (Standalone)
##    Usage: make sim TEST=cfs_algn_test_base VERBOSITY=UVM_HIGH
## =============================================================================
sim:
	@if [ ! -d "$(WORK_DIR)" ]; then \
		echo "Error: $(WORK_DIR) not found. Run 'make comp' first."; \
		exit 1; \
	fi
	@echo "//==================== Simulation Starts: $(TEST) [$(VERBOSITY)] =====================//"
	vsim $(VSIM_FLAGS) $(UVM_FLAGS) $(OPT_TOP) \
		-l $(LOG_DIR)/sim_$(TEST).log \
		-c -do "coverage save -onexit -directive -cvg -codeall $(TEST).ucdb; run -all; exit" \
		+UVM_TESTNAME=$(TEST)
	@echo "//==================== Simulation Ended: $(TEST) =========================//"
	@echo "Log file:    $(LOG_DIR)/sim_$(TEST).log"
	@echo "UCDB file:   $(TEST).ucdb"

## =============================================================================
## 2b. Visualizer Batch Simulation (Generates qwave.db for 'make vis')
##    Usage: make sim_vis TEST=cfs_algn_test_base
## =============================================================================
sim_vis:
	@if [ ! -f "$(DESIGN_BIN)" ]; then \
		echo "Error: $(DESIGN_BIN) not found. Run 'make comp_vis' first."; \
		exit 1; \
	fi
	@echo "//==================== Visualizer Sim Starts: $(TEST) =====================//"
	vsim $(VSIM_FLAGS) $(UVM_FLAGS) $(OPT_TOP) \
		-qwavedb=+assertion+signal+wavefile=$(TEST).qwave.db \
		-l $(LOG_DIR)/sim_vis_$(TEST).log \
		-c -do "coverage save -onexit -directive -cvg -codeall $(TEST).ucdb; run -all; exit" \
		+UVM_TESTNAME=$(TEST)
	@echo "//==================== Visualizer Sim Ended: $(TEST) =======================//"
	@echo "Log file:    $(LOG_DIR)/sim_vis_$(TEST).log"
	@echo "UCDB file:   $(TEST).ucdb"
	@echo "QWAVE DB:    $(TEST).qwave.db -- Run 'make vis TEST=$(TEST)' to view."

## =============================================================================
## 3. Single Simulation - Classic Questa GUI with Auto-Loaded Waves
##    Usage: make gui TEST=cfs_algn_test_base WAVE_MODE=both
## =============================================================================
gui:
	@if [ ! -d "$(WORK_DIR)" ]; then \
		echo "Error: $(WORK_DIR) not found. Run 'make comp' first."; \
		exit 1; \
	fi
	@if [ ! -f "wave.do" ] && [ -f "../wave.do" ]; then \
		cp ../wave.do wave.do; \
	fi
	@echo "//==================== GUI Simulation Starts: $(TEST) [$(WAVE_MODE)] =====================//"
	vsim -gui $(VSIM_FLAGS) $(UVM_FLAGS) $(OPT_TOP) \
		-do wave.do \
		-l $(LOG_DIR)/sim_gui_$(TEST).log \
		+UVM_TESTNAME=$(TEST) &

## =============================================================================
## 4. Interactive Visualizer Live Simulation
##    Usage: make vis_live TEST=cfs_algn_test_base
## =============================================================================
vis_live: comp_vis
	@echo "//==================== Visualizer Live Starts: $(TEST) =====================//"
	vsim -visualizer $(VSIM_FLAGS) $(UVM_FLAGS) $(OPT_TOP) \
		-qwavedb=+assertion+signal+wavefile=$(TEST).qwave.db \
		-l $(LOG_DIR)/sim_vis_$(TEST).log \
		+UVM_TESTNAME=$(TEST) &

## =============================================================================
## 5. Post-Simulation Visualizer Waveform Viewer
##    Usage: make vis TEST=cfs_algn_test_base
## =============================================================================
vis:
	@if [ ! -e "$(TEST).qwave.db" ]; then \
		echo "Error: $(TEST).qwave.db not found. Run 'make sim_vis TEST=$(TEST)' first."; \
		exit 1; \
	fi
	@if [ ! -f "$(DESIGN_BIN)" ]; then \
		echo "Error: $(DESIGN_BIN) not found. Run 'make comp_vis' first."; \
		exit 1; \
	fi
	@echo "//================ Opening Visualizer: $(TEST).qwave.db =================//"
	visualizer -designfile $(DESIGN_BIN) $(TEST).qwave.db &

## =============================================================================
## 6. Streamlined Regression Suite (Sequential execution of all tests)
##    Usage: make regress [VERBOSITY=UVM_LOW]
## =============================================================================
regress: comp
	@echo "//==================== Regression Starts =====================//"
	@rm -f *.ucdb $(MERGED_UCDB)
	@set -e; for t in $(REGRESS_LIST); do \
		echo "--> Running Test: $$t  [Verbosity: $(VERBOSITY)]"; \
		vsim $(VSIM_FLAGS) $(UVM_FLAGS) $(OPT_TOP) \
			-qwavedb=+assertion+signal+wavefile=$$t.qwave.db \
			-l $(LOG_DIR)/sim_$$t.log -c \
			-do "coverage save -onexit -directive -cvg -codeall $$t.ucdb; run -all; exit" \
			+UVM_TESTNAME=$$t; \
	done
	@echo "//==================== Regression Ended ======================//"
	@echo "Regression finished successfully. Run 'make report' to merge UCDBs and generate reports."

## =============================================================================
## 7. Coverage Operations
## =============================================================================
## Merge coverage files
merge:
	@echo "//================ Merging Coverage Files =================//"
	vcover merge $(MERGED_UCDB) *.ucdb

## Generate HTML & Text coverage reports
cov: merge
	@echo "//================ Generating Coverage Reports =================//"
	vcover report -details -html -htmldir $(COV_DIR) $(MERGED_UCDB)
	vcover report -output my_coverage_log.txt -details $(MERGED_UCDB)
	@echo "Coverage reports: HTML -> '$(COV_DIR)/index.html'  Text -> 'my_coverage_log.txt'"

## Single consolidated coverage target (Merge + Reports + Browser)
report: merge
	@echo "//================ Generating Coverage Reports =================//"
	vcover report -details -html -htmldir $(COV_DIR) $(MERGED_UCDB)
	vcover report -output my_coverage_log.txt -details $(MERGED_UCDB)
	@echo "Coverage reports: HTML -> '$(COV_DIR)/index.html'  Text -> 'my_coverage_log.txt'"
	@echo "//================ Opening Coverage Report =================//"
	$(BROWSER) $(COV_DIR)/index.html &

## Open merged UCDB in Questa Classic GUI
regress_gui:
	@if [ ! -f "$(MERGED_UCDB)" ]; then \
		echo "$(MERGED_UCDB) not found -> merging *.ucdb first..."; \
		vcover merge $(MERGED_UCDB) *.ucdb; \
	fi
	@echo "//================ Opening Coverage in Questa GUI =================//"
	vsim -gui -viewcov $(MERGED_UCDB) &

## Open merged UCDB in Siemens Visualizer
regress_vis:
	@if [ ! -f "$(MERGED_UCDB)" ]; then \
		echo "$(MERGED_UCDB) not found -> merging *.ucdb first..."; \
		vcover merge $(MERGED_UCDB) *.ucdb; \
	fi
	@echo "//================ Opening Coverage in Visualizer =================//"
	visualizer -viewcov $(MERGED_UCDB) &

## =============================================================================
## 8. Cleanup (Preserves wave.do)
## =============================================================================
del:
	@echo "//================ Cleaning Project Directory =================//"
	rm -rf $(WORK_DIR) $(WORK_500MHZ) $(WORK_64B) $(WORK_16B) $(WORK_32A_64D) $(WORK_128B) qrun.out/ vsim.wlf qrun.log *.ucdb $(MERGED_UCDB) $(COV_DIR) \
	       transcript $(LOG_DIR)/*.log my_coverage_log.txt *.wlf *.qwave.db \
	       visualizer.log $(DESIGN_BIN) certe_dump.xml s.log
	@echo "Cleanup complete."

## =============================================================================
## 9. Quick Command Reference
## =============================================================================
help:
	@echo ""
	@echo "+-----------------------------------------------------------------------------+"
	@echo "|                    AXI_VIP -- UVM Simulation Makefile                       |"
	@echo "+==================+==========================================================+"
	@echo "|  make comp       | Standard compile RTL+TB and elaborate with vopt (fast)   |"
	@echo "|  make comp_16b   | Compile with 16-bit addr/16-bit data/4-bit ID overrides   |"
	@echo "|  make comp_32a_64d| Compile with 32-bit addr/64-bit data/4-bit ID overrides  |"
	@echo "|  make comp_64b   | Compile with 64-bit addr/64-bit data/6-bit ID overrides   |"
	@echo "|  make comp_128b  | Compile with 64-bit addr/128-bit data/8-bit ID overrides  |"
	@echo "|  make comp_vis   | Compile and elaborate with Visualizer DB (design.bin)    |"
	@echo "|  make sim        | Standalone batch sim (no recompile) TEST=<name>          |"
	@echo "|  make sim_vis    | Batch sim with Visualizer waveform dump (qwave.db)       |"
	@echo "|  make gui        | Questa Classic GUI sim with wave.do                      |"
	@echo "|  make vis_live   | Visualizer interactive live sim                          |"
	@echo "|  make vis        | Open post-sim waveform in Visualizer                     |"
	@echo "|  make regress    | Run regression suite (all tests)                         |"
	@echo "|  make merge      | Merge all *.ucdb files into $(MERGED_UCDB)                  |"
	@echo "|  make cov        | Generate HTML + Text coverage reports                    |"
	@echo "|  make report     | Merge UCDBs, generate HTML/Text reports & open in browser|"
	@echo "|  make regress_gui| View merged coverage in Questa Classic GUI               |"
	@echo "|  make regress_vis| View merged coverage in Siemens Visualizer               |"
	@echo "|  make del        | Remove all generated build artifacts (preserves wave.do) |"
	@echo "+==================+==========================================================+"
	@echo "|  Command-Line Inline Switches & Runtime Knobs:                              |"
	@echo "|    make sim TEST=<testname>         Select test (default=axi_base_test)     |"
	@echo "|    make sim SEED=<val|random>       Simulation random seed (default=100)    |"
	@echo "|    make sim VERBOSITY=<lvl>         UVM_NONE|LOW|MEDIUM|HIGH|FULL|DEBUG     |"
	@echo "|    make sim UVM_TIMEOUT=<ps>        Timeout in 1ps precision (default=1ms)  |"
	@echo "|    make sim UVM_MAX_QUIT=<n>        Max UVM errors before quit (default=10) |"
	@echo "|    make sim AXI_VERSION=<AXI3|AXI4> Dynamic protocol switch (default=AXI4)  |"
	@echo "|    make sim NUM_AGENTS=<1..4>       Instantiate active/passive agents       |"
	@echo "|    make sim CLK_PERIOD_NS=<val>     Dynamic runtime clock period (e.g. 1500)|"
	@echo "|    make sim CLK_HALF_PERIOD_NS=<v>  Dynamic runtime clock half-period (ns)  |"
	@echo "|    make sim CLK_FREQ_MHZ=<val>      Dynamic runtime clock frequency (MHz)   |"
	@echo "|    make sim RESET_CYCLES=<N>        Initial reset hold cycles (default=2)   |"
	@echo "|    make sim DRAIN_CYCLES=<N>        Post-test drain wait cycles             |"
	@echo "|    make gui WAVE_MODE=<mode>        Waveform interface mode (default=master)|"
	@echo "|                                     - 'master': Lane 0 Master channels      |"
	@echo "|                                     - 'slave' : Lane 0 Slave channels       |"
	@echo "|                                     - 'both'  : Lane 0 Master+Slave channels|"
	@echo "|                                     - 'all'   : All lanes & both interfaces |"
	@echo "+==================+==========================================================+"
	@echo "|  Example Invocations:                                                       |"
	@echo "|    make comp && make sim                                                    |"
	@echo "|    make sim TEST=axi_base_test AXI_VERSION=AXI3 NUM_AGENTS=2                |"
	@echo "|    make gui TEST=axi_direct_reactive_test WAVE_MODE=both                     |"
	@echo "|    make gui TEST=axi_sanity_test WAVE_MODE=master                           |"
	@echo "|    make sim_vis TEST=axi_base_test && make vis                              |"
	@echo "+-----------------------------------------------------------------------------+"
	@echo ""
