# Copyright 2026 ETH Zurich and University of Bologna.
# Solderpad Hardware License, Version 0.51, see LICENSE for details.
# SPDX-License-Identifier: SHL-0.51

# Author: Andrea Argnani

BENDER   ?= bender
VSIM     ?= vsim
VSIM_DIR ?= sim/vsim
SW_DIR   ?= sw

# Bender script options
AUTEUR_TARGET     ?= -t 4_2_1
AUTEUR_AME_TARGET ?= -t test_auteur_ame
CV32E40PX_TARGET  ?= -t rtl

BENDER_TARGET ?= $(AUTEUR_TARGET) $(AUTEUR_AME_TARGET) $(CV32E40PX_TARGET)

# Simulation options
TB_TOP     ?= auteur_ame_tb_wrap
STIM_INSTR ?= $(abspath $(SW_DIR)/build/stim_instr.txt)
STIM_DATA  ?= $(abspath $(SW_DIR)/build/stim_data.txt)
GUI        ?= 0

# vlog args (warning 13314: port as var instead of wire)
VLOG_ARGS  ?= -timescale "1ns/1ps" -suppress 13314
# suppress 7061: Variable 'memory' driven in multiples always_ff block in tb_dummy_memory
VOPT_ARGS ?= +acc -suppress 7061

ifeq ($(GUI),1)
	VSIM_FLAGS := -gui -voptargs="+acc+/auteur_ame_tb_wrap/i_auteur_ame_tb/i_dut/i_auteur_ame."
	ifneq ($(wildcard $(VSIM_DIR)/wave.do),)
		VSIM_DO    := -do "do wave.do; run -all"
	else
		VSIM_DO    := -do "run -all"
	endif	
else
	VSIM_FLAGS := -c
	VSIM_DO    := -do "run -all; quit -f"
endif

.PHONY: all sw compile_rtl sim clean_sw clean_rtl clean

all: sw compile_rtl sim

sw:
	$(MAKE) -C $(SW_DIR)

compile_rtl:
	@mkdir -p $(VSIM_DIR)
	$(BENDER) script vsim $(BENDER_TARGET) --vlog-arg="$(VLOG_ARGS)" > $(VSIM_DIR)/compile_rtl.tcl
	cd $(VSIM_DIR) && $(VSIM) -c -do "source compile_rtl.tcl; quit"

sim:
	cd $(VSIM_DIR) && $(VSIM) $(VSIM_FLAGS) \
		+STIM_INSTR=$(STIM_INSTR) +STIM_DATA=$(STIM_DATA) \
		$(TB_TOP) $(VSIM_DO)

clean_sw:
	$(MAKE) -C $(SW_DIR) clean

clean_rtl:
	rm -rf $(VSIM_DIR)

clean: clean_sw clean_rtl