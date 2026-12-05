// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License; Version 0.51; see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani 

package auteur_ame_pkg;
  import auteur_dtypes::NrElementTypes;
  import auteur_dtypes::NrScaleTypes;
  import auteur_dtypes::NrOutTypes;

  parameter int unsigned AME_N = 4;
  parameter int unsigned AME_UDSZ = 16; 

  parameter int unsigned NrMRegs = 16;
  parameter int unsigned NrAccRegs = 16;

  parameter int unsigned AddrWidth = 32;

  localparam int unsigned NrMRegsWidth = $clog2(NrMRegs);
  localparam int unsigned NrAccRegsWidth = $clog2(NrAccRegs);

  localparam int unsigned NrBeats = 2; // FIXED, Do not change

  // All this parameters to calculate the Width of the memory interfaces
  localparam int unsigned NrIn = AME_N * AME_UDSZ / auteur_dtypes::BaseElementWidth; // 16 elements
  localparam int unsigned RowDataWidth = AME_N * AME_UDSZ;                          // 64 bit
  localparam int unsigned RowScaleWidth = NrIn / auteur_dtypes::BlockSize  * auteur_dtypes::ScaleWidth; // 8 bit
  localparam int unsigned WideWordWidth = RowDataWidth + RowScaleWidth;             
  localparam int unsigned WideWordWidthAcc = RowDataWidth;
  localparam int unsigned MRegDataWidth = AME_N * RowDataWidth;       // 256 bit
  localparam int unsigned MRegScaleWidth = AME_N * RowScaleWidth;     // 32 bit
  localparam int unsigned MRegWidth = MRegDataWidth + MRegScaleWidth; // 288 bit
  parameter int unsigned MemRDataWidth = ((MRegWidth / NrBeats + 31 ) / 32) * 32;  // 160  bit
  parameter int unsigned MemWDataWidth = MRegDataWidth / NrBeats;           // 128  bit

  typedef struct packed {
    logic                                              is_block_scaled;
    logic [cf_math_pkg::idx_width(NrElementTypes)-1:0] in_fmt;
    logic [cf_math_pkg::idx_width(NrScaleTypes)-1:0]   scale_fmt;
    logic [cf_math_pkg::idx_width(NrOutTypes)-1:0]     out_fmt;
  } fmt_cfg_t;

  typedef struct packed {
      fmt_cfg_t fmt_cfg;
      logic [NrMRegsWidth-1:0] x_sel;
      logic [NrMRegsWidth-1:0] w_sel;
      logic [NrAccRegsWidth-1:0] yz_sel;
  } mmul_ctrl_t;

  typedef struct packed {
      logic is_mov_m_a;
      logic is_mov_a_m;
      logic is_zero_m;
      logic is_zero_acc;
      logic [NrMRegsWidth-1:0] mat_sel;
      logic [NrAccRegsWidth-1:0] acc_sel;
  } move_ctrl_t;

  typedef struct packed {
      logic load_or_store;    // 0 = load; 1 = store
      logic [NrMRegsWidth-1:0] mat_sel;
      logic [AddrWidth-1:0] addr;
  } lsu_ctrl_t;

  typedef struct packed {
      logic                    m_rs0_en;
      logic [NrMRegsWidth-1:0] m_rs0_sel;
      logic                    m_rs1_en;
      logic [NrMRegsWidth-1:0] m_rs1_sel;

      logic                    m_rd_en;
      logic [NrMRegsWidth-1:0] m_rd_sel;

      logic                       acc_rs_en;
      logic [NrAccRegsWidth-1:0]  acc_rs_sel;
      logic                       acc_rd_en;
      logic [NrAccRegsWidth-1:0]  acc_rd_sel;
  } reg_use_t;


  // Decoder enum
  typedef enum logic [3:0] {
    OP_NOP,
    OP_ASETTYP,
    OP_MSETTYP,
    OP_MZERO_2D_ACC,
    OP_MZERO_2D_M,
    OP_MLS_1R,
    OP_MSS_1R,
    OP_MMOV_A_M,
    OP_MMOV_M_A,
    OP_MMULBTACC_2D,
    OP_CSRR,
    OP_CSRW
  } operation_t;

  typedef enum logic [1:0] {
    QUEUE_NONE,
    QUEUE_MMUL,
    QUEUE_MOVE,
    QUEUE_LSU
  } queue_dest_t;

  // datatype enum
  // the orderd must match the order of auteur/cfg/auteur_dtypes.sv
  typedef enum logic [$clog2(NrElementTypes)-1:0] {
    IN_FP4 = 0,
    IN_FP8_E4M3 = 1,
    IN_FP8_E5M2 = 2,
    IN_BF16 = 3,
    IN_FP16 = 4
  } input_formats_t;

  typedef enum logic [$clog2(NrScaleTypes)-1:0] {
    SCALE_E8M0 = 0,
    SCALE_E4M3 = 1
  } scale_formats_t;

  typedef enum logic [$clog2(NrOutTypes)-1:0] {
    OUT_FP32 = 0
  } output_formats_t;

endpackage