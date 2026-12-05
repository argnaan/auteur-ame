// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani


module auteur_ame_mrf
#(
    parameter int unsigned NrMRegs = 16,           // AME_NUM_M_REGS
    parameter int unsigned NrRows = 4,             // AME_N
    parameter int unsigned RowDataWidth = 64,      // AME_N * AME_UNIT_DATATYPE_SIZE
    parameter int unsigned RowScaleWidth = 8,      // NrBlocks*scale_datatype_size
    parameter int unsigned MemWDataWidth = 128,    
    parameter int unsigned MemRDataWidth = 160,
    localparam int unsigned NrBeats = 2,           // DO NOT CHANGE
    localparam int unsigned WideWordWidth = RowDataWidth + RowScaleWidth,    
    localparam int unsigned WideWordWidthAcc = RowDataWidth,
    localparam int unsigned NrMRegsWidth = $clog2(NrMRegs)
)(
    input logic clk_i,
    input logic rst_ni,

    // Read port X
    input  logic [NrMRegsWidth-1:0]                 x_sel_i,
    output logic [NrRows-1:0][WideWordWidth-1:0]    x_data_o,
    
    // Read port W
    input  logic [NrMRegsWidth-1:0]                 w_sel_i,
    output logic [NrRows-1:0][WideWordWidth-1:0]    w_data_o,

    // Read/Write port for move and zero
    input  logic                                    mat_w_valid_i,
    input  logic                                    mat_zero_valid_i,       
    input  logic [NrMRegsWidth-1:0]                 mat_sel_i,
    input  logic [NrRows-1:0][WideWordWidthAcc-1:0] mat_w_data_i,
    output logic [NrRows-1:0][WideWordWidthAcc-1:0] mat_r_data_o,

    // Write port from LSU (load from memory)
    input logic                                 lsu_w_valid_i,
    input logic [$clog2(NrBeats)-1:0]           lsu_w_beat_i,
    input logic [NrMRegsWidth-1:0]              lsu_w_sel_i,
    input logic [MemRDataWidth-1:0]             lsu_w_data_i,

    // Read port to LSU  (store to memory)
    input logic                                 lsu_r_valid_i,
    input logic  [$clog2(NrBeats)-1:0]          lsu_r_beat_i,
    input logic  [NrMRegsWidth-1:0]             lsu_r_sel_i,
    output logic [MemWDataWidth-1:0]            lsu_r_data_o
);

localparam int unsigned RegWidth = NrRows*WideWordWidth;  // 288
localparam int unsigned RegDataWidth = NrRows*RowDataWidth;  // 256
localparam int unsigned RegScaleWidth = NrRows*RowScaleWidth;  // 32

// MEMORY 
logic [NrMRegs-1:0][NrRows-1:0][WideWordWidth-1:0] mem;

// Write logic
for (genvar m = 0; m < NrMRegs; m++) begin : gen_mrf_write
    
    logic [NrRows-1:0][RowDataWidth-1:0] wdata;
    logic [NrRows-1:0][RowScaleWidth-1:0] wscale;

    logic wen_data_high, wen_data_low;
    logic wen_scale;

    always_comb begin
        wdata = '0;
        wscale = '0;

        wen_data_high = 1'b0;
        wen_data_low = 1'b0;
        wen_scale = 1'b0;

        if ( mat_w_valid_i & mat_sel_i == m) begin
            wdata = mat_w_data_i;
            wen_data_low = 1'b1;
            wen_data_high = 1'b1;
        end 
        else if ( mat_zero_valid_i & mat_sel_i == m) begin
            wdata = '0;
            wscale = '0;
            wen_data_low = 1'b1;
            wen_data_high = 1'b1;
            wen_scale = 1'b1;
        end 
        else if ( lsu_w_valid_i & lsu_w_sel_i == m) begin
            if ( lsu_w_beat_i == 0) begin
                wdata[NrRows/2 -1:0] = lsu_w_data_i[MemRDataWidth-32-1:0]; 
                wen_data_low = 1'b1;
            end 
            else if ( lsu_w_beat_i == 1) begin
                wdata[NrRows-1:NrRows/2] = lsu_w_data_i[MemRDataWidth-RegScaleWidth -1:0]; 
                wscale = lsu_w_data_i[MemRDataWidth-1:MemRDataWidth-RegScaleWidth];        
                wen_data_high = 1'b1;
                wen_scale = 1'b1;
            end
        end
    end

    for(genvar r = 0; r < NrRows/2; r++) begin : gen_mreg_low
        always_latch begin
            if(wen_data_low) mem[m][r][RowDataWidth-1:0] <= wdata[r];
            if(wen_scale) mem[m][r][WideWordWidth-1: RowDataWidth] <= wscale[r];
        end
    end
    for(genvar r = NrRows/2; r < NrRows; r++) begin : gen_mreg_high
        always_latch begin
            if(wen_data_high) mem[m][r][RowDataWidth-1:0] <= wdata[r];
            if(wen_scale) mem[m][r][WideWordWidth-1: RowDataWidth] <= wscale[r];
        end
    end
end

// read logic
assign x_data_o = mem[x_sel_i];
assign w_data_o = mem[w_sel_i];

for (genvar r = 0; r < NrRows; r++) begin
    assign mat_r_data_o[r] = mem[mat_sel_i][r][RowDataWidth-1:0];
end

localparam int unsigned RowsPerBeat = NrRows/NrBeats;
for (genvar i = 0; i < RowsPerBeat; i++) begin
    assign lsu_r_data_o[i*RowDataWidth +: RowDataWidth] = mem[lsu_r_sel_i][RowsPerBeat * lsu_r_beat_i + i][RowDataWidth-1:0];
end

assert property (@(posedge clk_i) disable iff (!rst_ni)
    !(mat_w_valid_i && mat_zero_valid_i))
    else $error("MRF conflict move/zero");
assert property (@(posedge clk_i) disable iff (!rst_ni)
    !((mat_w_valid_i || mat_zero_valid_i) && lsu_w_valid_i && mat_sel_i == lsu_w_sel_i))
    else $error("MRF: conflict mat/lsu in m%0d", mat_sel_i);

endmodule