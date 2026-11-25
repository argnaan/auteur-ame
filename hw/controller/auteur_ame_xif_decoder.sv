// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani

module auteur_ame_xif_decoder
    import core_v_xif_pkg::*;
    import auteur_ame_instr_pkg::*;
(
    input logic [31:0] instr_i,
    output x_issue_resp_t x_issue_resp_o
);

always_comb begin
    x_issue_resp_o.accept    = 1'b0;
    x_issue_resp_o.writeback = 1'b0;
    x_issue_resp_o.dualwrite = 1'b0;
    x_issue_resp_o.dualread  = 3'b0;
    x_issue_resp_o.loadstore = 1'b0;
    x_issue_resp_o.ecswrite  = 1'b0;
    x_issue_resp_o.exc       = 1'b0;

    unique casez ( instr_i )
        ASETTYP:        x_issue_resp_o.accept = 1'b1;
        MSETTYP:        x_issue_resp_o.accept = 1'b1;
        MZERO_2D_ACC:   x_issue_resp_o.accept = 1'b1;
        MZERO_2D_M:     x_issue_resp_o.accept = 1'b1;
        MLS_1R:         x_issue_resp_o.accept = 1'b1;
        MSS_1R:         x_issue_resp_o.accept = 1'b1;
        MMOV_A_M:       x_issue_resp_o.accept = 1'b1;
        MMOV_M_A:       x_issue_resp_o.accept = 1'b1;
        MMULBTACC_2D:   x_issue_resp_o.accept = 1'b1;

        CSRR: begin
            if (instr_i[31:20] == CSR_AMENLEN || 
                instr_i[31:20] == CSR_AMEUDSZ || 
                instr_i[31:20] == CSR_AMESTATUS  
            ) begin
                x_issue_resp_o.accept       = 1'b1;
                x_issue_resp_o.writeback    = 1'b1;
            end
        end
        CSRW: begin
            if (instr_i[31:20] == CSR_AMESTATUS) 
                x_issue_resp_o.accept = 1'b1;
        end
        default:        x_issue_resp_o.accept = 1'b0;
    endcase

end
endmodule // auteur_ame_xif_decoder
