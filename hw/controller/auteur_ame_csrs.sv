// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani

// CSR_AMENLEN: side length of an AME tile in elements (read only)
// CSR_AMEUDSZ: AME unit datatype size (read only)
// CSR_AMESTATUS: hold the UNSUPPORTED flag. Raised internally and cleared by software.

module auteur_ame_csrs
    import auteur_ame_instr_pkg::CSR_AMENLEN;
    import auteur_ame_instr_pkg::CSR_AMEUDSZ;
    import auteur_ame_instr_pkg::CSR_AMESTATUS;
    import auteur_ame_pkg::NrRows;
    import auteur_ame_pkg::BaseInFmtWidth;
    import auteur_ame_pkg::MaxInWidth;
(
    input logic         clk_i,
    input logic         rst_ni,

    input logic         unsupported_i,  

    input logic         csr_read_en_i,
    input logic         csr_write_en_i,
    input logic [11:0]  csr_addr_i,
    input logic [31:0]  csr_wdata_i,

    output logic        csr_rdata_valid_o,
    output logic [31:0] csr_rdata_o
);

// AME unsupported status: 
logic status_un_d, status_un_q;

always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
        status_un_q <= 1'b0;
    end else begin
        status_un_q <= status_un_d;
    end
end

assign csr_rdata_valid_o = csr_read_en_i;

// read logic
always_comb begin
    case ( csr_addr_i )
        CSR_AMENLEN: csr_rdata_o = 32'(NrRows);
        CSR_AMEUDSZ: csr_rdata_o = 32'(BaseInFmtWidth * MaxInWidth);
        CSR_AMESTATUS: csr_rdata_o = {31'b0, status_un_q};
        default: csr_rdata_o = 32'b0;
    endcase
end

// write logic (only used to clear the amestatus.UN)
always_comb begin
    status_un_d = status_un_q;
    if (unsupported_i) begin
        status_un_d = 1'b1;
    end else begin
        if (csr_write_en_i && csr_addr_i == CSR_AMESTATUS) begin
            status_un_d = csr_wdata_i[0];
        end
    end
end
endmodule // auteur_ame_csrs