// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani


`include "auteur/timing.svh"

module auteur_ame_datapath
    import auteur_ame_pkg::mmul_ctrl_t;
    import auteur_pkg::*;
#(
    parameter int unsigned AmeUDSZ = auteur_ame_pkg::AME_UDSZ,
    parameter int unsigned NrRows = auteur_ame_pkg::AME_N,
    parameter int unsigned NrCols = auteur_ame_pkg::AME_N,

    parameter int unsigned NrAccRegs = auteur_ame_pkg::NrAccRegs,

    // CE parameters:
    parameter int unsigned    BaseInFmtWidth = auteur_dtypes::BaseElementWidth,
    parameter int unsigned    ScaleFmtWidth = auteur_dtypes::ScaleWidth,
    parameter int unsigned    OutFmtWidth = auteur_dtypes::OutWidth,
    parameter int unsigned    NrJoinStages = auteur_dtypes::NrJoinStages,
    parameter int unsigned    NrJoinsPerStage [NrJoinStages-1:0] = auteur_encodings::NrJoinsPerStage,
    parameter int unsigned    BlockSize = auteur_dtypes::BlockSize,
    parameter int unsigned    InSuperFmtManBits = auteur_encodings::ElementSuperFmtManBits,
    parameter int unsigned    InSuperFmtExpBits = auteur_encodings::ElementSuperFmtExpBits,
    parameter int unsigned    OutSuperFmtManBits = auteur_encodings::OutSuperFmtManBits,
    parameter int unsigned    OutSuperFmtExpBits = auteur_encodings::OutSuperFmtExpBits,
    parameter int unsigned    ScaleSuperFmtManBits = auteur_encodings::ScaleSuperFmtManBits,
    parameter int unsigned    ScaleSuperFmtExpBits = auteur_encodings::ScaleSuperFmtExpBits,
    parameter bit             InManUnnorm = auteur_encodings::ElementManUnnorm,
    parameter int unsigned    AccExtraBits = 1,
    parameter dotp_pipe_cfg_t DotpPipeCfg = '{default: '0},
    parameter int unsigned    NrInFormats = auteur_dtypes::NrElementTypes,
    parameter fp_encoding_t   InFpEncoding [NrInFormats-1:0] = auteur_dtypes::ElementTypes,
    parameter int unsigned    NrScaleFormats = auteur_dtypes::NrScaleTypes,
    parameter fp_encoding_t   ScaleFpEncoding [NrScaleFormats-1:0] = auteur_dtypes::ScaleTypes,
    parameter int unsigned    NrOutFormats = auteur_dtypes::NrOutTypes,
    parameter fp_encoding_t   OutFpEncoding [NrOutFormats-1:0] = auteur_dtypes::OutTypes,

    localparam int unsigned NrAccRegsWidth = $clog2(NrAccRegs),
    localparam int unsigned NrIn = NrCols * AmeUDSZ / BaseInFmtWidth,
    localparam int unsigned NrBlocks = NrIn / BlockSize,
    localparam int unsigned WideWordWidth = NrIn * BaseInFmtWidth + NrBlocks * ScaleFmtWidth,
    localparam int unsigned MaxInWidth     = get_max_width(NrJoinsPerStage, NrJoinStages),
    localparam int unsigned InPackWidth    = MaxInWidth * (1 + InSuperFmtExpBits + InSuperFmtManBits + InManUnnorm),
    localparam int unsigned ScalePackWidth = (1 + ScaleSuperFmtExpBits + ScaleSuperFmtManBits),
    localparam int unsigned OutPackWidth   = (1 + OutSuperFmtExpBits + OutSuperFmtManBits),

    parameter logic [InPackWidth-1:0][NrInFormats-1:0][31:0]       InFormatMapTable    = auteur_encodings::ElementEncodingMap,
    parameter logic [ScalePackWidth-1:0][NrScaleFormats-1:0][31:0] ScaleFormatMapTable = auteur_encodings::ScaleEncodingMap,
    parameter logic [OutPackWidth-1:0][NrOutFormats-1:0][31:0]     OutFormatMapTable   = auteur_encodings::OutEncodingMap,

    `ifdef TARGET_NO_PACK_OPT
        parameter bit BypassBitPermute = 1
    `else
        parameter bit BypassBitPermute = 0
    `endif
)(
    input logic clk_i,
    input logic rst_ni,
    
    // MMUL interface
    input logic         mmul_ctrl_valid_i,
    input mmul_ctrl_t   mmul_ctrl_i,

    // input from mrf
    input logic [NrRows-1:0][WideWordWidth-1:0] x_i,
    input logic [NrRows-1:0][WideWordWidth-1:0] w_i,

    // control interface
    output logic                                z_valid_o,
    output logic [NrAccRegsWidth-1:0]           z_sel_delayed_o,

    // ACC REGS Interface
    input  logic                                        acc_w_valid_i,
    input  logic                                        acc_zero_valid_i,
    input  logic [NrAccRegsWidth-1:0]                   acc_sel_i,
    input  logic [NrRows-1:0][NrCols-1:0][AmeUDSZ-1:0]  acc_w_data_i,
    output logic [NrRows-1:0][NrCols-1:0][AmeUDSZ-1:0]  acc_r_data_o
);
    
    // CEs pipeline delay handling: 
    localparam int unsigned CeDelay = get_total_delay(DotpPipeCfg);
    logic [NrAccRegsWidth-1:0] z_sel_delayed;

    `AUTEUR_PIPE(z_sel_wb_pipe, CeDelay, logic [NrAccRegsWidth-1:0], mmul_ctrl_i.yz_sel, z_sel_delayed, mmul_ctrl_valid_i)
    
    // split data and scale
    logic [NrRows-1:0][NrIn-1:0][BaseInFmtWidth-1:0] x_data;
    logic [NrCols-1:0][NrIn-1:0][BaseInFmtWidth-1:0] w_data;
    logic [NrRows-1:0][NrBlocks-1:0][ScaleFmtWidth-1:0] x_scale;
    logic [NrCols-1:0][NrBlocks-1:0][ScaleFmtWidth-1:0] w_scale;

    for (genvar r = 0; r < NrRows; r++) begin : gen_x_split
        assign {x_scale[r], x_data[r]} = x_i[r];
    end
    for (genvar c = 0; c < NrCols; c++) begin : gen_w_split
        assign {w_scale[c], w_data[c]} = w_i[c];
    end


    // signals used to handle acc regs scoreboard status
    logic [NrRows-1:0][NrCols-1:0] ce_z_valid;
    assign z_valid_o = &ce_z_valid;
    assign z_sel_delayed_o = z_sel_delayed;

    
    // bit permutation
    logic [NrRows-1:0][NrIn-1:0][BaseInFmtWidth-1:0]    x_data_perm;
    logic [NrRows-1:0][NrBlocks-1:0][ScaleFmtWidth-1:0] x_scale_perm;
    logic [NrCols-1:0][NrIn-1:0][BaseInFmtWidth-1:0]    w_data_perm;
    logic [NrCols-1:0][NrBlocks-1:0][ScaleFmtWidth-1:0] w_scale_perm;
    
    for(genvar r = 0; r < NrRows; r++) begin : gen_x_permute
        auteur_ame_bit_permute #(
            .Bypass         ( BypassBitPermute              ),              
            .NrChunks       ( NrIn / MaxInWidth             ),
            .ChunkWidth     ( BaseInFmtWidth * MaxInWidth   ),
            .NrBlocks       ( NrBlocks                      ),
            .ScaleWidth     ( ScaleFmtWidth                 ),    
            .NrInFormats    ( NrInFormats                   ),   
            .NrScaleFormats ( NrScaleFormats                )
        ) i_auteur_ame_bit_permute_x (
            .data_i     ( x_data[r]                     ),
            .in_fmt_i   ( mmul_ctrl_i.fmt_cfg.in_fmt    ),
            .data_o     ( x_data_perm[r]                ),
            .scale_i    ( x_scale[r]                    ),
            .scale_fmt_i( mmul_ctrl_i.fmt_cfg.scale_fmt ),
            .scale_o    ( x_scale_perm[r]               )
        );
    end

    for(genvar c = 0; c < NrCols; c++) begin : gen_w_permute
        auteur_ame_bit_permute #(
            .Bypass         ( BypassBitPermute              ),
            .NrChunks       ( NrIn / MaxInWidth             ),
            .ChunkWidth     ( BaseInFmtWidth * MaxInWidth   ),
            .NrBlocks       ( NrBlocks                      ),
            .ScaleWidth     ( ScaleFmtWidth                 ),    
            .NrInFormats    ( NrInFormats                   ),   
            .NrScaleFormats ( NrScaleFormats                )
        ) i_auteur_ame_bit_permute_w (
            .data_i     ( w_data[c]                     ),
            .in_fmt_i   ( mmul_ctrl_i.fmt_cfg.in_fmt    ),
            .data_o     ( w_data_perm[c]                ),
            .scale_i    ( w_scale[c]                    ),
            .scale_fmt_i( mmul_ctrl_i.fmt_cfg.scale_fmt ),
            .scale_o    ( w_scale_perm[c]               )
        );
    end

    // instantiate CEs and AccRegs

    for(genvar r = 0; r < NrRows ; r++) begin : gen_row
        logic [NrCols-1:0][OutFmtWidth-1:0] ce_y, ce_z;
                     
        auteur_ame_acc_regs #(
            .NrAccRegs  ( NrAccRegs  ),
            .NrCols     ( NrCols     ),
            .AmeUDSZ    ( AmeUDSZ    ),
            .OutFmtWidth( OutFmtWidth)
        ) i_auteur_acc_regs (
            .clk_i  ( clk_i  ),
            .rst_ni ( rst_ni ),

            // interface to CEs
            .y_sel_i             ( mmul_ctrl_i.yz_sel     ),
            .y_o                 ( ce_y                   ),

            .z_valid_i           ( z_valid_o        ), 
            .z_sel_i             ( z_sel_delayed    ), // delayed explicitly
            .z_i                 ( ce_z             ), // delayed internally by CE

            // interface to MRF
            .acc_w_valid_i       ( acc_w_valid_i    ),
            .acc_zero_valid_i    ( acc_zero_valid_i ),
            .acc_sel_i           ( acc_sel_i        ),
            .acc_w_data_i        ( acc_w_data_i[r]  ),
            .acc_r_data_o        ( acc_r_data_o[r]  )
        );

        for(genvar c = 0; c < NrCols ; c++) begin : gen_col
            auteur_ce #(
                .BaseInFmtWidth (BaseInFmtWidth),
                .ScaleFmtWidth (ScaleFmtWidth),
                .OutFmtWidth (OutFmtWidth),
                .NrIn (NrIn),
                .NrJoinStages (NrJoinStages),
                .NrJoinsPerStage (NrJoinsPerStage),
                .BlockSize (BlockSize),
                .InSuperFmtManBits (InSuperFmtManBits),
                .InSuperFmtExpBits (InSuperFmtExpBits),
                .OutSuperFmtManBits (OutSuperFmtManBits),
                .OutSuperFmtExpBits (OutSuperFmtExpBits),
                .ScaleSuperFmtManBits (ScaleSuperFmtManBits),
                .ScaleSuperFmtExpBits (ScaleSuperFmtExpBits),
                .InManUnnorm (InManUnnorm),
                .AccExtraBits (AccExtraBits),
                .YDelay (0),
                .ScalesDelay (0),
                .PipeCfg (DotpPipeCfg),
                .NrInFormats (NrInFormats),
                .InFpEncoding (InFpEncoding),
                .NrScaleFormats (NrScaleFormats),
                .ScaleFpEncoding (ScaleFpEncoding),
                .NrOutFormats (NrOutFormats),
                .OutFpEncoding (OutFpEncoding),
                .InFormatMapTable (InFormatMapTable),
                .ScaleFormatMapTable (ScaleFormatMapTable),
                .OutFormatMapTable (OutFormatMapTable)
            ) i_auteur_ce (
                .clk_i  ( clk_i  ),
                .rst_ni ( rst_ni ),

                .cfg_i       ( mmul_ctrl_i.fmt_cfg  ),

                .in_valid_i     ( mmul_ctrl_valid_i ),
                .x_i            ( x_data_perm[r]         ),
                .w_i            ( w_data_perm[c]         ),
        
                .scale_valid_i  ( mmul_ctrl_valid_i ), 
                .x_scale_i      ( x_scale_perm[r]    ),
                .w_scale_i      ( w_scale_perm[c]    ),

                .y_valid_i  ( mmul_ctrl_valid_i ),
                .y_i        ( ce_y[c]    ),

                .z_valid_o  ( ce_z_valid[r][c] ),
                .z_o        ( ce_z[c]    )
            );
        end
    end
endmodule