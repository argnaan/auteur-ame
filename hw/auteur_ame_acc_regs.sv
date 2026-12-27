// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani


module auteur_ame_acc_regs
#(
    parameter int unsigned NrAccRegs = 8,
    parameter int unsigned NrCols = 4,
    parameter int unsigned AmeUDSZ = 16,
    parameter int unsigned OutFmtWidth = 32,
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
    input   logic                           acc_w_valid_i,
    input   logic                           acc_zero_valid_i, 
    input   logic [NrAccRegsWidth-1:0]      acc_sel_i,
    input   logic [NrCols-1:0][AmeUDSZ-1:0] acc_w_data_i,
    output  logic [NrCols-1:0][AmeUDSZ-1:0] acc_r_data_o
);

// mem
logic [NrAccRegs-1:0][NrCols-1:0][OutFmtWidth-1:0] acc_regs_q;

// registered write signals
logic z_valid_q, acc_w_valid_q;
logic [NrAccRegsWidth-1:0] z_sel_q, acc_sel_q;
logic [NrCols-1:0][OutFmtWidth-1:0] z_q;
logic [NrCols-1:0][AmeUDSZ-1:0] acc_w_data_q;

always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
        z_valid_q <= 1'b0;
        acc_w_valid_q <= 1'b0;

        z_sel_q <= '0;
        acc_sel_q <= '0;
        z_q <= '0;
        acc_w_data_q <= '0;
    end else begin
        z_valid_q <= z_valid_i;
        acc_w_valid_q <= acc_w_valid_i;

        if (z_valid_i) z_sel_q <= z_sel_i;
        if (z_valid_i) z_q <= z_i;
        if (acc_w_valid_i) acc_sel_q <= acc_sel_i;
        if (acc_w_valid_i) acc_w_data_q <= acc_w_data_i;
    end
end

// bf16 to fp32 extension
logic [NrCols-1:0][OutFmtWidth-1:0] acc_w_data_ext;
for(genvar c = 0; c < NrCols; c++) begin : bf16_to_fp32_extension
    assign acc_w_data_ext[c] = {acc_w_data_q[c], {(OutFmtWidth-AmeUDSZ){1'b0}}};
end 

// write logic
for(genvar a = 0; a < NrAccRegs; a++) begin: gen_acc_regs_write
    logic clk_gated;
    logic acc_w_en;
    logic [NrCols-1:0][OutFmtWidth-1:0] wdata;

    assign wdata =  ( acc_w_valid_q && (acc_sel_q == a)) ? acc_w_data_ext : 
                    ( z_valid_q && (z_sel_q == a) ? z_q : '0);

    assign acc_w_en = ((acc_w_valid_i | acc_zero_valid_i) && (acc_sel_i == a)) |
                     ( z_valid_i && (z_sel_i == a));
    tc_clk_gating i_acc_reg_cg(
        .clk_i      ( clk_i     ),
        .en_i       ( acc_w_en  ),
        .test_en_i  ( 1'b0      ),
        .clk_o      ( clk_gated )
    );
    always_latch begin: gen_acc_regs_latch
        if (clk_gated) begin
            acc_regs_q[a] <= wdata;
        end
    end
end



// Read logic
// to datapath
assign y_o = acc_regs_q[y_sel_i];

// to MRF: Datatype conversion fp32->bf16  
if( AmeUDSZ < OutFmtWidth ) begin 
    for (genvar c = 0; c < NrCols; c++) begin 
        logic [31:0] fp32;
        logic [15:0] bf16;
        logic round_up;
        assign fp32 = acc_regs_q[acc_sel_i][c];
            
        // round to nearest even
        assign round_up = (fp32[15] & (|fp32[14:0] | fp32[16]));

        assign bf16 = (fp32[30:23] != 8'hFF) ? (fp32[31:16] + round_up) :
                      (fp32[22:0]  == 23'b0) ? fp32[31:16] :                              // infinity
                                               {fp32[31], 8'hFF, (fp32[22:16] | 7'h40)};  // NaN to qNan

        assign acc_r_data_o[c] = bf16;
    end
end else begin 
    assign acc_r_data_o = acc_regs_q[acc_sel_i];
end


// check for write conflicts
`ifndef SYNTHESIS
assert property (@(posedge clk_i) disable iff (!rst_ni)
    !(acc_w_valid_i && acc_zero_valid_i))
    else $error("ACC REGS: write conflict between move/zero in acc%0d", acc_sel_i);

assert property (@(posedge clk_i) disable iff (!rst_ni)
    !(z_valid_i && acc_zero_valid_i && z_sel_i == acc_sel_i))
    else $error("ACC REGS: write conflict between CE/zero in acc%0d", z_sel_i);

assert property (@(posedge clk_i) disable iff (!rst_ni)
    !(z_valid_i && acc_w_valid_i && z_sel_i == acc_sel_i))
    else $error("ACC REGS: write conflict between CE/move in acc%0d", z_sel_i);
`endif

endmodule // auteur_ame_acc_regs
