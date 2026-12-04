// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License; Version 0.51; see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani 

module auteur_ame_reg_status
    import core_v_xif_pkg::*;
    import auteur_ame_pkg::*;
#(
    parameter int unsigned  MaxPendingReads = 7,
    localparam int unsigned  PendingReadsWidth = $clog2(MaxPendingReads+1)
)(
    input logic clk_i,
    input logic rst_ni,

    // register use of dispatched instructions
    input logic         decode_valid_i,
    input reg_use_t     decode_reg_use_i,

    input logic         dispatch_i,

    // issued instruction ctrl signals
    input logic           mmul_ctrl_valid_i,
    input mmul_ctrl_t     mmul_ctrl_i,

    input logic           move_ctrl_valid_i,
    input move_ctrl_t     move_ctrl_i,

    input logic           lsu_ctrl_valid_i,
    input lsu_ctrl_t      lsu_ctrl_i,

    // done signals
    input logic                       mmul_done_i,
    input logic [NrAccRegsWidth-1:0]  mmul_done_sel_i,
    
    input logic                     load_done_i,
    input logic [NrMRegsWidth-1:0]  load_done_sel_i,

    input logic                     store_done_i,
    input logic [NrMRegsWidth-1:0]  store_done_sel_i,

    // outputs
    output logic can_dispatch_o,
    output logic can_issue_mmul_o,
    output logic can_issue_move_o,
    output logic can_issue_lsu_o
);

typedef struct packed {
    logic [PendingReadsWidth-1:0] pending_r;
    logic                        pending_w;
} reg_status_t;

// register status table
reg_status_t [NrMRegs-1:0] mreg_status_d, mreg_status_q;
reg_status_t [NrAccRegs-1:0] accreg_status_d, accreg_status_q;

always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
        mreg_status_q <= '0;
        accreg_status_q <= '0;
    end else begin
        mreg_status_q <= mreg_status_d;
        accreg_status_q <= accreg_status_d;
    end
end


// STALL DISPATCH LOGIC

reg_status_t dst;

// every ame instruction has a single destination register
assign dst =    decode_reg_use_i.m_rd_en   ? mreg_status_q [ decode_reg_use_i.m_rd_sel ] :
                decode_reg_use_i.acc_rd_en ? accreg_status_q [ decode_reg_use_i.acc_rd_sel ] : '0;

assign can_dispatch_o = decode_valid_i && 
                        dst.pending_r  ==  'b0 &&   // WAR condition
                        dst.pending_w  == 1'b0;     // WAW condition

// STALL ISSUE LOGIC 
// check no RAW condition (do not check accreg.pending_w as it is set by the mmul instruction itself)
assign can_issue_mmul_o =   mreg_status_q [ mmul_ctrl_i.x_sel ].pending_w == 1'b0 && 
                            mreg_status_q [ mmul_ctrl_i.w_sel ].pending_w == 1'b0 ; 
                            

reg_status_t move_src;
assign move_src =   move_ctrl_i.is_mov_a_m ? mreg_status_q [ move_ctrl_i.mat_sel ] :
                    move_ctrl_i.is_mov_m_a ? accreg_status_q [ move_ctrl_i.acc_sel ] : '0;

assign can_issue_move_o =   move_src.pending_w == 1'b0;

assign can_issue_lsu_o =    lsu_ctrl_i.load_or_store ?                              
                            (mreg_status_q [ lsu_ctrl_i.mat_sel ].pending_w == 1'b0 ): // store: RAW condition
                            1'b1;                                                      // load, no need to check for RAW



// REG status update logic
always_comb begin
    mreg_status_d = mreg_status_q;
    accreg_status_d = accreg_status_q;

    // at dispatch: increment pending reads, set pending write
    if( dispatch_i ) begin
        mreg_status_d [ decode_reg_use_i.m_rs0_sel ].pending_r += decode_reg_use_i.m_rs0_en;
        mreg_status_d [ decode_reg_use_i.m_rs1_sel ].pending_r += decode_reg_use_i.m_rs1_en;
        accreg_status_d [ decode_reg_use_i.acc_rs_sel ].pending_r += decode_reg_use_i.acc_rs_en;

        if (decode_reg_use_i.m_rd_en)
            mreg_status_d [ decode_reg_use_i.m_rd_sel ].pending_w = 1'b1;

        if (decode_reg_use_i.acc_rd_en)
            accreg_status_d [ decode_reg_use_i.acc_rd_sel ].pending_w = 1'b1;
    end

    // at issue: decrement pending reads
    if (mmul_ctrl_valid_i) begin
        mreg_status_d [ mmul_ctrl_i.x_sel ].pending_r -= 1'b1;
        mreg_status_d [ mmul_ctrl_i.w_sel ].pending_r -= 1'b1;
        accreg_status_d [ mmul_ctrl_i.yz_sel ].pending_r -= 1'b1;
    end

    if (move_ctrl_valid_i) begin // also clear pending write as it is done in one cycle
        if (move_ctrl_i.is_mov_a_m) begin
            mreg_status_d [ move_ctrl_i.mat_sel ].pending_r -= 1'b1;
            accreg_status_d [ move_ctrl_i.acc_sel ].pending_w = 1'b0;
        end else if (move_ctrl_i.is_mov_m_a) begin
            accreg_status_d [ move_ctrl_i.acc_sel ].pending_r -= 1'b1;
            mreg_status_d [ move_ctrl_i.mat_sel ].pending_w = 1'b0;
        end else if (move_ctrl_i.is_zero_m) begin
            mreg_status_d [ move_ctrl_i.mat_sel ].pending_w = 1'b0;
        end else if (move_ctrl_i.is_zero_acc) begin
            accreg_status_d [ move_ctrl_i.acc_sel ].pending_w = 1'b0;
        end
    end

    // at done: clear pending write
    if (mmul_done_i) begin
        accreg_status_d [ mmul_done_sel_i ].pending_w = 1'b0;
    end

    if (load_done_i) begin
        mreg_status_d [ load_done_sel_i ].pending_w = 1'b0;
    end
    // store_done: decrement pending reads
    if (store_done_i) begin
        mreg_status_d [ store_done_sel_i ].pending_r -= 1'b1;
    end
end

endmodule // auteur_ame_reg_status