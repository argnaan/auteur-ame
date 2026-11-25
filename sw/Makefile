# Copyright 2026 ETH Zurich and University of Bologna.
# Solderpad Hardware License, Version 0.51, see LICENSE for details.
# SPDX-License-Identifier: SHL-0.51

# Author: Andrea Argnani

# Toolchain
LLVM_BIN ?=
GCC_BIN ?= 
PYTHON ?= python3

CC       := $(LLVM_BIN)/clang
AS       := $(LLVM_BIN)/clang
LD       := $(GCC_BIN)/riscv64-unknown-elf-gcc
OBJCOPY  := $(GCC_BIN)/riscv64-unknown-elf-objcopy
OBJDUMP  := $(LLVM_BIN)/llvm-objdump

# Archietecture, ABI and target
ARCH     ?= rv32imfc_ztt
ABI      ?= ilp32f
TARGET   := riscv32-unknown-elf

