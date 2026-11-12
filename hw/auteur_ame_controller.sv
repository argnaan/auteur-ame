// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani

module auteur_ame_controller
    import core_v_xif_pkg::*;
    import auteur_ame_pkg::*;
(
    input logic clk_i,
    input logic rst_ni,

    // XIF interface
    // Issue interface
    input   logic           x_issue_valid_i,
    output  logic           x_issue_ready_o,
    input   x_issue_req_t   x_issue_req_i,
    output  x_issue_resp_t  x_issue_resp_o,

    // commit interface
    input   logic       x_commit_valid_i,
    input   x_commit_t  x_commit_i,

    // result interface
    output  logic       x_result_valid_o,
    input   logic       x_result_ready_i,
    output  x_result_t  x_result_o,

    
    // CONTROL SIGNALS
    output logic        mmul_ctrl_valid_o,
    output mmul_ctrl_t  mmul_ctrl_o,

    output logic        move_ctrl_valid_o,
    output move_ctrl_t  move_ctrl_o,

    input logic         lsu_ctrl_ready_i,
    output logic        lsu_ctrl_valid_o,
    output lsu_ctrl_t   lsu_ctrl_o,

    // done signals
    input logic                      mmul_done_i,
    input logic [NrAccRegsWidth-1:0] mmul_done_sel_i,

    input logic                     load_done_i,
    input logic [NrMRegsWidth-1:0]  load_done_sel_i
);


// XIF DECODER

auteur_ame_xif_decoder xif_decoder_i (
    .instr_i        ( x_issue_req_i.instr   ),
    .x_issue_resp_o ( x_issue_resp_o        )
);





endmodule // auteur_ame_controller