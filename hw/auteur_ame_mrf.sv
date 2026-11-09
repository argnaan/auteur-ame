// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani


module auteur_ame_mrf
#(
    parameter int unsigned NrMRegs = 16,        // AME_NUM_M_REGS
    parameter int unsigned NrRows = 4,          // AME_N
    parameter int unsigned WideWordWidth = 72,  // AME_N * AME_UNIT_DATATYPE_SIZE + NrBlocks*scale_datatype_size

    localparam int unsigned NrMRegsWidth = $clog2(NrMRegs)
)(
    input logic clk_i,
    input logic rst_ni,

    // Read port X
    input logic [NrMRegsWidth-1:0] x_sel_i,
    output logic [NrRows-1:0][WideWordWidth-1:0] x_data_o,
    
    // Read port W
    input logic [NrMRegsWidth-1:0] w_sel_i,
    output logic [NrRows-1:0][WideWordWidth-1:0] w_data_o,

    // Read/Write port for move and zero
    input logic                                 mat_w_valid_i,
    input logic                                 mat_zero_valid_i,       
    input logic [NrMRegsWidth-1:0]              mat_sel_i,
    input logic [NrRows-1:0][WideWordWidth-1:0] mat_w_data_i,
    output logic [NrRows-1:0][WideWordWidth-1:0] mat_r_data_o,

    // Read port to LSU
    input logic [NrMRegsWidth-1:0] lsu_r_sel_i,
    output logic [NrRows-1:0][WideWordWidth-1:0] lsu_r_data_o,

    // Write port from LSU
    input logic lsu_w_valid_i,
    input logic [NrMRegsWidth-1:0] lsu_w_sel_i,
    input logic [NrRows-1:0][WideWordWidth-1:0] lsu_w_data_i,
);

// MEMORY 
// basic ff

logic [NrMRegs-1:0][NrRows-1:0][WideWordWidth-1:0] mem_d, mem_q;

always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
        mem_q <= '0;
    end else begin
        mem_q <= mem_d;
    end
end

// read logic
assign x_data_o = mem_q[x_sel_i];
assign w_data_o = mem_q[w_sel_i];
assign mat_r_data_o = mem_q[mat_sel_i];
assign lsu_r_data_o = mem_q[lsu_r_sel_i];

// write logic
always_comb begin : mem_write
    mem_d = mem_q;
    if( mat_w_valid_i ) mem_d[mat_sel_i] = mat_w_data_i;
    if( lsu_w_valid_i ) mem_d[lsu_w_sel_i] = lsu_w_data_i;
    if( mat_zero_valid_i  ) mem_d[mat_sel_i] = '0;
end

// check for write conflicts
assert property (@(posedge clk_i) disable iff (!rst_ni)
    !(mat_w_valid_i && mat_zero_valid_i))
    else $error("MRF: write conflict between move/zero in m%0d", mat_sel_i);

assert property (@(posedge clk_i) disable iff (!rst_ni)
    !(mat_w_valid_i && lsu_w_valid_i  && mat_sel_i == lsu_w_sel_i))
    else $error("MRF: write conflict between mat/lsu in m%0d", mat_sel_i);

assert property (@(posedge clk_i) disable iff (!rst_ni)
    !(mat_w_valid_i && mat_zero_valid_i && mat_sel_i == lsu_w_sel_i))
    else $error("MRF: write conflict between mat/zero in m%0d", mat_sel_i); 

endmodule