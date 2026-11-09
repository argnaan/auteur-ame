// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani


module auteur_ame
    import auteur_ame_pkg::*;
#(
    parameter int unsigned    NrRows = 4,           // AME_N
    parameter int unsigned    NrCols = NrRows,      // AME_N
    parameter int unsigned    NrIn   = 16,          // AME_N * max_pack_factor = NrCols * MaxInWidth
    parameter int unsigned    BlockSize = 16,       // min block size
    parameter int unsigned    BaseInFmtWidth = 4,   // min datatype size (AME_UNIT_DATATYPE_SIZE/max_pack_factor)
    parameter int unsigned    ScaleInFmtWidth = 8,  // scale datatype size
    parameter int unsigned    OutFmtWidth = 16,     // AME_MAX_DATATYPE_SIZE (same as unit in this implementation)
    parameter int unsigned    NrMRegs = 16,        // AME_NUM_M_REGS
    parameter int unsigned    NrAccRegs = 8,       // AME_NUM_ACC_REGS

    // Super fmt parameters
    parameter int unsigned    InSuperFmtManBits = 1,
    parameter int unsigned    InSuperFmtExpBits = 1,
    parameter int unsigned    OutSuperFmtManBits = 1,
    parameter int unsigned    OutSuperFmtExpBits = 1,
    parameter int unsigned    ScaleSuperFmtManBits = 1,
    parameter int unsigned    ScaleSuperFmtExpBits = 1,
    
    // Other parameters 
    parameter bit             InManUnnorm = 0,
    parameter int unsigned    AccRoundBits = 1,
    parameter int unsigned    YDelay = 0,
    parameter int unsigned    ScalesDelay = 0,
    parameter dotp_pipe_cfg_t PipeCfg = '{default: '0},
    parameter int unsigned    NrInFormats = 1,
    parameter fp_encoding_t   InFpEncoding [NrInFormats-1:0] = '{default: '0},
    parameter int unsigned    NrScaleFormats = 1,
    parameter fp_encoding_t   ScaleFpEncoding [NrScaleFormats-1:0] = '{default: '0},
    parameter int unsigned    NrOutFormats = 1,
    parameter fp_encoding_t   OutFpEncoding [NrOutFormats-1:0] = '{default: '0},

    localparam int unsigned MaxInWidth  = NrIn / NrCols,
    localparam int unsigned NrMaxJoins  = $clog2(MaxInWidth),
    localparam int unsigned InPackWidth    = MaxInWidth * (1 + InSuperFmtExpBits + InSuperFmtManBits + InManUnnorm),
    localparam int unsigned ScalePackWidth = (1 + ScaleSuperFmtExpBits + ScaleSuperFmtManBits),
    localparam int unsigned OutPackWidth   = (1 + OutSuperFmtExpBits + OutSuperFmtManBits),

    // format map tables
    parameter logic [InPackWidth-1:0][NrInFormats-1:0][31:0]       InFormatMapTable    = '{default: '0},
    parameter logic [ScalePackWidth-1:0][NrScaleFormats-1:0][31:0] ScaleFormatMapTable = '{default: '0},
    parameter logic [OutPackWidth-1:0][NrOutFormats-1:0][31:0]     OutFormatMapTable   = '{default: '0},
    
    localparam int unsigned     NrBlocks = NrIn / BlockSize,
    localparam int unsigned     WideWordWidth = NrIn * BaseInFmtWidth + NrBlocks * ScaleInFmtWidth,
    localparam int unsigned     NrAccRegsWidth = $clog2(NrAccRegs),

    localparam type fmt_cfg_t = struct packed {
        logic [$clog2(NrInFormats)-1:0]    in_fmt;
        logic [$clog2(NrScaleFormats)-1:0] scale_fmt;
        logic [$clog2(NrOutFormats)-1:0]   out_fmt;
    }

    localparam type mmul_ctrl_t = struct packed {
        fmt_cfg_t fmt_cfg;
        logic [$clog2(NrRows)-1:0] x_sel;
        logic [$clog2(NrCols)-1:0] w_sel;
        logic [$clog2(NrRows)-1:0] yz_sel;
    }

    localparam type move_ctrl_t = struct packed {
        logic is_mov_m_a;
        logic is_mov_a_m;
        logic is_zero_m;
        logic is_zero_acc;
        logic [$clog2(NrMRegs)-1:0] mat_sel;
        logic [$clog2(NrAccRegs)-1:0] acc_sel;
    }

    localparam type lsu_ctrl_t = struct packed {
        // TO DO
    }
)(
    input logic clk_i,
    input logic rst_ni,

    // XIF interface
    // Compressed interface
    input   logic   x_compressed_valid_i,
    output  logic   x_compressed_ready_o,
    input   x_compressed_req_t  x_compressed_req_i,
    output  x_compressed_resp_t x_compressed_resp_o,

    // Issue Interface
    input   logic   x_issue_valid_i,
    output  logic   x_issue_ready_o,
    input   x_issue_req_t  x_issue_req_i,
    output  x_issue_resp_t x_issue_resp_o,

    // Commit Interface
    input   logic   x_commit_valid_i,
    input   x_commit_t  x_commit_i,

    // Memory request/response Interface
    output  logic   x_mem_valid_o,
    input   logic   x_mem_ready_i,
    output  x_mem_req_t   x_mem_req_o,
    input   x_mem_resp_t  x_mem_resp_i,

    // Memory Result Interface
    input   logic   x_mem_result_valid_i,
    input   x_mem_result_t  x_mem_result_i,

    // Result Interface
    output  logic   x_result_valid_o,
    input   logic   x_result_ready_i,
    output  x_result_t  x_result_o

    
    // Memory interface
    // OBI ??? 
);


