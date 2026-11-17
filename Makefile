VSIM_DIR ?= sim/vsim

compile_rtl:
	bender script vsim -t rtl --vlog-arg="-suppress 13314"> $(VSIM_DIR)/compile_rtl.tcl
	cd $(VSIM_DIR) && vsim -c -do "source compile_rtl.tcl; quit"

clean_rtl:
	rm -rf $(VSIM_DIR)/*