// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani


module auteur_ame_acc_regs
#(
    parameter int unsigned NrAccRegs = 8,
    parameter int unsigned NrCols = 4,
    parameter int unsigned OutFmtWidth = 16,

    localparam int unsigned NrAccRegsWidth = $clog2(NrAccRegs)
)(
    input logic clk_i,
    input logic rst_ni,

    // Interface to CEs
    input   logic [NrAccRegsWidth-1:0]          y_sel_i,
    output  logic [NrCols-1:0][OutFmtWidth-1:0] y_o,

    input   logic                               z_valid_i,
    input   logic [NrAccRegsWidth-1:0]          z_sel_i,
    input   logic [NrCols-1:0][OutFmtWidth-1:0] z_i,

    // move/zero interface
    input   logic                               acc_w_valid_i,
    input   logic                               acc_zero_valid_i, 
    input   logic [NrAccRegsWidth-1:0]          acc_sel_i,
    input   logic [NrCols-1:0][OutFmtWidth-1:0] acc_w_data_i,
    output  logic [NrCols-1:0][OutFmtWidth-1:0] acc_r_data_o,
);


    logic [NrAccRegs-1:0][NrCols-1:0][OutFmtWidth-1:0] acc_regs_q, acc_regs_d;

    always_ff @(posedge clk_i or negedge rst_ni) begin : acc_regs_ff
        if(~rst_ni) begin
            acc_regs_q <= '0;
        end else begin
            acc_regs_q <= acc_regs_d;
        end
    end

    // read logic
    assign acc_r_data_o = acc_regs_q[acc_sel_i];
    assign y_o = acc_regs_q[y_sel_i];

    // write logic
    always_comb begin : acc_reg_write
        acc_regs_d = acc_regs_q;

        // MRF writes and the CE writes are assumed to be mutually exclusive, otherwise the CE write has priority
        if( acc_w_valid_i ) acc_regs_d[acc_sel_i] = acc_w_data_i;
        if( acc_zero_valid_i  ) acc_regs_d[acc_sel_i] = '0;
        if( z_valid_i     ) acc_regs_d[z_sel_i] = z_i; 
    end

// check for write conflicts
assert property (@(posedge clk_i) disable iff (!rst_ni)
    !(acc_w_valid_i && acc_zero_valid_i))
    else $error("ACC REGS: write conflict between move/zero in acc%0d", acc_sel_i);

assert property (@(posedge clk_i) disable iff (!rst_ni)
    !(z_valid_i && acc_zero_valid_i && z_sel_i == acc_sel_i))
    else $error("ACC REGS: write conflict between CE/zero in acc%0d", z_sel_i);

assert property (@(posedge clk_i) disable iff (!rst_ni)
    !(z_valid_i && acc_w_valid_i && z_sel_i == acc_sel_i))
    else $error("ACC REGS: write conflict between CE/move in acc%0d", z_sel_i);

endmodule // auteur_ame_acc_regs