// SIGNALS 
// control signals
logic       mmul_ctrl_valid;
mmul_ctrl_t mmul_ctrl;
logic       move_ctrl_valid;
move_ctrl_t move_ctrl;
logic       lsu_ctrl_valid;
logic       lsu_ctrl_ready;
lsu_ctrl_t  lsu_ctrl;

// done signals
logic                      mmul_done;
logic [NrAccRegsWidth-1:0] mmul_done_sel;
logic                      load_done; 
logic [NrMRegsWidth-1:0]   load_done_sel;

// data
logic [NrRows-1:0][WideWordWidth-1:0] x_data;
logic [NrCols-1:0][WideWordWidth-1:0] w_data;
logic [NrRows-1:0][NrCols-1:0][OutFmtWidth-1:0] acc_r_data;
logic [NrRows-1:0][NrCols-1:0][OutFmtWidth-1:0] acc_w_data;
logic [NrRows-1:0][WideWordWidth-1:0] mrf_r_data;
logic [NrRows-1:0][WideWordWidth-1:0] mrf_w_data;
logic [NrRows-1:0][WideWordWidth-1:0] mem_r_data;
logic [NrRows-1:0][WideWordWidth-1:0] mem_w_data;


// unused XIF interface signals:
// compressed interface
assign x_compressed_ready_o = 1'b1;
assign x_compressed_resp_o.accept = 1'b0;
assign x_compressed_resp_o.instr = '0;
// memory request/response interface
assign x_mem_valid_o = 1'b0;
assign x_mem_req_o = '0;

// controller
auteur_ame_controller #(
    .fmt_cfg_t      ( fmt_cfg_t     ),
    .mmul_ctrl_t    ( mmul_ctrl_t   ),
    .move_ctrl_t    ( move_ctrl_t   ),
    .lsu_ctrl_t     ( lsu_ctrl_t    )
) auteur_ame_controller_i (
    .clk_i(clk_i),
    .rst_ni(rst_ni)

    // XIF interface
    // issue interface
    .x_issue_valid_i    ( x_issue_valid_i   ),
    .x_issue_ready_o    ( x_issue_ready_o   ),
    .x_issue_req_i      ( x_issue_req_i     ),
    .x_issue_resp_o     ( x_issue_resp_o    ),
    
    // commit interface
    .x_commit_valid_i   ( x_commit_valid_i  ),
    .x_commit_i         ( x_commit_i        ),
    
    // result interface
    .x_result_valid_o   ( x_result_valid_o  ),
    .x_result_ready_i   ( x_result_ready_i  ),
    .x_result_o         ( x_result_o        )

    
    // Control signals
    .mmul_ctrl_valid_o  ( mmul_ctrl_valid   ),
    .mmul_ctrl_o        ( mmul_ctrl         ),

    .move_ctrl_valid_o  ( move_ctrl_valid   ),
    .move_ctrl_o        ( move_ctrl         ),

    .lsu_ctrl_valid_o   ( lsu_ctrl_valid    ),
    .lsu_ctrl_ready_i   ( lsu_ctrl_ready    ),
    .lsu_ctrl_o         ( lsu_ctrl          ),

    // done signals
    .mmul_done_i        ( mmul_done         ),
    .mmul_done_sel_i    ( mmul_done_sel     ),

    .load_done_i        ( load_done         ),
    .load_done_sel_i    ( load_done_sel     )
);


