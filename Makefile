# ============================================================
# Summary:
# - Configures Xilinx tool environment paths, project folders,
#   and the selected software entry point (SW_MAIN).
# - Tracks hardware source/script files and software source
#   files to rebuild only outdated or missing outputs.
# - Runs Vivado synthesis, implementation, and bitstream
#   generation (producing .bit, .mmi, and system.xsa), with
#   recovery checks if .xsa or .mmi is missing.
# - Builds the Vitis C++ software ELF via scripts/build_sw.tcl
#   whenever hardware export, software sources, or SW_MAIN
#   changes.
# - Merges the ELF into the bitstream using updatemem to build
#   download.bit, and programs the FPGA via scripts/program.tcl.
# - Provides targets for the Vivado GUI, reports, clean, and
#   distclean.
# ============================================================

SHELL := /bin/bash

# ------------------------------------------------------------
# Tool environment
VIVADO_ENV ?= source ~/.xilinx_env
VIVADO = $(VIVADO_ENV) && vivado -mode batch -notrace

# ------------------------------------------------------------
# Project configuration
PRJ  := uBlaze/ublaze_mcs
RUNS := $(PRJ)/ublaze_mcs.runs
TOP  := mcs_top_vanilla

WS  := vitis_ws
APP := mmio_ss_test

# Select the application to build
SW_MAIN ?= main_vanilla_test.cpp

# ------------------------------------------------------------
# Hardware source files
# Hardware directory is scanned but never modified by this Makefile.
HW_SRCS := $(shell find hardware -type d \( -name deprecated -o -name verif \) -prune -o \
                -type f \( -name '*.sv' -o -name '*.v' -o -name '*.txt' \
                           -o -name '*.f' -o -name '*.xdc' \) -print) \
           scripts/build_hw.tcl scripts/flist.tcl

SYNTH_DCP := $(RUNS)/synth_1/$(TOP).dcp
IMPL_DCP  := $(RUNS)/impl_1/$(TOP)_routed.dcp

BIT := build/$(TOP).bit
MMI := build/$(TOP).mmi
XSA := build/system.xsa

# ------------------------------------------------------------
# Software source files
SW_SRCS := $(shell find software -type f \( \
                -name '*.c' -o -name '*.cpp' -o \
                -name '*.h' -o -name '*.hpp' -o -name '*.S' \))

ELF    := $(WS)/$(APP)/Debug/$(APP).elf
DL_BIT := build/download.bit

# Track the selected application so changing SW_MAIN triggers a rebuild.
SW_CONFIG := build/.sw_main_$(notdir $(SW_MAIN))

# ------------------------------------------------------------
# Main targets
.PHONY: all hw synthesis implementation bitstream software download \
        program gui reports clean distclean

all hw: bitstream

synthesis:      $(SYNTH_DCP)
implementation: $(IMPL_DCP)
bitstream:      $(BIT) $(XSA)
software:       $(ELF)
download:       $(DL_BIT)

# ------------------------------------------------------------
# Vivado hardware build
define vivado_run
	@mkdir -p build
	@$(VIVADO) -log build/vivado_$(1).log -jou build/vivado_$(1).jou \
	    -source scripts/build_hw.tcl -tclargs $(1)
endef

$(SYNTH_DCP): $(HW_SRCS)
	$(call vivado_run,synth)

$(IMPL_DCP): $(SYNTH_DCP)
	$(call vivado_run,impl)

# One Vivado run generates the bitstream, MMI and XSA.
$(BIT): $(HW_SRCS)
	$(call vivado_run,bitstream)

# Recover if an expected Vivado output is missing.
$(XSA): $(BIT)
	@test -f $@ || { \
	    rm -f $(BIT); \
	    $(MAKE) --no-print-directory $(BIT); \
	    test -f $@; \
	}

$(MMI): $(BIT)
	@test -f $@ || { \
	    rm -f $(BIT); \
	    $(MAKE) --no-print-directory $(BIT); \
	    test -f $@; \
	}

# ------------------------------------------------------------
# Vitis software build
$(SW_CONFIG):
	@mkdir -p build
	@rm -f build/.sw_main_*
	@touch $@

$(ELF): $(XSA) $(SW_SRCS) scripts/build_sw.tcl $(SW_CONFIG)
	@rm -rf $(WS)
	@mkdir -p build
	@set -o pipefail; $(VIVADO_ENV) && \
	    SW_MAIN="$(SW_MAIN)" xsct scripts/build_sw.tcl \
	    2>&1 | tee build/vitis_sw.log

# ------------------------------------------------------------
# Merge ELF into the bitstream
$(DL_BIT): $(BIT) $(ELF) $(MMI)
	@PROC=$$(grep -o 'InstPath="[^"]*"' $(MMI) | head -1 | cut -d'"' -f2); \
	 echo "Processor instance: $$PROC"; \
	 $(VIVADO_ENV) && updatemem -meminfo $(MMI) -data $(ELF) \
	     -bit $(BIT) -proc $$PROC -out $@ -force

# ------------------------------------------------------------
# Program FPGA over JTAG
program: $(DL_BIT)
	@$(VIVADO_ENV) && vivado -mode batch -notrace \
	    -log build/program.log -jou build/program.jou \
	    -source scripts/program.tcl -tclargs $(DL_BIT)

# ------------------------------------------------------------
# Vivado GUI
gui:
	@$(VIVADO_ENV) && vivado -mode gui $(PRJ)/ublaze_mcs.xpr &

# ------------------------------------------------------------
# Reports
reports: $(IMPL_DCP)
	@$(VIVADO) -log build/vivado_reports.log -jou build/vivado_reports.jou \
	    -source scripts/report.tcl

# ------------------------------------------------------------
# Cleanup
clean:
	rm -rf build $(WS) .Xil *.log *.jou

# Also remove generated Vivado run/cache output.
distclean: clean
	rm -rf $(RUNS) $(PRJ)/ublaze_mcs.cache \
	       $(PRJ)/ublaze_mcs.ip_user_files \
	       $(PRJ)/ublaze_mcs.hw $(PRJ)/ublaze_mcs.sim
