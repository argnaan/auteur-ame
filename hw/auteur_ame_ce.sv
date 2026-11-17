// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Belano

// Edited by: Andrea Argnani

`include "auteur_ame/timing.svh"

module auteur_ce
  import auteur_ame_pkg::*;
#(
    localparam int unsigned NrInMaxWidth = NrIn>>NrMaxJoins
)(
  input  logic                                                   clk_i,
  input  logic                                                   rst_ni,

  input  logic                                                   cfg_valid_i,
  input  fmt_cfg_t                                               cfg_i,

  input  logic                                                   in_valid_i,
  input  logic [NrInMaxWidth-1:0][BaseInFmtWidth*MaxInWidth-1:0] x_i,
  input  logic [NrInMaxWidth-1:0][BaseInFmtWidth*MaxInWidth-1:0] w_i,

  input  logic                                                   scale_valid_i,
  input  logic [NrBlocks-1:0][ScaleFmtWidth-1:0]                 x_scale_i,
  input  logic [NrBlocks-1:0][ScaleFmtWidth-1:0]                 w_scale_i,

  input  logic                                                   y_valid_i,
  input  logic [OutFmtWidth-1:0]                                 y_i,

  output logic                                                   z_valid_o,
  output logic [OutFmtWidth-1:0]                                 z_o
);
  localparam type in_super_fmt_t = struct packed {
    logic                                     sign;
    logic [InSuperFmtExpBits-1:0]             exponent;
    logic [InSuperFmtManBits+InManUnnorm-1:0] mantissa;
  };

  localparam type mx_scale_super_fmt_t = struct packed {
    logic                            sign;
    logic [ScaleSuperFmtExpBits-1:0] exponent;
    logic [ScaleSuperFmtManBits-1:0] mantissa;
  };

  localparam type out_super_fmt_t = struct packed {
    logic                          sign;
    logic [OutSuperFmtExpBits-1:0] exponent;
    logic [OutSuperFmtManBits-1:0] mantissa;
  };

  localparam type dotp_cfg_t = struct packed {
    logic [$clog2(NrMaxJoins):0] num_joins;
  };

  dotp_cfg_t dotp_cfg;

  in_super_fmt_t [NrInMaxWidth-1:0][MaxInWidth-1:0] x_dotp, w_dotp;
  mx_scale_super_fmt_t [NrBlocks-1:0]               x_scale_dotp, x_scale_packer, w_scale_dotp, w_scale_packer;
  out_super_fmt_t                                   y_dotp, z_dotp;

  fp_flags_t [NrInMaxWidth-1:0][MaxInWidth-1:0] x_flags, w_flags;
  fp_flags_t [NrBlocks-1:0]                     x_scale_flags_dotp, x_scale_flags_packer, w_scale_flags_dotp, w_scale_flags_packer;
  fp_flags_t                                    y_flags, z_flags;

  auteur_packer #(
    .NrIn (NrIn),
    .NrMaxJoins (NrMaxJoins),
    .BaseInFmtWidth (BaseInFmtWidth),
    .NrFormats (NrInFormats),
    .InFpEncoding (InFpEncoding),
    .OutFmtManBits (InSuperFmtManBits),
    .OutFmtExpBits (InSuperFmtExpBits),
    .OutManUnnorm (InManUnnorm),
    .FormatMapTable (InFormatMapTable)
  ) i_x_packer (
    .in_i (x_i),
    .in_fmt_i (cfg_i.in_fmt),
    .out_o (x_dotp),
    .flags_o (x_flags)
  );

  auteur_packer #(
    .NrIn (NrIn),
    .NrMaxJoins (NrMaxJoins),
    .BaseInFmtWidth (BaseInFmtWidth),
    .NrFormats (NrInFormats),
    .InFpEncoding (InFpEncoding),
    .OutFmtManBits (InSuperFmtManBits),
    .OutFmtExpBits (InSuperFmtExpBits),
    .OutManUnnorm (InManUnnorm),
    .FormatMapTable (InFormatMapTable)
  ) i_w_packer (
    .in_i (w_i),
    .in_fmt_i (cfg_i.in_fmt),
    .out_o (w_dotp),
    .flags_o (w_flags)
  );

  auteur_packer #(
    .NrIn (NrBlocks),
    .NrMaxJoins (0),
    .BaseInFmtWidth (ScaleFmtWidth),
    .NrFormats (NrScaleFormats),
    .InFpEncoding (ScaleFpEncoding),
    .OutFmtManBits (ScaleSuperFmtManBits),
    .OutFmtExpBits (ScaleSuperFmtExpBits),
    .OutManUnnorm (0),
    .FormatMapTable (ScaleFormatMapTable)
  ) i_x_scale_packer (
    .in_i (x_scale_i),
    .in_fmt_i (cfg_i.scale_fmt),
    .out_o (x_scale_packer),
    .flags_o (x_scale_flags_packer)
  );

  auteur_packer #(
    .NrIn (NrBlocks),
    .NrMaxJoins (0),
    .BaseInFmtWidth (ScaleFmtWidth),
    .NrFormats (NrScaleFormats),
    .InFpEncoding (ScaleFpEncoding),
    .OutFmtManBits (ScaleSuperFmtManBits),
    .OutFmtExpBits (ScaleSuperFmtExpBits),
    .OutManUnnorm (0),
    .FormatMapTable (ScaleFormatMapTable)
  ) i_w_scale_packer (
    .in_i (w_scale_i),
    .in_fmt_i (cfg_i.scale_fmt),
    .out_o (w_scale_packer),
    .flags_o (w_scale_flags_packer)
  );

  localparam mx_scale_super_fmt_t               ScaleOne = '{
    sign:     1'b0,
    exponent: {1'b0, {(ScaleSuperFmtExpBits-1){1'b1}}}, // bias = 2^(E-1) - 1 -> 1.0
    mantissa: '0                                        
  };
  localparam mx_scale_super_fmt_t [NrBlocks-1:0] AllOnes = '{NrBlocks{ScaleOne}};
  
  localparam fp_flags_t               ScaleOneFlags = '{default: '0};
  localparam fp_flags_t [NrBlocks-1:0] AllOnesFlags = '{NrBlocks{ScaleOneFlags}};

  assign x_scale_dotp = cfg_i.is_block_scaled ? x_scale_packer : AllOnes;
  assign w_scale_dotp = cfg_i.is_block_scaled ? w_scale_packer : AllOnes;

  assign x_scale_flags_dotp = cfg_i.is_block_scaled ? x_scale_flags_packer : AllOnesFlags;
  assign w_scale_flags_dotp = cfg_i.is_block_scaled ? w_scale_flags_packer : AllOnesFlags;

  auteur_packer #(
    .NrIn (1),
    .NrMaxJoins (0),
    .BaseInFmtWidth (OutFmtWidth),
    .NrFormats (NrOutFormats),
    .InFpEncoding (OutFpEncoding),
    .OutFmtManBits (OutSuperFmtManBits),
    .OutFmtExpBits (OutSuperFmtExpBits),
    .OutManUnnorm (0),
    .FormatMapTable (OutFormatMapTable)
  ) i_y_packer (
    .in_i (y_i),
    .in_fmt_i (cfg_i.out_fmt),
    .out_o (y_dotp),
    .flags_o (y_flags)
  );

  assign dotp_cfg = '{num_joins: InFpEncoding[cfg_i.in_fmt].required_joins};

  auteur_dotp i_dotp (
    .clk_i (clk_i),
    .rst_ni (rst_ni),
    .cfg_i (dotp_cfg),
    .in_valid_i (in_valid_i),
    .x_i (x_dotp),
    .w_i (w_dotp),
    .x_flags_i (x_flags),
    .w_flags_i (w_flags),
    .y_valid_i (y_valid_i),
    .y_i (y_dotp),
    .y_flags_i (y_flags),
    .scale_valid_i (scale_valid_i),
    .x_scale_i (x_scale_dotp),
    .w_scale_i (w_scale_dotp),
    .x_scale_flags_i (x_scale_flags_dotp),
    .w_scale_flags_i (w_scale_flags_dotp),
    .out_valid_o (z_valid_o),
    .z_o (z_dotp),
    .z_flags_o (z_flags)
  );

  // delay cfg_i.out_fmt
  localparam int unsigned CeDelay = get_total_delay(PipeCfg);
  logic [$clog2(NrOutFormats)-1:0] out_fmt_delayed;

  `AUTEUR_PIPE(out_fmt_pipe, CeDelay, logic [$clog2(NrOutFormats)-1:0], cfg_i.out_fmt, out_fmt_delayed, in_valid_i) // cfg_valid_i is assumed to be high when in_valid_i is high

  auteur_unpacker #(
    .InFmtManBits (OutSuperFmtManBits),
    .InFmtExpBits (OutSuperFmtExpBits),
    .OutFmtWidth (OutFmtWidth),
    .NrFormats (NrOutFormats),
    .OutFpEncoding (OutFpEncoding)
  ) i_out_unpacker (
    .in_i (z_dotp),
    .flags_i (z_flags),
    .out_fmt_i (out_fmt_delayed),
    .out_o (z_o)
  );

endmodule