// MRF
auteur_ame_mrf #(
    .NrMRegs        ( NrMRegs       ),
    .NrRows         ( NrRows        ),
    .WideWordWidth  ( WideWordWidth )
) auteur_ame_mrf_i (
    .clk_i(clk_i),
    .rst_ni(rst_ni),

    .x_sel_i          ( mmul_ctrl.x_sel        ),
    .x_data_o         ( x_data                 ),

    .w_sel_i          ( mmul_ctrl.w_sel        ),
    .w_data_o         ( w_data                 ),

    .mat_w_valid_i    ( move_ctrl_valid & move_ctrl.is_mov_m_a ),
    .mat_zero_valid_i ( move_ctrl_valid & move_ctrl.is_zero_m  ),
    .mat_sel_i        ( move_ctrl.mat_sel       ),
    .mat_w_data_i     ( acc_r_data              ),
    .mat_r_data_o     ( acc_w_data              ),

    .lsu_r_sel_i      ( lsu_ctrl.lsu_sel        ),
    .lsu_r_data_o     ( mrf_r_data              ),

    .lsu_w_valid_i    ( lsu_ctrl_valid          ),
    .lsu_w_sel_i      ( lsu_ctrl.lsu_sel        ),
    .lsu_w_data_i     ( mrf_w_data              )
);


// datapath
auteur_ame_datapath #(
    .NrRows             ( NrRows             ),
    .NrCols             ( NrCols             ),
    .NrIn               ( NrIn               ),
    .BlockSize          ( BlockSize          ),
    .BaseInFmtWidth     ( BaseInFmtWidth     ),
    .ScaleInFmtWidth    ( ScaleInFmtWidth    ),
    .OutFmtWidth        ( OutFmtWidth        ),
    .NrAccRegs          ( NrAccRegs          ),
    .InSuperFmtManBits  ( InSuperFmtManBits  ),
    .InSuperFmtExpBits  ( InSuperFmtExpBits  ),
    .OutSuperFmtManBits ( OutSuperFmtManBits ),
    .OutSuperFmtExpBits ( OutSuperFmtExpBits ),
    .ScaleSuperFmtManBits( ScaleSuperFmtManBits),
    .ScaleSuperFmtExpBits( ScaleSuperFmtExpBits),
    .InManUnnorm        ( InManUnnorm        ),
    .AccRoundBits       ( AccRoundBits       ),
    .YDelay             ( YDelay             ),
    .ScalesDelay        ( ScalesDelay        ),
    .PipeCfg            ( PipeCfg            )
) auteur_ame_datapath_i (
    .clk_i  ( clk_i     ),
    .rst_ni ( rst_ni    ),

    .fmt_cfg_valid_i    ( mmul_ctrl_valid ),
    .fmt_cfg_i          ( mmul_ctrl.fmt_cfg ),
    .in_valid_i         ( mmul_ctrl_valid ),
    .yz_sel_i           ( mmul_ctrl.yz_sel ),
    .x_i                ( x_data          ),
    .w_i                ( w_data          ),

    .z_valid_o          ( mmul_done          ),
    .z_sel_delayed_o    ( mmul_done_sel      ),

    .acc_w_valid_i       ( move_ctrl_valid & move_ctrl.is_mov_a_m ),
    .acc_zero_valid_i    ( move_ctrl_valid & move_ctrl.is_zero_acc),
    .acc_sel_i           ( move_ctrl.acc_sel  ),
    .acc_w_data_i        ( acc_w_data         ),
    .acc_r_data_o        ( acc_r_data         )
);

// LSU
auteur_ame_lsu #(
    .NrMRegs        ( NrMRegs       ),
    .NrRows         ( NrRows        ),
    .WideWordWidth  ( WideWordWidth )
) auteur_ame_lsu_i (
    .clk_i(clk_i),
    .rst_ni(rst_ni),

    /*
    to do
    */
);

endmodule
