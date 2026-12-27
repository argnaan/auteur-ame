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


// register write control and data  
logic [MemRDataWidth-1:0]            lsu_w_data_d, lsu_w_data_q;
logic [NrRows-1:0][RowDataWidth-1:0] mat_w_data_d, mat_w_data_q;
logic [NrMRegsWidth-1:0]             mat_sel_d, mat_sel_q;
logic                                mat_w_d, mat_w_q;
logic                                mat_zero_d, mat_zero_q;
assign lsu_w_data_d = lsu_w_data_i;
assign mat_w_data_d = mat_w_data_i;
assign mat_sel_d = mat_sel_i;
assign mat_w_d = mat_w_valid_i;
assign mat_zero_d = mat_zero_valid_i;

always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
        lsu_w_data_q <= '0;
        mat_w_data_q <= '0;
        mat_sel_q <= '0;
        mat_w_q <= 1'b0;
        mat_zero_q <= 1'b0;
    end else begin
        mat_w_q    <= mat_w_d;
        mat_zero_q <= mat_zero_d;

        if ( lsu_w_valid_i ) lsu_w_data_q <= lsu_w_data_d;
        if ( mat_w_valid_i ) mat_w_data_q <= mat_w_data_d;
        if ( mat_w_valid_i || mat_zero_valid_i ) mat_sel_q <= mat_sel_d;
    end
end

// Write logic
for (genvar m = 0; m < NrMRegs; m++) begin : gen_mrf_write
    
    // write enable signals: refers to current cycle (d) 
    logic wen_data_high, wen_data_low;
    logic wen_scale;
    logic mat_hit, lsu_hit;

    assign mat_hit = (mat_sel_d == m) && (mat_w_d || mat_zero_d);
    assign lsu_hit = (lsu_w_sel_i == m) && lsu_w_valid_i;
    
    assign wen_data_low  = mat_hit | (lsu_hit && (lsu_w_beat_i == 0));
    assign wen_data_high = mat_hit | (lsu_hit && (lsu_w_beat_i == 1));
    assign wen_scale     = mat_hit | (lsu_hit && (lsu_w_beat_i == 1));

    // write data: refers to previous cycle (q)
    logic [NrRows-1:0][RowDataWidth-1:0] wdata;
    logic [NrRows-1:0][RowScaleWidth-1:0] wscale;
    for(genvar r = 0; r < NrRows; r++) begin : gen_wdata
        assign wdata[r] = ( mat_sel_q == m && mat_w_q) ? mat_w_data_q[r] : 
                          ( mat_sel_q == m && mat_zero_q) ? '0 : 
                            lsu_w_data_q[(r % (NrRows/2))*RowDataWidth +: RowDataWidth];
        assign wscale[r] = ( mat_sel_q == m && (mat_w_q || mat_zero_q) ) ? '0 : 
                            lsu_w_data_q[NrRows/2*RowDataWidth + r*RowScaleWidth +: RowScaleWidth];
    end    
    logic mrf_low_clk;
    tc_clk_gating i_mfr_low_cg (
        .clk_i( clk_i ),
        .en_i ( wen_data_low ), 
        .test_en_i ( 1'b0 ),
        .clk_o( mrf_low_clk )
    );
    for(genvar r = 0; r < NrRows/2; r++) begin : gen_mreg_low
        always_latch begin
            if( mrf_low_clk ) mem[m][r][RowDataWidth-1:0] <= wdata[r];
        end
    end

    logic mrf_high_clk;
    tc_clk_gating i_mfr_high_cg (
        .clk_i( clk_i ),
        .en_i ( wen_data_high ),
        .test_en_i ( 1'b0 ),
        .clk_o( mrf_high_clk )
    );
    for(genvar r = NrRows/2; r < NrRows; r++) begin : gen_mreg_high
        always_latch begin
            if(mrf_high_clk) mem[m][r][RowDataWidth-1:0] <= wdata[r];
        end
    end
    
    logic mrf_scale_clk;
    tc_clk_gating i_mfr_scale_cg (
        .clk_i( clk_i ),
        .en_i ( wen_scale ),
        .test_en_i ( 1'b0 ),
        .clk_o( mrf_scale_clk )
    );
    for(genvar r = 0; r < NrRows; r++) begin : gen_mreg_scale
        always_latch begin
            if(mrf_scale_clk) mem[m][r][WideWordWidth-1:RowDataWidth] <= wscale[r];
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