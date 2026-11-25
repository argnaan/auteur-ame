// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani


`include "auteur_ame/timing.svh"

module auteur_ame_datapath
  import auteur_ame_pkg::*;
(
    input logic clk_i,
    input logic rst_ni,
    
    input logic             fmt_cfg_valid_i,
    input fmt_cfg_t         fmt_cfg_i,
    
    // MMUL interface
    input logic                                 in_valid_i,
    input logic [NrAccRegsWidth-1:0]            yz_sel_i,
    input logic [NrRows-1:0][WideWordWidth-1:0] x_i,
    input logic [NrCols-1:0][WideWordWidth-1:0] w_i,

    output logic                                z_valid_o,
    output logic [NrAccRegsWidth-1:0]           z_sel_delayed_o,

    // ACC REGS Interface
    input logic                                           acc_w_valid_i,
    input logic                                           acc_zero_valid_i,
    input logic [NrAccRegsWidth-1:0]                      acc_sel_i,
    input logic [NrRows-1:0][NrCols-1:0][OutFmtWidth-1:0] acc_w_data_i,
    output logic [NrRows-1:0][NrCols-1:0][OutFmtWidth-1:0] acc_r_data_o
);
    
    // CEs pipeline delay handling: 
    localparam int unsigned CeDelay = get_total_delay(PipeCfg);
    logic [NrAccRegsWidth-1:0] z_sel_delayed;

    `AUTEUR_PIPE(z_sel_wb_pipe, CeDelay, logic [NrAccRegsWidth-1:0], yz_sel_i, z_sel_delayed, in_valid_i)
    
    // split data and scale
    logic [NrRows-1:0][NrIn-1:0][BaseInFmtWidth-1:0] x_data;
    logic [NrCols-1:0][NrIn-1:0][BaseInFmtWidth-1:0] w_data;
    logic [NrRows-1:0][NrBlocks-1:0][ScaleFmtWidth-1:0] x_scale;
    logic [NrCols-1:0][NrBlocks-1:0][ScaleFmtWidth-1:0] w_scale;

    for (genvar r = 0; r < NrRows; r++) begin : gen_x_split
        assign {x_scale[r], x_data[r]} = x_i[r];
    end
    for (genvar c = 0; c < NrCols; c++) begin : gen_w_split
        assign {w_scale[c], w_data[c]} = w_i[c];
    end


    // signals used to handle acc regs scoreboard status
    logic [NrRows-1:0][NrCols-1:0] ce_z_valid;
    assign z_valid_o = &ce_z_valid;
    assign z_sel_delayed_o = z_sel_delayed;

    // instantiate CEs and AccRegs

    for(genvar r = 0; r < NrRows ; r++) begin : gen_row
        logic [NrCols-1:0][OutFmtWidth-1:0] ce_y, ce_z;
                     
        auteur_ame_acc_regs #(
            .NrAccRegs  ( NrAccRegs  ),
            .NrCols     ( NrCols     ),
            .OutFmtWidth( OutFmtWidth)
        ) i_auteur_acc_regs (
            .clk_i  ( clk_i  ),
            .rst_ni ( rst_ni ),

            // interface to CEs
            .y_sel_i             ( yz_sel_i     ),
            .y_o                 ( ce_y         ),

            .z_valid_i           ( z_valid_o    ), 
            .z_sel_i             ( z_sel_delayed), // delayed explicitly
            .z_i                 ( ce_z         ), // delayed internally by CE

            // interface to MRF
            .acc_w_valid_i       ( acc_w_valid_i    ),
            .acc_zero_valid_i    ( acc_zero_valid_i ),
            .acc_sel_i           ( acc_sel_i        ),
            .acc_w_data_i        ( acc_w_data_i[r]  ),
            .acc_r_data_o        ( acc_r_data_o[r]  )
        );

        for(genvar c = 0; c < NrCols ; c++) begin : gen_col
            auteur_ce i_auteur_ce (
                .clk_i  ( clk_i  ),
                .rst_ni ( rst_ni ),

                .cfg_valid_i ( fmt_cfg_valid_i  ),
                .cfg_i       ( fmt_cfg_i        ),

                .in_valid_i     ( in_valid_i    ),
                .w_i            ( w_data[c]     ),
                .x_i            ( x_data[r]     ),
                
                .scale_valid_i  ( in_valid_i    ),
                .x_scale_i      ( x_scale[r]    ),
                .w_scale_i      ( w_scale[c]    ),

                .y_valid_i  ( in_valid_i ),
                .y_i        ( ce_y[c]    ),

                .z_valid_o  ( ce_z_valid[r][c] ),
                .z_o        ( ce_z[c]    )
            );
        end
    end
endmodule