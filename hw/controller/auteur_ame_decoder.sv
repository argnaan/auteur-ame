// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani

module auteur_ame_decoder
    import auteur_ame_instr_pkg::*;
    import auteur_ame_pkg::*;
(
    input logic [31:0] instr_i,

    output operation_t  op_o,
    output queue_dest_t queue_dest_o,
    output reg_use_t    reg_use_o
);

logic [4:0] mrd;
logic [4:0] mrs0;
logic [4:0] mrs1;

assign mrd = instr_i[11:7];
assign mrs0 = instr_i[19:15];
assign mrs1 = instr_i[24:20];

always_comb begin : decoder_block
    op_o = OP_NOP;
    queue_dest_o = QUEUE_NONE;
    reg_use_o = 'b0;

    unique casez ( instr_i )
        ASETTYP: begin
            op_o = OP_ASETTYP;
            queue_dest_o = QUEUE_MOVE;
            reg_use_o.acc_rd_en = 1'b1;
            reg_use_o.acc_rd_sel = mrd[NrAccRegsWidth-1:0];
        end
        MSETTYP: begin
            op_o = OP_MSETTYP;
            queue_dest_o = QUEUE_MOVE;
            reg_use_o.m_rd_en = 1'b1;
            reg_use_o.m_rd_sel   = mrd[NrMRegsWidth-1:0];
        end
        MZERO_2D_ACC: begin
            op_o = OP_MZERO_2D_ACC;
            queue_dest_o = QUEUE_MOVE;
            reg_use_o.acc_rd_en = 1'b1;
            reg_use_o.acc_rd_sel   = mrd[NrAccRegsWidth-1:0];
        end
        MZERO_2D_M: begin
            op_o = OP_MZERO_2D_M;
            queue_dest_o = QUEUE_MOVE;
            reg_use_o.m_rd_en = 1'b1;
            reg_use_o.m_rd_sel = mrd[NrMRegsWidth-1:0];
        end
        MLS_1R: begin
            op_o = OP_MLS_1R;
            queue_dest_o = QUEUE_LSU;
            reg_use_o.m_rd_en = 1'b1;
            reg_use_o.m_rd_sel = mrd[NrMRegsWidth-1:0];
        end
        MSS_1R: begin
            op_o = OP_MSS_1R;
            queue_dest_o = QUEUE_LSU;
            reg_use_o.m_rs0_en = 1'b1;
            reg_use_o.m_rs0_sel = mrd[NrMRegsWidth-1:0];
        end
        MMOV_A_M: begin
            op_o = OP_MMOV_A_M;
            queue_dest_o = QUEUE_MOVE;
            reg_use_o.m_rs0_en = 1'b1;
            reg_use_o.m_rs0_sel = mrs0[NrMRegsWidth-1:0];
            reg_use_o.acc_rd_en = 1'b1;
            reg_use_o.acc_rd_sel = mrd[NrAccRegsWidth-1:0];
        end
        MMOV_M_A: begin
            op_o = OP_MMOV_M_A;
            queue_dest_o = QUEUE_MOVE;
            reg_use_o.acc_rs_en = 1'b1;
            reg_use_o.acc_rs_sel = mrs0[NrAccRegsWidth-1:0];
            reg_use_o.m_rd_en = 1'b1;
            reg_use_o.m_rd_sel = mrd[NrMRegsWidth-1:0];
        end
        MMULBTACC_2D: begin
            op_o = OP_MMULBTACC_2D;
            queue_dest_o = QUEUE_MMUL;
            reg_use_o.m_rs0_en = 1'b1;
            reg_use_o.m_rs0_sel = mrs0[NrMRegsWidth-1:0];
            reg_use_o.m_rs1_en = 1'b1;
            reg_use_o.m_rs1_sel = mrs1[NrMRegsWidth-1:0];
            reg_use_o.acc_rs_en = 1'b1;
            reg_use_o.acc_rs_sel = mrd[NrAccRegsWidth-1:0];
            reg_use_o.acc_rd_en = 1'b1;
            reg_use_o.acc_rd_sel = mrd[NrAccRegsWidth-1:0];
        end
        CSRR: begin
            queue_dest_o = QUEUE_NONE;
            op_o = OP_CSRR;
        end
        CSRW: begin
            queue_dest_o = QUEUE_NONE;
            op_o = OP_CSRW;
        end
        default: begin
            op_o = OP_NOP;
            queue_dest_o = QUEUE_NONE;
            reg_use_o = 'b0;
        end
    endcase
end

endmodule // auteur_ame_decoder 