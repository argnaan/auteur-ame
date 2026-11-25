# Copyright 2026 ETH Zurich and University of Bologna.
# Solderpad Hardware License, Version 0.51, see LICENSE for details.
# SPDX-License-Identifier: SHL-0.51

# Author: Andrea Argnani

BENDER ?= bender

VSIM_DIR ?= sim/vsim

compile_rtl:
	$(BENDER) script vsim -t rtl --vlog-arg="-suppress 13314"> $(VSIM_DIR)/compile_rtl.tcl
	cd $(VSIM_DIR) && vsim -c -do "source compile_rtl.tcl; quit"

clean_rtl:
	rm -rf $(VSIM_DIR)/*