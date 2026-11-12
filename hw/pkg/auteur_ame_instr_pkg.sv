// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani

// Instruction encoding for implemented AME instructions.

package auteur_ame_instr_pkg;

    // constant in all AME instructions
    localparam logic [6:0] AME_OPCODE = 7'b0101011; // CUSTOM-1 (0x2B) 
    localparam logic [2:0] AME_FUNCT3 = 3'b000; 

    localparam logic [31:0] ASETTYP     = {7'b1010001, 5'b00001, 5'b?????, AME_FUNCT3, 5'b?????, AME_OPCODE};
    localparam logic [31:0] MSETTYP     = {7'b1010001, 5'b00011, 5'b?????, AME_FUNCT3, 5'b?????, AME_OPCODE};
    localparam logic [31:0] MZERO_2D_ACC= {7'b1010011, 5'b00000, 5'b00000, AME_FUNCT3, 5'b?????, AME_OPCODE};
    localparam logic [31:0] MZERO_2D_M  = {7'b1010011, 5'b00000, 5'b00001, AME_FUNCT3, 5'b?????, AME_OPCODE};
    localparam logic [31:0] MLS_1R      = {7'b1010001, 5'b10110, 5'b?????, AME_FUNCT3, 5'b?????, AME_OPCODE};
    localparam logic [31:0] MSS_1R      = {7'b1010001, 5'b11001, 5'b?????, AME_FUNCT3, 5'b?????, AME_OPCODE};
    localparam logic [31:0] MMOV_A_M    = {7'b1010001, 5'b11101, 5'b?????, AME_FUNCT3, 5'b?????, AME_OPCODE};
    localparam logic [31:0] MMOV_M_A    = {7'b1010001, 5'b11100, 5'b?????, AME_FUNCT3, 5'b?????, AME_OPCODE};
    localparam logic [31:0] MMULBTACC_2D= {7'b1001111, 5'b?????, 5'b?????, AME_FUNCT3, 5'b?????, AME_OPCODE};

    // custom CSR address:
    localparam logic [11:0] CSR_AMENLEN   = 12'hCC0;
    localparam logic [11:0] CSR_AMEUDSZ   = 12'hCC1;
    // localparam logic [11:0] CSR_AMESTYPE  = 12'hCC2;
    // localparam logic [11:0] CSR_AMEOWN    = 12'hCC3;
    // localparam logic [11:0] CSR_AMEFFLAGS = 12'hCC4;
    // localparam logic [11:0] CSR_AMEXSAT   = 12'hCC5;
    // localparam logic [11:0] CSR_AMESTATUS = 12'h800;

    localparam logic [6:0] SYSTEM_OPCODE = 7'b1110011; // SYSTEM (0x73)
    localparam logic [2:0] FUNCT3_CSRRS = 3'b010;
    
    // cssr instruction encoding
    //                              csr address         rs1       funct3         rd        opcode 
    localparam logic [31:0] CSSR = {12'b????_????_????, 5'b00000, FUNCT3_CSRRS , 5'b?????, SYSTEM_OPCODE};
endpackage