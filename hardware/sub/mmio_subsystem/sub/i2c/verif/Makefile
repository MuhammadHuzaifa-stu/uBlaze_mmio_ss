# ============================================================
# Vivado XSIM Verification Makefile (i2c_core)
# Supports: sv_legacy | sv_layered | uvm (UVM 1.2)
#
# Examples:
#   make                                  # Compile + elab + sim (sv_legacy)
#   make TB=sv_layered TOP_MODULE=tb_top  # Run layered SV testbench
#   make TB=uvm TOP_MODULE=tb_top UVM_TESTNAME=i2c_smoke_test
#   make wave                             # Open saved .wdb in Vivado GUI
#   make gui                              # Interactive XSIM GUI session
#   make report                           # Generate xcrg functional coverage report
# ============================================================

SHELL := /bin/bash

# ------------------------------------------------------------
# Tool environment
VIVADO_ENV ?= source ~/.xilinx_env

# ------------------------------------------------------------
# Testbench selection & parameters
TB         ?= sv_legacy
TOP_MODULE ?= tb_i2c_core
SNAP       ?= $(TOP_MODULE)_sim
SEED       ?= 1
WAVES      ?= 1
COV_NAME   ?= $(TB)_$(SEED)
TIMESCALE  ?= 1ns/1ps
PLUSARGS   ?=

# Auto-enable UVM 1.2 when TB=uvm (can also override USE_UVM=1)
ifeq ($(TB),uvm)
USE_UVM ?= 1
else
USE_UVM ?= 0
endif

UVM_TESTNAME  ?=
UVM_VERBOSITY ?= UVM_MEDIUM

# ------------------------------------------------------------
# Paths
TB_DIR    := $(CURDIR)/$(TB)
FLIST     := $(TB_DIR)/flist_tb.f
BUILD_DIR := $(CURDIR)/build/$(TB)
RES_FLIST := $(BUILD_DIR)/flist_resolved.f
WAVE_TCL  := $(BUILD_DIR)/run_waves.tcl
WDB_FILE  := $(BUILD_DIR)/$(SNAP).wdb
COV_DIR   := $(BUILD_DIR)/cov_db
COV_RPT   := $(BUILD_DIR)/coverage_report

# ------------------------------------------------------------
# Vivado XSIM flags
XVLOG_FLAGS := --sv --relax -d XSIM -i $(CURDIR)/common -i $(TB_DIR)
XELAB_FLAGS := --debug typical --relax --timescale $(TIMESCALE)
XSIM_FLAGS  := --sv_seed $(SEED) --cov_db_dir $(COV_DIR) --cov_db_name $(COV_NAME)

ifeq ($(USE_UVM),1)
XVLOG_FLAGS += -L uvm --uvm_version 1.2
XELAB_FLAGS += -L uvm --uvm_version 1.2
XSIM_FLAGS  += --testplusarg UVM_NO_RELNOTES
ifneq ($(UVM_TESTNAME),)
XSIM_FLAGS  += --testplusarg UVM_TESTNAME=$(UVM_TESTNAME)
endif
ifneq ($(UVM_VERBOSITY),)
XSIM_FLAGS  += --testplusarg UVM_VERBOSITY=$(UVM_VERBOSITY)
endif
endif

# Convert space-separated PLUSARGS (e.g. PLUSARGS="FOO=1 BAR") into --testplusarg
XSIM_FLAGS += $(foreach arg,$(PLUSARGS),--testplusarg $(arg))

# ------------------------------------------------------------
# Targets
.PHONY: all compile elab sim gui wave report clean cleanall help

all: compile elab sim

$(BUILD_DIR):
	@mkdir -p $(BUILD_DIR)

