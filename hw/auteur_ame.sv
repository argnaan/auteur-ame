// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani


module auteur_ame
    import core_v_xif_pkg::*;
    import auteur_ame_pkg::*;
(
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
auteur_ame_controller auteur_ame_controller_i (
    .clk_i(clk_i),
    .rst_ni(rst_ni),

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
    .x_result_o         ( x_result_o        ),

    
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
    .NrMRegs        ( NrMRegs               ),
    .NrRows         ( NrRows                ),
    .WideWordWidth  ( WideWordWidth         ),
    .AccRowWidth    ( NrRows * OutFmtWidth  )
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

    .lsu_r_sel_i      ( lsu_ctrl.mat_sel        ),
    .lsu_r_data_o     ( mrf_r_data              ),

    .lsu_w_valid_i    ( lsu_ctrl_valid          ),
    .lsu_w_sel_i      ( lsu_ctrl.mat_sel        ),
    .lsu_w_data_i     ( mrf_w_data              )
);


// datapath
auteur_ame_datapath auteur_ame_datapath_i (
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
auteur_ame_lsu auteur_ame_lsu_i (
    .clk_i(clk_i),
    .rst_ni(rst_ni),

    /*
    to do
    */
);

endmodule
