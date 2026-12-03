// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani

module auteur_ame_controller
    import core_v_xif_pkg::*;
    import auteur_ame_pkg::*;
#(
    parameter int unsigned CommitQueueDepth = 8,
    parameter int unsigned MMulQueueDepth = 4,
    parameter int unsigned MoveQueueDepth = 4,
    parameter int unsigned LSUQueueDepth = 4,
    parameter bit          MMulFallThrough = 1'b1,
    parameter bit          MoveFallThrough = 1'b1,
    parameter bit          LSUFallThrough = 1'b1,

    parameter int unsigned ResultFifoDepth = 4
    localparam int unsigned RegStatusMaxPendingReads = 2*MMulQueueDepth + MoveQueueDepth + LSUQueueDepth,
)(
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

    input logic                    load_done_i,
    input logic [NrMRegsWidth-1:0] load_done_sel_i,

    input logic                    store_done_i,
    input logic [NrMRegsWidth-1:0] store_done_sel_i
);

// Control signals

// dispatch 
logic dispatch_valid, dispatch_ready, dispatch_handshake;
x_issue_req_t dispatch_req;

// decoder
operation_t dispatch_op;
queue_dest_t queue_dest;
reg_use_t dispatch_reg_use;

// register status 
logic can_dispatch;
logic can_issue_mmul;
logic can_issue_move;
logic can_issue_lsu;

// datatype registers
logic mmul_fmt_cfg_valid;
fmt_cfg_t mmul_fmt_cfg;
logic unsupported;

// CSRs
logic [31:0] csr_rdata;

// Exec units queues:
logic [3:0] queue_full;

// MMUL queue
logic mmul_queue_empty;
logic mmul_queue_push;
logic mmul_queue_pop;
mmul_ctrl_t mmul_queue_in;

// Move queue
logic move_queue_empty;
logic move_queue_push;
logic move_queue_pop;
move_ctrl_t move_queue_in;

// LSU queue
logic lsu_queue_empty;
logic lsu_queue_push;
logic lsu_queue_pop;
lsu_ctrl_t lsu_queue_in;


// Result fifo
logic result_fifo_empty;
logic result_fifo_full;
logic result_fifo_push;
logic result_fifo_pop;
logic [X_RFW_WIDTH-1:0] result_data;
x_result_t result_fifo_in;

// XIF Decoder
auteur_ame_xif_decoder xif_decoder_i (
    .instr_i        ( x_issue_req_i.instr   ),
    .x_issue_resp_o ( x_issue_resp_o        )
);

// Commit queue
auteur_ame_commit_queue #(
    // todo: commit queue fall through 
    .QueueDepth(CommitQueueDepth)
) commit_queue_i (
    .clk_i  ( clk_i  ),
    .rst_ni ( rst_ni ),

    .accepted_i         ( x_issue_resp_o.accept ),

    .x_issue_valid_i    ( x_issue_valid_i       ),
    .x_issue_req_i      ( x_issue_req_i         ),
    .x_issue_ready_o    ( x_issue_ready_o       ),

    .x_commit_valid_i   ( x_commit_valid_i      ),
    .x_commit_i         ( x_commit_i            ),

    .dispatch_ready_i   ( dispatch_ready        ),
    .dispatch_valid_o   ( dispatch_valid        ),
    .dispatch_req_o     ( dispatch_req          )
);

assign queue_full[QUEUE_NONE] = 1'b0;

assign dispatch_ready = can_dispatch & // no WAR or WAW
                        (~queue_full[queue_dest] | unsupported) & // target queue not full or unsupported instruction (discarded)
                        (~result_fifo_full); // result fifo have space
assign dispatch_handshake = dispatch_valid & dispatch_ready;

// Decoder
auteur_ame_decoder decoder_i (
    .instr_i        ( dispatch_req.instr ),

    .op_o           ( dispatch_op        ),
    .queue_dest_o   ( queue_dest         ),
    .reg_use_o      ( dispatch_reg_use   )
);


