# Copyright 2026 ETH Zurich and University of Bologna.
# Solderpad Hardware License, Version 0.51, see LICENSE for details.
# SPDX-License-Identifier: SHL-0.51

# Author: Andrea Argnani

# Test parameters
IN_FMT   ?= nvfp4 # options: nvfp4, mxfp4, mxfp8_e4m3, mxfp8_e5m2,\
							 fp4, fp8_e4m3, fp8_e5m2, fp16, bf16
M        ?= 16
N        ?= 16
K        ?= 64
SEED     ?= 42

# Toolchain
LLVM_DIR ?= <insert-path-to-llvm-dir>
GCC_DIR  ?= <insert-path-to-gcc-dir>
PYTHON   ?= python3

LLVM_BIN 	= $(LLVM_DIR)/bin
GCC_BIN		= $(GCC_DIR)/bin

CC       := $(LLVM_BIN)/clang
AS       := $(LLVM_BIN)/clang
LD       := $(GCC_BIN)/riscv64-unknown-elf-gcc
OBJCOPY  := $(GCC_BIN)/riscv64-unknown-elf-objcopy
OBJDUMP  := $(LLVM_BIN)/llvm-objdump

# Architecture, ABI and target
ARCH_CC  ?= rv32imc_ztt
ARCH_LD	 ?= rv32imc		# standard gcc linker does not support ztt
ABI      ?= ilp32
TARGET   := riscv32-unknown-elf

# Files & directories
BUILD      := build
ELF        := $(BUILD)/test.elf
DUMP       := $(BUILD)/test.dump
STIM_INSTR := $(BUILD)/stim_instr.txt 
STIM_DATA  := $(BUILD)/stim_data.txt

# Ztt profile: u: Unit Datatype Size, m: Nr M register, a: Nr Acc register
ZTT_PROFILE ?= clang-runtime-u16-m16-a16

# Flags
OPT      ?= -O3
CFLAGS   := --target=$(TARGET) -march=$(ARCH_CC) -mztt-profile=$(ZTT_PROFILE) $(OPT) -mabi=$(ABI) -mno-relax \
			 -g -Wall -isystem $(GCC_DIR)/riscv64-unknown-elf/include -Iinclude -Itest
ASFLAGS  := --target=$(TARGET) -march=$(ARCH_CC) -mabi=$(ABI) -mno-relax -g
LDFLAGS  := -march=$(ARCH_LD) -mabi=$(ABI) -mno-relax -nostartfiles -nostdlib -Tbsp/link.ld -lgcc

.PHONY: all clean

all: $(STIM_INSTR) $(STIM_DATA) $(DUMP)

test/matrix_data.h: test/gen_matrix_data.py
	$(PYTHON) $< --in_fmt $(IN_FMT) --M $(M) --N $(N) --K $(K) --seed $(SEED) --out_file $@

$(BUILD)/main.o: test/main.c test/matrix_data.h
	@mkdir -p $(BUILD)
	$(CC) $(CFLAGS) -c $< -o $@

$(BUILD)/crt0.o: bsp/crt0.S
	@mkdir -p $(BUILD)
	$(AS) $(ASFLAGS) -c $< -o $@

$(ELF): $(BUILD)/main.o $(BUILD)/crt0.o bsp/link.ld
	$(LD) $(BUILD)/main.o $(BUILD)/crt0.o $(LDFLAGS) -o $@

$(DUMP): $(ELF)
	$(OBJDUMP) -d -S $< > $@

$(STIM_INSTR) $(STIM_DATA): $(ELF) scripts/parse_s19.py scripts/s19tomem.py
	$(OBJCOPY) --srec-len 1 --output-target=srec $< $(BUILD)/test.s19
	$(PYTHON) scripts/parse_s19.py < $(BUILD)/test.s19 > $(BUILD)/test.txt
	$(PYTHON) scripts/s19tomem.py $(BUILD)/test.txt $(STIM_INSTR) $(STIM_DATA)

clean:
	rm -rf $(BUILD) test/matrix_data.h