# Resolve relative paths in $(TB)/flist_tb.f into $(BUILD_DIR)/flist_resolved.f
# so xvlog/xelab/xsim run cleanly inside $(BUILD_DIR) without polluting verif/.
$(RES_FLIST): $(FLIST) | $(BUILD_DIR)
	@test -f "$(FLIST)" || { echo "ERROR: Missing flist: $(FLIST)"; exit 1; }
	@rm -f "$@"
	@while IFS= read -r raw || [ -n "$$raw" ]; do \
		line=$$(printf '%s' "$$raw" | sed 's|//.*||; s|#.*||; s/^[[:space:]]*//; s/[[:space:]]*$$//'); \
		[ -z "$$line" ] && continue; \
		case "$$line" in \
			-i\ *|--include\ *) \
				flag=$${line%% *}; \
				arg=$$(printf '%s' "$${line#* }" | sed 's/^[[:space:]]*//'); \
				case "$$arg" in \
					/*) printf '%s %s\n' "$$flag" "$$arg" >> "$@" ;; \
					*)  printf '%s %s\n' "$$flag" "$$(realpath -m "$(TB_DIR)/$$arg")" >> "$@" ;; \
				esac ;; \
			-*) \
				printf '%s\n' "$$line" >> "$@" ;; \
			/*) \
				printf '%s\n' "$$line" >> "$@" ;; \
			*) \
				printf '%s\n' "$$(realpath -m "$(TB_DIR)/$$line")" >> "$@" ;; \
		esac; \
	done < "$(FLIST)"

compile: $(RES_FLIST)
	@echo "=== [$(TB)] xvlog compile ==="
	@cd $(BUILD_DIR) && $(VIVADO_ENV) && xvlog $(XVLOG_FLAGS) -f $(RES_FLIST) --log xvlog.log

elab: compile
	@echo "=== [$(TB)] xelab elaborate ($(TOP_MODULE)) ==="
	@cd $(BUILD_DIR) && $(VIVADO_ENV) && xelab $(XELAB_FLAGS) work.$(TOP_MODULE) -s $(SNAP) --log xelab.log

sim: elab
	@echo "=== [$(TB)] xsim simulate (SEED=$(SEED), WAVES=$(WAVES)) ==="
	@if [ "$(WAVES)" = "1" ]; then \
		printf 'log_wave -recursive *\nrun all\nquit\n' > $(WAVE_TCL); \
		cd $(BUILD_DIR) && $(VIVADO_ENV) && xsim $(SNAP) $(XSIM_FLAGS) --wdb $(WDB_FILE) -t $(WAVE_TCL) --log xsim.log; \
	else \
		cd $(BUILD_DIR) && $(VIVADO_ENV) && xsim $(SNAP) $(XSIM_FLAGS) -R --log xsim.log; \
	fi

gui: elab
	@echo "=== [$(TB)] Launching XSIM GUI ==="
	@cd $(BUILD_DIR) && $(VIVADO_ENV) && xsim $(SNAP) $(XSIM_FLAGS) --gui --log xsim_gui.log &

wave:
	@test -f "$(WDB_FILE)" || { echo "ERROR: Waveform file not found: $(WDB_FILE). Run 'make WAVES=1' first."; exit 1; }
	@cd $(BUILD_DIR) && $(VIVADO_ENV) && xsim --gui $(WDB_FILE) &

report:
	@test -d "$(COV_DIR)/xsim.covdb" || { echo "ERROR: Coverage DB not found in $(COV_DIR)/xsim.covdb. Run 'make sim' first."; exit 1; }
	@echo "=== [$(TB)] xcrg functional coverage report ==="
	@cd $(BUILD_DIR) && $(VIVADO_ENV) && xcrg -dir $(COV_DIR)/xsim.covdb -report_dir $(COV_RPT) -report_format all -log xcrg.log
	@echo "HTML report: $(COV_RPT)/dashboard.html"

clean:
	rm -rf $(BUILD_DIR)

cleanall:
	rm -rf $(CURDIR)/build

help:
	@echo "Usage: make [target] [TB=sv_legacy|sv_layered|uvm] [TOP_MODULE=...] [SEED=1] [WAVES=1|0]"
	@echo ""
	@echo "Targets:"
	@echo "  all      - compile, elaborate, and run simulation (default)"
	@echo "  compile  - run xvlog on \$$(TB)/flist_tb.f"
	@echo "  elab     - run xelab to build snapshot"
	@echo "  sim      - run xsim (dumps .wdb when WAVES=1)"
	@echo "  gui      - launch interactive XSIM GUI"
	@echo "  wave     - open saved .wdb waveform in Vivado GUI"
	@echo "  report   - generate xcrg HTML + text functional coverage report"
	@echo "  clean    - remove build/\$$(TB)"
	@echo "  cleanall - remove all build/ outputs"
	@echo ""
	@echo "UVM options (auto-enabled when TB=uvm, or pass USE_UVM=1):"
	@echo "  UVM_TESTNAME=<name>   UVM_VERBOSITY=UVM_LOW|UVM_MEDIUM|UVM_HIGH"