// reg status
auteur_ame_reg_status  
#(
    .MaxPendingReads ( RegStatusMaxPendingReads )
) reg_status_i (
    .clk_i              ( clk_i     ),
    .rst_ni             ( rst_ni    ),

    .decode_valid_i     ( dispatch_valid      ),
    .decode_reg_use_i   ( dispatch_reg_use    ),

    .dispatch_i         ( dispatch_handshake & ~unsupported ),

    .mmul_ctrl_valid_i  ( mmul_ctrl_valid_o    ),
    .mmul_ctrl_i        ( mmul_ctrl_o          ),

    .move_ctrl_valid_i   ( move_ctrl_valid_o   ),
    .move_ctrl_i         ( move_ctrl_o         ),

    .lsu_ctrl_valid_i    ( lsu_ctrl_valid_o    ),
    .lsu_ctrl_i          ( lsu_ctrl_o          ),

    .mmul_done_i         ( mmul_done_i         ),
    .mmul_done_sel_i     ( mmul_done_sel_i     ),

    .load_done_i         ( load_done_i         ),
    .load_done_sel_i     ( load_done_sel_i     ),

    .store_done_i        ( store_done_i        ),
    .store_done_sel_i    ( store_done_sel_i    ),

    .can_dispatch_o      ( can_dispatch         ),
    .can_issue_mmul_o    ( can_issue_mmul       ),
    .can_issue_move_o    ( can_issue_move       ),
    .can_issue_lsu_o     ( can_issue_lsu        )      
);


// datatype registers
auteur_ame_datatype_regs datatype_regs_i (
    .clk_i                  ( clk_i  ),
    .rst_ni                 ( rst_ni ),

    .in_valid_i             ( dispatch_handshake    ),
    .operation_i            ( dispatch_op           ),
    .reg_use_i              ( dispatch_reg_use      ),
    .datatype_encoding_i    ( dispatch_req.rs[0]    ),

    .fmt_cfg_valid_o        ( mmul_fmt_cfg_valid    ),
    .fmt_cfg_o              ( mmul_fmt_cfg          ),
    .unsupported_o          ( unsupported           )
);


// CSRs
auteur_ame_csrs csrs_i (
    .clk_i  ( clk_i  ),
    .rst_ni ( rst_ni ),

    .unsupported_i  ( unsupported & dispatch_handshake              ),
    .csr_read_en_i  ( dispatch_handshake & (dispatch_op == OP_CSRR) ),
    .csr_write_en_i ( dispatch_handshake & (dispatch_op == OP_CSRW) ),
    .csr_addr_i     ( dispatch_req.instr[31:20]                     ),
    .csr_wdata_i    ( dispatch_req.rs[0]                            ),

    .csr_rdata_valid_o  ( /* ignored */ ), // TODO: take it into account 
    .csr_rdata_o        ( csr_rdata     )
);



// MMUL queue

assign mmul_queue_in = '{
    fmt_cfg: mmul_fmt_cfg,
    x_sel:  dispatch_reg_use.m_rs0_sel,
    w_sel:  dispatch_reg_use.m_rs1_sel,
    yz_sel:  dispatch_reg_use.acc_rd_sel
};

assign mmul_queue_push = dispatch_handshake & 
                        (queue_dest == QUEUE_MMUL) &
                        mmul_fmt_cfg_valid & 
                        ~unsupported ;

assign mmul_queue_pop = ~mmul_queue_empty &
                        can_issue_mmul;

