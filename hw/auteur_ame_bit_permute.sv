// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani

module auteur_ame_bit_permute #(
    parameter bit          Bypass = 0,
    parameter int unsigned NrChunks = 4,
    parameter int unsigned ChunkWidth = 16,
    parameter int unsigned NrBlocks = 1,
    parameter int unsigned ScaleWidth   = auteur_dtypes::ScaleWidth,
    parameter int unsigned NrInFormats  = auteur_dtypes::NrElementTypes,
    parameter int unsigned NrScaleFormats = auteur_dtypes::NrScaleTypes
)(
    input logic [NrChunks-1:0][ChunkWidth-1:0]  data_i,
    input logic [$clog2(NrInFormats)-1:0]       in_fmt_i,
    output logic [NrChunks-1:0][ChunkWidth-1:0] data_o,

    input logic [NrBlocks-1:0][ScaleWidth-1:0]  scale_i,
    input logic [$clog2(NrScaleFormats)-1:0]    scale_fmt_i,
    output logic [NrBlocks-1:0][ScaleWidth-1:0] scale_o       
);

if( Bypass ) begin : gen_bypass
    assign data_o = data_i;
    assign scale_o = scale_i;
end
else begin : gen_permute
    logic [NrInFormats-1:0][NrChunks-1:0][ChunkWidth-1:0]       data_perm;
    logic [NrScaleFormats-1:0][NrBlocks-1:0][ScaleWidth-1:0]    scale_perm;

    for (genvar f = 0; f < NrInFormats; f++) begin : gen_fmt
        for (genvar p = 0; p < NrChunks; p++) begin : gen_chunk
            for (genvar b = 0; b < ChunkWidth; b++) begin : gen_bit
                assign data_perm[f][p][auteur_encodings::ElementEncodingMap[auteur_encodings::ElementDecodingMap[f][b]][f]] = data_i[p][b];
            end
        end
    end
    for (genvar f = 0; f < NrScaleFormats; f++) begin : gen_sfmt
        for (genvar p = 0; p < NrBlocks; p++) begin : gen_sblock
            for (genvar b = 0; b < ScaleWidth; b++) begin : gen_sbit
                assign scale_perm[f][p][auteur_encodings::ScaleEncodingMap[auteur_encodings::ScaleDecodingMap[f][b]][f]] = scale_i[p][b];
            end
        end
    end

    assign data_o  = data_perm[in_fmt_i];
    assign scale_o = scale_perm[scale_fmt_i];
end
endmodule
