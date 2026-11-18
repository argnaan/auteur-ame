// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License; Version 0.51; see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Belano

// Edit: Andrea Argnani 

package auteur_ame_pkg;

  // AME parameters
  parameter int unsigned    NrRows = 4;       // AME_N
  parameter int unsigned    NrCols = NrRows;  // AME_N
  parameter int unsigned    NrIn   = 16;      // AME_N * max_pack_factor = NrCols * MaxInWidth
  parameter int unsigned    BlockSize = 16;   // min block size
  parameter int unsigned    NrMRegs = 16;     // AME_NUM_M_REGS
  parameter int unsigned    NrAccRegs = 8;    // AME_NUM_ACC_REGS

  parameter int unsigned    MaxInWidth  = NrIn / NrCols;      // max_pack_factor
  parameter int unsigned    NrMaxJoins  = $clog2(MaxInWidth); 

  // Format parameters
  parameter int unsigned    BaseInFmtWidth = 4;   // min datatype size (AME_UNIT_DATATYPE_SIZE/max_pack_factor)
  parameter int unsigned    ScaleFmtWidth = 8;    // scale datatype size
  parameter int unsigned    OutFmtWidth = 16;     // AME_MAX_DATATYPE_SIZE  TODO: enable fp32 accumulation
  parameter int unsigned    NrInFormats = 8;
  parameter int unsigned    NrScaleFormats = 2;
  parameter int unsigned    NrOutFormats = 2;
  
  // Super fmt parameters
  parameter int unsigned    InSuperFmtManBits = 2;
  parameter int unsigned    InSuperFmtExpBits = 3;
  parameter int unsigned    OutSuperFmtManBits = 23;
  parameter int unsigned    OutSuperFmtExpBits = 8;
  parameter int unsigned    ScaleSuperFmtManBits = 3;
  parameter int unsigned    ScaleSuperFmtExpBits = 8;

  
  // Other parameters 

  // Indicates that the input mantissae include the explicit leading 1 (i.e., they are unnormalized).
  // This is useful when combining two narrow formats whose combined explicit mantissa bits are insufficient to fill the mantissa of a wider target format.
  // As an example, expanding two E2M1 inputs into one E4M3 format requires these explicit leading 1s to fill the target mantissa.
  parameter bit             InManUnnorm = 1;
  parameter int unsigned    AccRoundBits = 1;
  parameter int unsigned    YDelay = 0;
  parameter int unsigned    ScalesDelay = 0;
  // Specifies whether FIFOs should be used to synchronize the various branches.
  // Only use this option if the number of pipeline stages is very high and the paths are significantly unbalanced.
  parameter bit             SyncWithFifos = 0;


  // format map tables
  parameter int unsigned    InPackWidth    = MaxInWidth * (1 + InSuperFmtExpBits + InSuperFmtManBits + InManUnnorm);
  parameter int unsigned    ScalePackWidth = (1 + ScaleSuperFmtExpBits + ScaleSuperFmtManBits);
  parameter int unsigned    OutPackWidth   = (1 + OutSuperFmtExpBits + OutSuperFmtManBits);

  parameter logic [InPackWidth-1:0][NrInFormats-1:0][31:0]       InFormatMapTable    = '{default: '0};
  parameter logic [ScalePackWidth-1:0][NrScaleFormats-1:0][31:0] ScaleFormatMapTable = '{default: '0};
  parameter logic [OutPackWidth-1:0][NrOutFormats-1:0][31:0]     OutFormatMapTable   = '{default: '0};


  // derived parameters
  parameter int unsigned    NrMRegsWidth = $clog2(NrMRegs);
  parameter int unsigned    NrAccRegsWidth = $clog2(NrAccRegs);
  parameter int unsigned    NrBlocks = NrIn / BlockSize;
  parameter int unsigned    WideWordWidth = NrIn * BaseInFmtWidth + NrBlocks * ScaleFmtWidth;  

  // CONTROL STRUCTS
  typedef struct packed {
      logic is_block_scaled;
      logic [$clog2(NrInFormats)-1:0]    in_fmt;
      logic [$clog2(NrScaleFormats)-1:0] scale_fmt;
      logic [$clog2(NrOutFormats)-1:0]   out_fmt;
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
      logic [31:0] addr;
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
  typedef enum logic [$clog2(NrInFormats)-1:0] {
    IN_INT4,
    IN_INT8,
    IN_INT16,
    IN_FP4,
    IN_FP8_E4M3,
    IN_FP8_E5M2,
    IN_FP16,
    IN_BF16
  } input_formats_t;

  typedef enum logic [$clog2(NrScaleFormats)-1:0] {
    SCALE_E8M0,
    SCALE_E4M3
  } scale_formats_t;

  typedef enum logic [$clog2(NrOutFormats)-1:0] {
    OUT_FP16,
    OUT_BF16
    // OUT_FP32
  } output_formats_t;

  // FLOATING-POINT ENCODING
  typedef struct packed {
    logic is_denormal;
    logic is_zero;
    logic is_infinity;
    logic is_nan;
  } fp_flags_t;

  typedef struct {
    bit          is_signed;
    int unsigned mantissa_bits;
    int unsigned exponent_bits;
    bit          has_infinity;
    bit          has_nan;
    int unsigned required_joins;
  } fp_encoding_t;
  
  parameter fp_encoding_t   InFpEncoding [NrInFormats-1:0] = '{default: '0};
  parameter fp_encoding_t   ScaleFpEncoding [NrScaleFormats-1:0] = '{default: '0};
  parameter fp_encoding_t   OutFpEncoding [NrOutFormats-1:0] = '{default: '0};


  // DOTP PIPELINE CONFIG STRUCTS
  typedef struct packed {
    struct packed {
      struct packed {
        logic [31:0] inputs;
        logic [31:0] input_products;
        logic [31:0] scale_input_products;
      } mantissa_path;

      struct packed {
        logic [31:0] inputs;
        logic [31:0] input_products;
        logic [31:0] maximum_exponent;
        logic [31:0] final_shifts;
      } exponent_path;
    } input_path;

    struct packed {
      struct packed {
        logic [31:0] inputs;
        logic [31:0] scale_product;
      } mantissa_path;

      struct packed {
        logic [31:0] inputs;
        logic [31:0] scale_product;
      } exponent_path;
    } scale_path;

    logic [31:0] accumulation;
    logic [31:0] normalization;
  } dotp_pipe_cfg_t;

  parameter dotp_pipe_cfg_t PipeCfg = '{default: '0};

  // FUNCTIONS
  function automatic int unsigned get_input_mant_delay(input dotp_pipe_cfg_t cfg);
    int unsigned delay = 0;

    delay += cfg.input_path.mantissa_path.inputs;
    delay += cfg.input_path.mantissa_path.input_products;
    delay += cfg.input_path.mantissa_path.scale_input_products;

    return delay;
  endfunction

  function automatic int unsigned get_input_exp_delay(input dotp_pipe_cfg_t cfg);
    int unsigned delay = 0;

    delay += cfg.input_path.exponent_path.inputs;
    delay += cfg.input_path.exponent_path.input_products;
    delay += cfg.input_path.exponent_path.maximum_exponent;
    delay += cfg.input_path.exponent_path.final_shifts;

    return delay;
  endfunction

  function automatic int unsigned get_max_exp_delay(input dotp_pipe_cfg_t cfg);
    int unsigned delay = 0;

    delay += get_exp_mant_input_margin(cfg);
    delay += cfg.input_path.exponent_path.inputs;
    delay += cfg.input_path.exponent_path.input_products;
    delay += cfg.input_path.exponent_path.maximum_exponent;

    return delay;
  endfunction

  function automatic int unsigned get_exp_overflow_delay(input dotp_pipe_cfg_t cfg);
    int unsigned delay = 0;

    delay += cfg.input_path.exponent_path.maximum_exponent;
    delay += cfg.input_path.exponent_path.final_shifts;
    delay += cfg.accumulation;

    return delay;
  endfunction

  function automatic int unsigned get_total_delay(input dotp_pipe_cfg_t cfg);
    int unsigned delay = 0;

    delay += get_input_mant_delay(cfg);
    delay += cfg.accumulation;
    delay += cfg.normalization;

    return delay;
  endfunction

  function automatic int unsigned get_mant_scales_inputs_margin(input dotp_pipe_cfg_t cfg);
    return cfg.input_path.mantissa_path.inputs + cfg.input_path.mantissa_path.input_products
         - cfg.scale_path.mantissa_path.inputs - cfg.scale_path.mantissa_path.scale_product;
  endfunction

  function automatic int unsigned get_exp_scales_inputs_margin(input dotp_pipe_cfg_t cfg);
    return get_exp_mant_input_margin(cfg) + cfg.input_path.exponent_path.inputs + cfg.input_path.exponent_path.input_products
         - cfg.scale_path.exponent_path.inputs - cfg.scale_path.exponent_path.scale_product;
  endfunction

  function automatic int unsigned get_exp_mant_input_margin(input dotp_pipe_cfg_t cfg);
    return get_input_mant_delay(cfg) - get_input_exp_delay(cfg);
  endfunction

  function automatic int unsigned get_input_flags_delay(input dotp_pipe_cfg_t cfg);
    int unsigned delay = 0;

    delay += get_total_delay(cfg);
    delay -= cfg.input_path.mantissa_path.inputs;
    delay -= cfg.accumulation;
    delay -= cfg.normalization;

    return delay;
  endfunction

  function automatic int unsigned get_scale_flags_delay(input dotp_pipe_cfg_t cfg);
    int unsigned delay = 0;

    delay += get_total_delay(cfg);
    delay -= get_mant_scales_inputs_margin(cfg);
    delay -= cfg.scale_path.mantissa_path.inputs;
    delay -= cfg.accumulation;
    delay -= cfg.normalization;

    return delay;
  endfunction

  function automatic int unsigned get_max_join_width(input int unsigned i, input int unsigned max_width);
    int unsigned res   = 1;
    int unsigned width = 2;

    while ((i+1) % width == 0 && width <= max_width) begin
      res   = res << 1;
      width = width << 1;
    end

    return res;
  endfunction
endpackage