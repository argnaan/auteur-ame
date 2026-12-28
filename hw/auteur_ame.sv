// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani

`include "hci_helpers.svh"

module auteur_ame
    import auteur_ame_pkg::*;
    import auteur_pkg::dotp_pipe_cfg_t;
    import core_v_xif_pkg::*;
    import hci_package::*;
#(      
    // Controller Parameters
    parameter int unsigned CommitQueueDepth = 8,
    parameter int unsigned MMulQueueDepth = 4,
    parameter int unsigned MoveQueueDepth = 4,
    parameter int unsigned LSUQueueDepth = 4, 
    parameter bit          MMulFallThrough = 1'b1,
    parameter bit          MoveFallThrough = 1'b1,
    parameter bit          LSUFallThrough = 1'b1,
    parameter int unsigned ResultFifoDepth = 4,

    // LSU Parameters
    parameter int unsigned LSUFifoDepth = 4, // depth of the FIFOs INSIDE the LSU
    parameter int unsigned NrBeats = 2,      // FIXED, Do not change
    parameter hci_size_parameter_t `HCI_SIZE_PARAM(tcdm) = '0,

    // local parameters
    localparam int unsigned NrRows = AME_N,
    localparam int unsigned NrCols = AME_N,
    localparam int unsigned NrIn = AME_N * AME_UDSZ / auteur_dtypes::BaseElementWidth, // 16 elements
    localparam int unsigned RowDataWidth = AME_N * AME_UDSZ,                          // 64 bit
    localparam int unsigned RowScaleWidth = NrIn / auteur_dtypes::BlockSize  * auteur_dtypes::ScaleWidth, // 8 bit
    localparam int unsigned WideWordWidth = RowDataWidth + RowScaleWidth,             
    localparam int unsigned WideWordWidthAcc = RowDataWidth,

    localparam int unsigned MRegDataWidth = AME_N * RowDataWidth,       // 256 bit
    localparam int unsigned MRegScaleWidth = AME_N * RowScaleWidth,     // 32 bit
    localparam int unsigned MRegWidth = MRegDataWidth + MRegScaleWidth, // 288 bit

    parameter int unsigned MemRDataWidth = ((MRegWidth / NrBeats + 31 ) / 32) * 32,  // 160  bit
    parameter int unsigned MemWDataWidth = MRegDataWidth / NrBeats,           // 128  bit

    parameter dotp_pipe_cfg_t DotpPipeCfg = '{
        input_path: '{
          mantissa_path: '{
            inputs:               0, input_products:       0, scale_input_products: 0
          },
          exponent_path: '{
            inputs:           0, input_products: 0, maximum_exponent: 0, final_shifts: 0
          }
        },
        scale_path: '{
          mantissa_path: '{
            inputs:        0,
            scale_product: 0
          },
          exponent_path: '{
            inputs:        0,
            scale_product: 0
          }
        },
        accumulation:  0,
        normalization: 2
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
    output  x_result_t  x_result_o,

    
    // Memory interface
    hci_core_intf.initiator tcdm 
);


// SIGNALS 
// control signals
logic       mmul_ctrl_valid;
mmul_ctrl_t mmul_ctrl;
logic       move_ctrl_valid;
move_ctrl_t move_ctrl;
logic       lsu_ctrl_valid;
logic       lsu_ctrl_ready;
logic       lsu_ctrl_load_ready;
logic       lsu_ctrl_store_ready;
lsu_ctrl_t  lsu_ctrl;

// done signals
logic                      mmul_done;
logic [NrAccRegsWidth-1:0] mmul_done_sel;
logic                      load_done; 
logic [NrMRegsWidth-1:0]   load_done_sel;
logic                      store_done;
logic [NrMRegsWidth-1:0]   store_done_sel;

// datapath
logic [NrRows-1:0][WideWordWidth-1:0]    x_data;
logic [NrCols-1:0][WideWordWidth-1:0]    w_data;
logic [NrRows-1:0][WideWordWidthAcc-1:0] acc_r_data;
logic [NrRows-1:0][WideWordWidthAcc-1:0] acc_w_data;

// LSU-MRF interface
logic                       mrf_w_valid;
logic [$clog2(NrBeats)-1:0] mrf_w_beat;
logic [NrMRegsWidth-1:0]    mrf_w_sel;
logic [MemRDataWidth-1:0]   mrf_w_data; // write data to MRF, read from mem)
logic                       mrf_r_valid;
logic [$clog2(NrBeats)-1:0] mrf_r_beat;
logic [NrMRegsWidth-1:0]    mrf_r_sel;
logic [MemWDataWidth-1:0]   mrf_r_data; // read data from MRF, write to mem)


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
    .CommitQueueDepth   ( CommitQueueDepth  ),
    .MMulQueueDepth     ( MMulQueueDepth    ),
    .MoveQueueDepth     ( MoveQueueDepth    ),
    .LSUQueueDepth      ( LSUQueueDepth     ),
    .MMulFallThrough    ( MMulFallThrough   ),
    .MoveFallThrough    ( MoveFallThrough   ),
    .LSUFallThrough     ( LSUFallThrough    ),
    .ResultFifoDepth    ( ResultFifoDepth   )
) auteur_ame_controller_i (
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
    .load_done_sel_i    ( load_done_sel     ),

    .store_done_i       ( store_done        ),
    .store_done_sel_i   ( store_done_sel    )
);