fifo_v3 #(
    .FALL_THROUGH(MMulFallThrough),
    .DEPTH(MMulQueueDepth),
    .dtype(mmul_ctrl_t)
) mmul_queue (
    .clk_i  ( clk_i ),
    .rst_ni ( rst_ni ),

    .flush_i    ( 1'b0 ),
    .testmode_i ( 1'b0 ),

    .full_o     ( queue_full[QUEUE_MMUL]   ),
    .empty_o    ( mmul_queue_empty  ),
    .usage_o    (                   ),

    .data_i     ( mmul_queue_in     ),
    .push_i     ( mmul_queue_push   ),

    .data_o     ( mmul_ctrl_o       ),
    .pop_i      ( mmul_queue_pop    ) 
);

assign mmul_ctrl_valid_o = mmul_queue_pop;

// MOVE queue

assign move_queue_push = dispatch_handshake & 
                        (queue_dest == QUEUE_MOVE) &
                        ~unsupported ;

assign move_queue_in = '{
    is_mov_m_a: (dispatch_op == OP_MMOV_M_A),
    is_mov_a_m: (dispatch_op == OP_MMOV_A_M),
    is_zero_m:  (dispatch_op == OP_MZERO_2D_M || dispatch_op == OP_MSETTYP),
    is_zero_acc: (dispatch_op == OP_MZERO_2D_ACC || dispatch_op == OP_ASETTYP),
    mat_sel: (dispatch_op == OP_MMOV_A_M) ? dispatch_reg_use.m_rs0_sel   : dispatch_reg_use.m_rd_sel,
    acc_sel: (dispatch_op == OP_MMOV_M_A) ? dispatch_reg_use.acc_rs_sel : dispatch_reg_use.acc_rd_sel
};

assign move_queue_pop = ~move_queue_empty & 
                        can_issue_move;

fifo_v3 #(
    .FALL_THROUGH(MoveFallThrough),
    .DEPTH(MoveQueueDepth),
    .dtype(move_ctrl_t)
) move_queue (
    .clk_i  ( clk_i ),
    .rst_ni ( rst_ni ),

    .flush_i    ( 1'b0 ),
    .testmode_i ( 1'b0 ),

    .full_o     ( queue_full[QUEUE_MOVE]   ),
    .empty_o    ( move_queue_empty  ),
    .usage_o    (                   ),

    .data_i     ( move_queue_in     ),
    .push_i     ( move_queue_push   ),

    .pop_i      ( move_queue_pop    ),
    .data_o     ( move_ctrl_o       )
);  

assign move_ctrl_valid_o = move_queue_pop;


// LSU queue

assign lsu_queue_push = dispatch_handshake & 
                        (queue_dest == QUEUE_LSU) &
                        ~unsupported ;

assign lsu_queue_pop = ~lsu_queue_empty & 
                        can_issue_lsu   &
                        lsu_ctrl_ready_i;

assign lsu_queue_in = '{
    load_or_store: (dispatch_op == OP_MSS_1R), // 0=load, 1=store
    mat_sel: (dispatch_op == OP_MSS_1R) ? dispatch_reg_use.m_rs0_sel : dispatch_reg_use.m_rd_sel,
    addr: dispatch_req.rs[0]
};

fifo_v3 #(
    .FALL_THROUGH(LSUFallThrough),
    .DEPTH(LSUQueueDepth),
    .dtype(lsu_ctrl_t)
) lsu_queue (
    .clk_i  ( clk_i ),
    .rst_ni ( rst_ni ),
    
    .flush_i    ( 1'b0 ),
    .testmode_i ( 1'b0 ),

    .full_o     ( queue_full[QUEUE_LSU]   ),
    .empty_o    ( lsu_queue_empty  ),
    .usage_o    (                   ),

    .data_i     ( lsu_queue_in     ),
    .push_i     ( lsu_queue_push   ),

    .pop_i      ( lsu_queue_pop    ),
    .data_o     ( lsu_ctrl_o       )
);

assign lsu_ctrl_valid_o = ~lsu_queue_empty;


// Result fifo 

assign result_data = dispatch_op == OP_CSRR ? csr_rdata : '0;

assign result_fifo_in = '{
    id:     dispatch_req.id,
    data:   result_data,
    rd:     dispatch_req.instr[11:7],
    we:     dispatch_op == OP_CSRR,
    ecsdata: 'b0,
    ecswe:   'b0,
    exc:     1'b0,
    exccode: 'b0,
    err:     'b0,
    dbg:     'b0
};

assign result_fifo_push = dispatch_handshake;

assign result_fifo_pop = x_result_ready_i & ~result_fifo_empty;

fifo_v3 #(
    .FALL_THROUGH(1'b0),
    .DEPTH(ResultFifoDepth),
    .dtype(x_result_t)
) result_fifo (
    .clk_i  ( clk_i ),
    .rst_ni ( rst_ni ),

    .flush_i    ( 1'b0 ),
    .testmode_i ( 1'b0 ),

    .full_o     ( result_fifo_full  ),
    .empty_o    ( result_fifo_empty ),
    .usage_o    (                   ),

    .data_i     ( result_fifo_in    ),
    .push_i     ( result_fifo_push  ),

    .pop_i      ( result_fifo_pop   ),
    .data_o     ( x_result_o        )
);

assign x_result_valid_o = ~result_fifo_empty;

endmodule // auteur_ame_controller