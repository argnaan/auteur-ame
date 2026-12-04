// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani

`include "hci_helpers.svh"

module auteur_ame_lsu
    import auteur_ame_pkg::*;
    import hci_package::*;
#(   
    parameter int unsigned FifoDepth = 2,
    parameter int unsigned NrBeats = 2, // FIXED, Do not change

    parameter int unsigned MRegDataWidth = AME_N*AME_N*AME_UDSZ,
    parameter int unsigned MRegScaleWidth = AME_N * 
                                            (AME_N * AME_UDSZ / auteur_dtypes::BaseElementWidth) / auteur_dtypes::BlockSize  *
                                            auteur_dtypes::ScaleWidth, // = 32 bit
    localparam int unsigned MRegWidth = MRegDataWidth + MRegScaleWidth,
    parameter int unsigned MemRDataWidth = ((MRegWidth / NrBeats + 31) / 32) * 32, // 160  bit
    parameter int unsigned MemWDataWidth = MRegDataWidth / NrBeats,           // 128  bit
    parameter hci_size_parameter_t `HCI_SIZE_PARAM(tcdm) = '0
)(
    input clk_i,
    input rst_ni,

    // control interface
    input  logic         lsu_ctrl_valid_i,
    output logic         lsu_ctrl_load_ready_o,
    output logic         lsu_ctrl_store_ready_o,
    input  lsu_ctrl_t    lsu_ctrl_i,

    output logic                    load_done_valid_o,
    output logic [NrMRegsWidth-1:0] load_done_sel_o,
    output logic                    store_done_valid_o,
    output logic [NrMRegsWidth-1:0] store_done_sel_o,

    // memory interface
    hci_core_intf.initiator tcdm,

    // MRF interface
    output logic                        mrf_w_valid_o,
    output logic [$clog2(NrBeats)-1:0]  mrf_w_beat_o,
    output logic [NrMRegsWidth-1:0]     mrf_w_sel_o,
    output logic [MemRDataWidth-1:0]    mrf_w_data_o,

    output logic                        mrf_r_valid_o,
    output logic [$clog2(NrBeats)-1:0]  mrf_r_beat_o,
    output logic [$clog2(NrMRegs)-1:0]  mrf_r_sel_o,
    input  logic [MemWDataWidth-1:0]    mrf_r_data_i
);

// Address stream:
hwpe_stream_intf_stream #(
    .DATA_WIDTH(AddrWidth)
) load_addr (
    .clk(clk_i)
);

hwpe_stream_intf_stream #(
    .DATA_WIDTH(AddrWidth)
) store_addr (
    .clk(clk_i)
);