// MRF
auteur_ame_mrf #(
    .NrMRegs        ( NrMRegs               ),
    .NrRows         ( AME_N                 ),
    .RowDataWidth   ( RowDataWidth          ),
    .RowScaleWidth  ( RowScaleWidth         ),
    .MemWDataWidth  ( MemWDataWidth         ),
    .MemRDataWidth  ( MemRDataWidth         )
) auteur_ame_mrf_i (
    .clk_i(clk_i),
    .rst_ni(rst_ni),

    // datapath R ports
    .x_sel_i          ( mmul_ctrl.x_sel        ),
    .x_data_o         ( x_data                 ),

    .w_sel_i          ( mmul_ctrl.w_sel        ),
    .w_data_o         ( w_data                 ),

    // move R/W port
    .mat_w_valid_i    ( move_ctrl_valid & move_ctrl.is_mov_m_a ),
    .mat_zero_valid_i ( move_ctrl_valid & move_ctrl.is_zero_m  ),
    .mat_sel_i        ( move_ctrl.mat_sel       ),
    .mat_w_data_i     ( acc_r_data              ),
    .mat_r_data_o     ( acc_w_data              ),

    // LSU R/W port
    .lsu_w_valid_i          ( mrf_w_valid       ),
    .lsu_w_beat_i           ( mrf_w_beat        ),
    .lsu_w_sel_i            ( mrf_w_sel         ),
    .lsu_w_data_i           ( mrf_w_data        ),

    .lsu_r_valid_i          ( mrf_r_valid       ),
    .lsu_r_beat_i           ( mrf_r_beat        ),
    .lsu_r_sel_i            ( mrf_r_sel         ),
    .lsu_r_data_o           ( mrf_r_data        )
);


// datapath
auteur_ame_datapath #(
    .AmeUDSZ ( AME_UDSZ ),
    .NrRows  ( AME_N    ),
    .NrCols  ( AME_N    ),
    .NrAccRegs ( NrAccRegs ),

    .DotpPipeCfg ( DotpPipeCfg )
    // default values for the other parameters
) auteur_ame_datapath_i (
    .clk_i  ( clk_i     ),
    .rst_ni ( rst_ni    ),

    .mmul_ctrl_valid_i  ( mmul_ctrl_valid   ),
    .mmul_ctrl_i        ( mmul_ctrl         ),
    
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

assign lsu_ctrl_ready = lsu_ctrl.load_or_store ? lsu_ctrl_store_ready : 
                                                 lsu_ctrl_load_ready;

auteur_ame_lsu #(
    .FifoDepth      ( LSUFifoDepth ),
    .NrBeats        ( NrBeats   ),
    .MRegDataWidth  ( MRegDataWidth ),
    .MRegScaleWidth ( MRegScaleWidth ),
    .MemRDataWidth  ( MemRDataWidth ),
    .MemWDataWidth  ( MemWDataWidth ),
    .`HCI_SIZE_PARAM(tcdm) ( `HCI_SIZE_PARAM(tcdm) )
) auteur_ame_lsu_i (
    .clk_i(clk_i),
    .rst_ni(rst_ni),

    // Control signals
    .lsu_ctrl_valid_i       ( lsu_ctrl_valid        ),
    .lsu_ctrl_load_ready_o  ( lsu_ctrl_load_ready   ),
    .lsu_ctrl_store_ready_o ( lsu_ctrl_store_ready  ),
    .lsu_ctrl_i             ( lsu_ctrl              ),
     
    // done signals
    .load_done_valid_o      ( load_done         ),
    .load_done_sel_o        ( load_done_sel     ),
    .store_done_valid_o     ( store_done        ),
    .store_done_sel_o       ( store_done_sel    ),

    // memory interface
    .tcdm                   ( tcdm                ),

    // MRF interface
    .mrf_w_valid_o          ( mrf_w_valid         ),
    .mrf_w_beat_o           ( mrf_w_beat          ),
    .mrf_w_sel_o            ( mrf_w_sel           ),
    .mrf_w_data_o           ( mrf_w_data          ),

    .mrf_r_valid_o          ( mrf_r_valid         ),
    .mrf_r_beat_o           ( mrf_r_beat          ),
    .mrf_r_sel_o            ( mrf_r_sel           ),
    .mrf_r_data_i           ( mrf_r_data          )
);

endmodule
