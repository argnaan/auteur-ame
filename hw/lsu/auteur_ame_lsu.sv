// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani


module auteur_ame_lsu
    import auteur_ame_pkg::lsu_control_t;
#(
    parameter unsigned int MEM_DATA_WIDTH = 160

)(
    input clk_i,
    input rst_ni,

    input logic lsu_controL_valid_i,
    input lsu_control_t lsu_control_i,
);



endmodule // auteur_ame_lsu