localparam hci_size_parameter_t `HCI_SIZE_PARAM(tcdm_mux_in) = `HCI_SIZE_PARAM(tcdm);
`HCI_INTF_ARRAY(tcdm_mux_in, clk_i, 0:1)


// MRF control stream:
localparam type mrf_ctrl_t = struct packed {
    logic [1:0]                 misalignment;
    logic [$clog2(NrBeats)-1:0] beat;
    logic [$clog2(NrMRegs)-1:0] sel;
};

mrf_ctrl_t mrf_ctrl_load_push, mrf_ctrl_load_pop;
mrf_ctrl_t mrf_ctrl_store_push, mrf_ctrl_store_pop;

logic mrf_ctrl_load_fifo_full, mrf_ctrl_load_fifo_empty;
logic mrf_ctrl_store_fifo_full, mrf_ctrl_store_fifo_empty;


// mini address-generator:
logic [$clog2(NrBeats)-1:0] load_beat_cnt_d, load_beat_cnt_q;
logic [$clog2(NrBeats)-1:0] store_beat_cnt_d, store_beat_cnt_q;

always_ff @( posedge clk_i or negedge rst_ni ) begin : beat_counter_sequential
    if ( !rst_ni ) begin
        load_beat_cnt_q <= '0;
        store_beat_cnt_q <= '0;
    end else begin
        load_beat_cnt_q <= load_beat_cnt_d;
        store_beat_cnt_q <= store_beat_cnt_d;
    end
end

always_comb begin : beat_counter_comb
    load_beat_cnt_d = load_beat_cnt_q;
    store_beat_cnt_d = store_beat_cnt_q;

    if ( load_addr.valid && load_addr.ready ) begin
        load_beat_cnt_d = ( load_beat_cnt_q == NrBeats-1 ) ? '0 : load_beat_cnt_q + 1;
    end

    if ( store_addr.valid && store_addr.ready ) begin
        store_beat_cnt_d = ( store_beat_cnt_q == NrBeats-1 ) ? '0 : store_beat_cnt_q + 1;     
    end
end

assign load_addr.valid = (load_beat_cnt_q != 'b0 ||
                         lsu_ctrl_valid_i && lsu_ctrl_i.load_or_store == 1'b0 ) &&
                         ~mrf_ctrl_load_fifo_full;
assign load_addr.data  = ({lsu_ctrl_i.addr[AddrWidth-1:2], 2'b0}) + load_beat_cnt_q * (MemRDataWidth / 8);
assign load_addr.strb  = '1;

assign store_addr.valid = (store_beat_cnt_q != 'b0 ||
                          lsu_ctrl_valid_i && lsu_ctrl_i.load_or_store == 1'b1) &&
                          ~mrf_ctrl_store_fifo_full;
assign store_addr.data  = lsu_ctrl_i.addr + store_beat_cnt_q * (MemWDataWidth / 8);
assign store_addr.strb = '1;


// data stream:
hwpe_stream_intf_stream #(
    .DATA_WIDTH(MemRDataWidth)
) load_data (
    .clk(clk_i)
);

hwpe_stream_intf_stream #(
    .DATA_WIDTH(MemWDataWidth)
) store_data (
    .clk(clk_i)
);


// Sink and source  modules
hci_core_source_ext_addr 
#(
    .MISALIGNED_ACCESSES    ( 1'b0      ), // we handle misaligned access in the LSU
    .ADDR_WIDTH             ( AddrWidth ),
    .ADDR_FIFO_DEPTH        ( FifoDepth ),
    .`HCI_SIZE_PARAM(tcdm) ( `HCI_SIZE_PARAM(tcdm_mux_in) )
) hci_core_source_ext_addr_i (
    .clk_i  (clk_i),
    .rst_ni (rst_ni),
    .test_mode_i( 1'b0 ),
    .clear_i    ( 1'b0 ),
    .enable_i   ( 1'b1 ),

    .addr   ( load_addr ),
    .stream ( load_data ),

    .tcdm   ( tcdm_mux_in[0] )
);

hci_core_sink_ext_addr
#(
    .MISALIGNED_ACCESSES    ( 1'b1      ),
    .ADDR_WIDTH             ( AddrWidth ),
    .ADDR_FIFO_DEPTH        ( FifoDepth ),
    .`HCI_SIZE_PARAM(tcdm) ( `HCI_SIZE_PARAM(tcdm_mux_in) )
) hci_core_sink_ext_addr_i (
    .clk_i  (clk_i),
    .rst_ni (rst_ni),
    .test_mode_i( 1'b0 ),
    .clear_i    ( 1'b0 ),
    .enable_i   ( 1'b1 ),

    .addr   ( store_addr ),
    .stream ( store_data ),

    .tcdm   ( tcdm_mux_in[1] ),
    .flags_o (      )
);

// HCI MUX
hci_core_mux_ooo #(
    .NB_CHAN  (2),
    .`HCI_SIZE_PARAM(out) ( `HCI_SIZE_PARAM(tcdm) )
) hci_core_mux_ooo_i (
    .clk_i  ( clk_i ),
    .rst_ni ( rst_ni ),
    .clear_i    ( 1'b0 ),

    .priority_force_i ( 1'b0 ),
    .priority_i       ( 'b0  ),

    .in ( tcdm_mux_in ),
    .out( tcdm )
);

assign mrf_ctrl_load_push = '{
    misalignment: lsu_ctrl_i.addr[1:0],
    beat        : load_beat_cnt_q,
    sel         : lsu_ctrl_i.mat_sel
};

assign mrf_ctrl_store_push = '{
    misalignment: 'b0             ,
    beat        : store_beat_cnt_q,
    sel         : lsu_ctrl_i.mat_sel  
};


// MRF control fifo

fifo_v3 #(
    .FALL_THROUGH ( 1'b1 ),
    .DEPTH        ( FifoDepth ),
    .dtype        ( mrf_ctrl_t )
) mrf_ctrl_load_fifo (
    .clk_i  ( clk_i ),
    .rst_ni ( rst_ni ),
    .flush_i( 1'b0 ),
    .testmode_i( 1'b0 ),

    .full_o ( mrf_ctrl_load_fifo_full   ),
    .empty_o( mrf_ctrl_load_fifo_empty  ),
    .usage_o( ),

    .data_i ( mrf_ctrl_load_push ),
    .push_i ( load_addr.valid & load_addr.ready & ~mrf_ctrl_load_fifo_full),

    .data_o ( mrf_ctrl_load_pop ),
    .pop_i  ( ~mrf_ctrl_load_fifo_empty & load_data.valid & load_data.ready )
);

fifo_v3 #(
    .FALL_THROUGH ( 1'b1 ),
    .DEPTH        ( FifoDepth ),
    .dtype        ( mrf_ctrl_t )
) mrf_ctrl_store_fifo (
    .clk_i  ( clk_i ),
    .rst_ni ( rst_ni ),
    .flush_i( 1'b0 ),
    .testmode_i( 1'b0 ),

    .full_o ( mrf_ctrl_store_fifo_full  ),
    .empty_o( mrf_ctrl_store_fifo_empty ),
    .usage_o( ),

    .data_i ( mrf_ctrl_store_push),
    .push_i ( store_addr.valid & store_addr.ready & ~mrf_ctrl_store_fifo_full ),

    .data_o ( mrf_ctrl_store_pop ),
    .pop_i  ( ~mrf_ctrl_store_fifo_empty & store_data.valid & store_data.ready )
);


// alignement logic
logic [MemRDataWidth-1:0] mrf_w_data_aligned;
logic [31:0] buffered_data;

always_ff @( posedge clk_i or negedge rst_ni ) begin: buffered_data_aligner
    if ( !rst_ni ) buffered_data <= '0;
    else if ( mrf_ctrl_load_pop.beat == 0 & load_data.valid & load_data.ready) 
        buffered_data <= load_data.data[MemRDataWidth-1:MemRDataWidth-32];
end

assign mrf_w_data_aligned = mrf_ctrl_load_pop.beat == 0 ? 
                            load_data.data >> (mrf_ctrl_load_pop.misalignment * 8) :
                           {load_data.data, buffered_data} >> (mrf_ctrl_load_pop.misalignment * 8); 

// outputs logic

// MRF interface
assign mrf_w_valid_o = load_data.valid;
assign mrf_w_beat_o  = mrf_ctrl_load_pop.beat;
assign mrf_w_sel_o   = mrf_ctrl_load_pop.sel;
assign mrf_w_data_o  = mrf_w_data_aligned;

assign mrf_r_valid_o = ~mrf_ctrl_store_fifo_empty; // passthrough fifo
assign mrf_r_beat_o  = mrf_ctrl_store_pop.beat;
assign mrf_r_sel_o   = mrf_ctrl_store_pop.sel;

assign load_data.ready = 1'b1; // we assume the MRF can always accept data

assign store_data.valid = ~mrf_ctrl_store_fifo_empty; // passthrough fifo
assign store_data.data  = mrf_r_data_i;
assign store_data.strb = '1;

// register status signals
assign load_done_valid_o  =  load_data.valid & load_data.ready &
                            (mrf_ctrl_load_pop.beat == NrBeats-1);
assign load_done_sel_o    = mrf_ctrl_load_pop.sel;

assign store_done_valid_o = store_data.valid & store_data.ready & 
                            (mrf_ctrl_store_pop.beat == NrBeats-1);
assign store_done_sel_o   = mrf_ctrl_store_pop.sel;

// LSU control signals
assign lsu_ctrl_load_ready_o =  ~mrf_ctrl_load_fifo_full & 
                                load_addr.ready &
                                load_beat_cnt_q == NrBeats-1;
assign lsu_ctrl_store_ready_o = ~mrf_ctrl_store_fifo_full & 
                                store_addr.ready &
                                store_beat_cnt_q == NrBeats-1;


endmodule // auteur_ame_lsu