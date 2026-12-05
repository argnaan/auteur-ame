# Copyright 2026 ETH Zurich and University of Bologna.
# Solderpad Hardware License, Version 0.51, see LICENSE for details.
# SPDX-License-Identifier: SHL-0.51

# Author: Andrea Argnani

BENDER ?= bender

VSIM_DIR ?= sim/vsim

# bender script options
AUTEUR_TARGET = --target 4_2_1
AUTEUR_AME_TARGET = 

# vlog args
VLOG_ARGS = -suppress 13314 # warning about considering a port as var instead of wire

compile_rtl:
	$(BENDER) script vsim $(AUTEUR_AME_TARGET) $(AUTEUR_TARGET) --vlog-arg="$(VLOG_ARGS)"> $(VSIM_DIR)/compile_rtl.tcl
	cd $(VSIM_DIR) && vsim -c -do "source compile_rtl.tcl; quit"

clean_rtl:
	rm -rf $(VSIM_DIR)/*