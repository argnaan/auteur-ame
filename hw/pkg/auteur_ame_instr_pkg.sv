// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani

// Instruction encoding for implemented AME instructions.

package auteur_ame_instr_pkg;

    // constant in all AME instructions
    localparam logic [6:0] AME_OPCODE = 7'b0101011; // CUSTOM-1 (0x2B) 
    localparam logic [2:0] AME_FUNCT3 = 3'b000; 

    // AME INSTRUCTION ENCODINGS
    localparam logic [31:0] ASETTYP     = {7'b1010001, 5'b00001, 5'b?????, AME_FUNCT3, 5'b?????, AME_OPCODE};
    localparam logic [31:0] MSETTYP     = {7'b1010001, 5'b00011, 5'b?????, AME_FUNCT3, 5'b?????, AME_OPCODE};
    localparam logic [31:0] MZERO_2D_ACC= {7'b1010011, 5'b00000, 5'b00000, AME_FUNCT3, 5'b?????, AME_OPCODE};
    localparam logic [31:0] MZERO_2D_M  = {7'b1010011, 5'b00000, 5'b00001, AME_FUNCT3, 5'b?????, AME_OPCODE};
    localparam logic [31:0] MLS_1R      = {7'b1010001, 5'b10110, 5'b?????, AME_FUNCT3, 5'b?????, AME_OPCODE};
    localparam logic [31:0] MSS_1R      = {7'b1010001, 5'b11001, 5'b?????, AME_FUNCT3, 5'b?????, AME_OPCODE};
    localparam logic [31:0] MMOV_A_M    = {7'b1010001, 5'b11101, 5'b?????, AME_FUNCT3, 5'b?????, AME_OPCODE};
    localparam logic [31:0] MMOV_M_A    = {7'b1010001, 5'b11100, 5'b?????, AME_FUNCT3, 5'b?????, AME_OPCODE};
    localparam logic [31:0] MMULBTACC_2D= {7'b1001111, 5'b?????, 5'b?????, AME_FUNCT3, 5'b?????, AME_OPCODE};

    // CUSTOM CSR
    localparam logic [11:0] CSR_AMENLEN   = 12'hCC0;
    localparam logic [11:0] CSR_AMEUDSZ   = 12'hCC1;
    // localparam logic [11:0] CSR_AMESTYPE  = 12'hCC2;
    // localparam logic [11:0] CSR_AMEOWN    = 12'hCC3;
    // localparam logic [11:0] CSR_AMEFFLAGS = 12'hCC4;
    // localparam logic [11:0] CSR_AMEXSAT   = 12'hCC5;
    localparam logic [11:0] CSR_AMESTATUS = 12'h800;

    localparam logic [6:0] SYSTEM_OPCODE = 7'b1110011; // SYSTEM (0x73)
    localparam logic [2:0] FUNCT3_CSRRS = 3'b010;
    localparam logic [2:0] FUNCT3_CSRRW = 3'b001;
    
    // csrr instruction encoding
    //                              csr address         rs1       funct3         rd        opcode 
    localparam logic [31:0] CSRR = {12'b????_????_????, 5'b00000, FUNCT3_CSRRS , 5'b?????, SYSTEM_OPCODE};
    localparam logic [31:0] CSRW = {12'b????_????_????, 5'b?????, FUNCT3_CSRRW , 5'b00000, SYSTEM_OPCODE};



    // Supported datatypes AME encoding:
    
    // standard integer datatype formats
    //                                       31    30     29  28:27               26:9            8     7:0
    //                                    custom  signed  sat   rnd            reserved          int    size 
    // localparam logic [31:0] ENC_INT4     = {1'b0, 1'b1,  1'b0, 2'b??, 18'b00_0000_0000_0000_0000, 1'b0, 8'b00000100};
    // localparam logic [31:0] ENC_INT8     = {1'b0, 1'b1,  1'b0, 2'b??, 18'b00_0000_0000_0000_0000, 1'b0, 8'b00001000};
    // localparam logic [31:0] ENC_INT16    = {1'b0, 1'b1,  1'b0, 2'b??, 18'b00_0000_0000_0000_0000, 1'b0, 8'b00010000};

    // standard floating point datatype formats
    //                                        31     30:26    25:22   21      20        19:9          8     7:0
    //                                    custom     exp_w     rnd   inf   denorm      reserved       FP    size
    localparam logic [31:0] ENC_FP16     = {1'b0, 5'b00101, 4'b????, 1'b1, 1'b1, 11'b000_0000_0000, 1'b1, 8'b00010000};
    localparam logic [31:0] ENC_BF16     = {1'b0, 5'b01000, 4'b????, 1'b1, 1'b1, 11'b000_0000_0000, 1'b1, 8'b00010000};
    localparam logic [31:0] ENC_FP32     = {1'b0, 5'b01000, 4'b????, 1'b1, 1'b1, 11'b000_0000_0000, 1'b1, 8'b00100000};
    localparam logic [31:0] ENC_FP8_E4M3 = {1'b0, 5'b00100, 4'b????, 1'b0, 1'b1, 11'b000_0000_0000, 1'b1, 8'b00001000};
    localparam logic [31:0] ENC_FP8_E5M2 = {1'b0, 5'b00101, 4'b????, 1'b1, 1'b1, 11'b000_0000_0000, 1'b1, 8'b00001000};
    localparam logic [31:0] ENC_FP4      = {1'b1, 5'b00010, 4'b????, 1'b0, 1'b1, 11'b000_0000_0000, 1'b1, 8'b00000100};

    // block-scaled datatype formats (BOSC proposed-like encoding)
    // https://lists.riscv.org/g/tech-attached-matrix-extension/attachment/943/0
    /*  S: ScaleEnable [19]
            0 = ordinary compute
            1 = use block scales
        B: Block size [18:17]  --> modified with respect to the original BOSC proposal  
            00 = 8; 
            01 = 16;
            10 = 32;
            11 = reserved
        F: Scale format [16:15]
            00 = E8M0
            01 = E4M3           --> addition with respect to the original BOSC proposal to support NVFP4 
            10 / 11 = reserved
    */
    // Block size in bits here is always 64 bits, so 16 for 4 bit element, 8 for 8 bit element. 
    // For standard MXFP4 scales have to be replicated in software
    //                                          31       30:26    25:22   21   20    19  18:17  16:15      14:9       8     7:0
    //                                      custom     exp_w     rnd   inf  denorm    S     B      F     reserved    FP     size
    localparam logic [31:0] ENC_MXFP8_E5M2 = {1'b1, 5'b00101, 4'b????, 1'b1, 1'b1, 1'b1, 2'b00, 2'b00, 6'b000000, 1'b1, 8'b00001000};
    localparam logic [31:0] ENC_MXFP8_E4M3 = {1'b1, 5'b00100, 4'b????, 1'b0, 1'b1, 1'b1, 2'b00, 2'b00, 6'b000000, 1'b1, 8'b00001000};
    localparam logic [31:0] ENC_MXFP4      = {1'b1, 5'b00010, 4'b????, 1'b0, 1'b1, 1'b1, 2'b01, 2'b00, 6'b000000, 1'b1, 8'b00000100};
    localparam logic [31:0] ENC_NVFP4      = {1'b1, 5'b00010, 4'b????, 1'b0, 1'b1, 1'b1, 2'b01, 2'b01, 6'b000000, 1'b1, 8'b00000100};

endpackage