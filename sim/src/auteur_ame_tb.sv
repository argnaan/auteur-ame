// Copyright 2023 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51
//
// Yvan Tortorella <yvan.tortorella@unibo.it>
//
//
// Edited by: Andrea Argnani.
// Adapted from RedMule testbench to test the Auteur-AME accelerator

`include "hci_helpers.svh"

timeunit 1ps; timeprecision 1ps;

module auteur_ame_tb
  import auteur_ame_pkg::*;
  import hci_package::*;
#(
  parameter TCP = 1.0ns, // clock period, 1 GHz clock
  parameter TA  = 0.2ns, // application time
  parameter TT  = 0.8ns  // test time
)(
  input logic clk_i,
  input logic rst_ni,
  input logic fetch_enable_i
);

  // parameters
  localparam int unsigned PROB_STALL = 0;
  localparam int unsigned NC = 1;
  localparam int unsigned ID = 10;
  localparam int unsigned DW = auteur_ame_pkg::MemRDataWidth;
  localparam int unsigned MP = DW/32;
  localparam int unsigned MEMORY_SIZE = 192*1024;
  localparam int unsigned STACK_MEMORY_SIZE = 192*1024;
  localparam int unsigned PULP_XPULP = 0;      // Do not use XPULP. Its instruction space collides with the AME one 
  localparam int unsigned FPU = 0;
  localparam int unsigned PULP_ZFINX = 0;
  localparam logic [31:0] BASE_ADDR = 32'h1c000000;
  localparam logic [31:0] HWPE_ADDR_BASE_BIT = 20;

  localparam logic [31:0] RESULT_ADDR   = 32'h80000000;
  localparam logic [31:0] PRINT_ADDR    = 32'h80000004;

  localparam string DEFAULT_STIM_INSTR = "../../sw/build/stim_instr.txt";
  localparam string DEFAULT_STIM_DATA  = "../../sw/build/stim_data.txt";

  localparam hci_package::hci_size_parameter_t `HCI_SIZE_PARAM(auteur_ame_tcdm_with_id) = '{
    DW:  auteur_ame_pkg::MemRDataWidth,
    AW:  auteur_ame_pkg::AddrWidth,
    BW:  hci_package::DEFAULT_BW,
    UW:  hci_package::DEFAULT_UW,
    IW:  2,
    EW:  hci_package::DEFAULT_EW,
    EHW: hci_package::DEFAULT_EHW
  };
  

  localparam hci_package::hci_size_parameter_t `HCI_SIZE_PARAM(auteur_ame_tcdm) = '{
    DW:  auteur_ame_pkg::MemRDataWidth,
    AW:  auteur_ame_pkg::AddrWidth,
    BW:  hci_package::DEFAULT_BW,
    UW:  hci_package::DEFAULT_UW,
    IW:  0,
    EW:  hci_package::DEFAULT_EW,
    EHW: hci_package::DEFAULT_EHW
  };

  `HCI_INTF(auteur_ame_tcdm_with_id, clk_i);
  `HCI_INTF(auteur_ame_tcdm, clk_i);

  // global signals
  string stim_instr, stim_data;
  logic test_mode;
  logic [31:0] core_boot_addr;

  hwpe_stream_intf_tcdm instr[0:0]  (.clk(clk_i));
  hwpe_stream_intf_tcdm stack[0:0]  (.clk(clk_i));
  hwpe_stream_intf_tcdm tcdm [MP:0] (.clk(clk_i));

  logic [MP-1:0]       tcdm_req;
  logic [MP-1:0]       tcdm_gnt;
  logic [MP-1:0][31:0] tcdm_add;
  logic [MP-1:0]       tcdm_wen;
  logic [MP-1:0][3:0]  tcdm_be;
  logic [MP-1:0][31:0] tcdm_data;
  logic [MP-1:0]       tcdm_r_valid;
  logic                tcdm_r_opc;
  logic                tcdm_r_user;
   
  logic          periph_req;
  logic          periph_gnt;
  logic [31:0]   periph_add;
  logic          periph_wen;
  logic [3:0]    periph_be;
  logic [31:0]   periph_data;
  logic [ID-1:0] periph_id;
  logic [31:0]   periph_r_data;
  logic          periph_r_valid;
  logic [ID-1:0] periph_r_id;

  logic          core_instr_req;
  logic          core_instr_gnt;
  logic          core_instr_rvalid;
  logic [31:0]   core_instr_addr;
  logic [31:0]   core_instr_rdata;

  logic          core_data_req;
  logic          core_data_gnt;
  logic          core_data_rvalid;
  logic          core_data_we;
  logic [3:0]    core_data_be;
  logic [31:0]   core_data_addr;
  logic [31:0]   core_data_wdata;
  logic [31:0]   core_data_rdata;
  logic          core_data_err;
  logic          core_sleep;


  // bindings
  always_comb begin : bind_periph
    periph_req     = '0;
    periph_add     = core_data_addr;
    periph_wen     = ~core_data_we;
    periph_be      = core_data_be;
    periph_data    = core_data_wdata;
    periph_id      = '0;
    periph_r_valid = '0;
  end

  always_comb begin : bind_instrs
    instr[0].req  = core_instr_req;
    instr[0].add  = core_instr_addr;
    instr[0].wen  = 1'b1;
    instr[0].be   = '0;
    instr[0].data = '0;
    core_instr_gnt   = instr[0].gnt;
    core_instr_rvalid = instr[0].r_valid;
    core_instr_rdata  = instr[0].r_data;
  end

  always_comb begin : bind_stack
    stack[0].req  = core_data_req & (core_data_addr[31:24] == '0) &
                    ~core_data_addr[HWPE_ADDR_BASE_BIT];
    stack[0].add  = core_data_addr;
    stack[0].wen  = ~core_data_we;
    stack[0].be   = core_data_be;
    stack[0].data = core_data_wdata;
  end

  logic other_r_valid;
  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (~rst_ni)
      other_r_valid <= '0;
    else
      other_r_valid <= core_data_req & (core_data_addr[31:24] == 8'h80);
  end

  for(genvar ii=0; ii<MP; ii++) begin : tcdm_binding
    assign tcdm[ii].req  = auteur_ame_tcdm.req;
    assign tcdm[ii].add  = auteur_ame_tcdm.add + ii*4;
    assign tcdm[ii].wen  = auteur_ame_tcdm.wen;
    assign tcdm[ii].be   = auteur_ame_tcdm.be[(ii+1)*4-1:ii*4];
    assign tcdm[ii].data = auteur_ame_tcdm.data[(ii+1)*32-1:ii*32];
    assign tcdm_gnt[ii]     = tcdm[ii].gnt;
    assign tcdm_r_valid[ii] = tcdm[ii].r_valid;
    assign auteur_ame_tcdm.r_data[ii*32 +: 32] = tcdm[ii].r_data;
  end
  assign auteur_ame_tcdm.gnt     = &tcdm_gnt;
  assign auteur_ame_tcdm.r_valid = &tcdm_r_valid;
  assign auteur_ame_tcdm.r_opc   = '0;
  assign auteur_ame_tcdm.r_user  = '0;
  assign auteur_ame_tcdm.r_ecc = '0;

  assign tcdm[MP].req  = core_data_req &
                         (core_data_addr[31:24] != '0) &
                         (core_data_addr[31:24] != 8'h80) &
                         ~core_data_addr[HWPE_ADDR_BASE_BIT];
  assign tcdm[MP].add  = core_data_addr;
  assign tcdm[MP].wen  = ~core_data_we;
  assign tcdm[MP].be   = core_data_be;
  assign tcdm[MP].data = core_data_wdata;

  assign core_data_gnt =     periph_req ?
                             periph_gnt : stack[0].req ?
                                          stack[0].gnt : tcdm[MP].req ?
                                                         tcdm[MP].gnt : '1;

  assign core_data_rdata =    periph_r_valid   ? periph_r_data    :
                              stack[0].r_valid ? stack[0].r_data  :
                                                 tcdm[MP].r_valid ? tcdm[MP].r_data : '0;
  assign core_data_rvalid =    periph_r_valid   |
                               stack[0].r_valid |
                               tcdm[MP].r_valid |
                               other_r_valid    ;

  hci_core_r_id_filter #(
  .`HCI_SIZE_PARAM(tcdm_target) ( `HCI_SIZE_PARAM(auteur_ame_tcdm_with_id) )
) i_r_id_filter (
  .clk_i          ( clk_i                    ),
  .rst_ni         ( rst_ni                   ),
  .clear_i        ( 1'b0                     ),
  .enable_i       ( 1'b1                     ),
  .tcdm_target    ( auteur_ame_tcdm_with_id  ),
  .tcdm_initiator ( auteur_ame_tcdm          )
);

  tb_dummy_memory  #(
    .MP             ( MP + 1        ),
    .MEMORY_SIZE    ( MEMORY_SIZE   ),
    .BASE_ADDR      ( 32'h1c010000  ),
    .PROB_STALL     ( PROB_STALL    ),
    .TCP            ( TCP           ),
    .TA             ( TA            ),
    .TT             ( TT            )
  ) i_dummy_dmemory (
    .clk_i          ( clk_i         ),
    .rst_ni         ( rst_ni        ),
    .clk_delayed_i  ( '0            ),
    .randomize_i    ( 1'b0          ),
    .enable_i       ( 1'b1          ),
    .stallable_i    ( 1'b1          ),
    .tcdm           ( tcdm          )
  );

  tb_dummy_memory  #(
    .MP             ( 1           ),
    .MEMORY_SIZE    ( MEMORY_SIZE ),
    .BASE_ADDR      ( BASE_ADDR   ),
    .PROB_STALL     ( 0           ),
    .TCP            ( TCP         ),
    .TA             ( TA          ),
    .TT             ( TT          )
  ) i_dummy_imemory (
    .clk_i          ( clk_i       ),
    .rst_ni         ( rst_ni      ),
    .clk_delayed_i  ( '0          ),
    .randomize_i    ( 1'b0        ),
    .enable_i       ( 1'b1        ),
    .stallable_i    ( 1'b0        ),
    .tcdm           ( instr       )
  );

  tb_dummy_memory       #(
    .MP                  ( 1                 ),
    .MEMORY_SIZE         ( STACK_MEMORY_SIZE ),
    .BASE_ADDR           ( BASE_ADDR         ),
    .PROB_STALL          ( 0                 ),
    .TCP                 ( TCP               ),
    .TA                  ( TA                ),
    .TT                  ( TT                )
  ) i_dummy_stack_memory (
    .clk_i               ( clk_i             ),
    .rst_ni              ( rst_ni            ),
    .clk_delayed_i       ( '0                ),
    .randomize_i         ( 1'b0              ),
    .enable_i            ( 1'b1              ),
    .stallable_i         ( 1'b0              ),
    .tcdm                ( stack             )
  );

  auteur_ame_core_wrapper #(
    .COREV_PULP           ( PULP_XPULP ),
    .COREV_CLUSTER        ( 0          ),
    .FPU                   ( FPU        ),
    .ZFINX                 ( PULP_ZFINX ),
    .NUM_MHPMCOUNTERS      ( 1          ),

    .`HCI_SIZE_PARAM(auteur_ame_tcdm) ( `HCI_SIZE_PARAM(auteur_ame_tcdm_with_id) )
  ) i_dut (
    .clk_i                 ( clk_i             ),
    .rst_ni                ( rst_ni            ),
    
    .pulp_clock_en_i       ( 1'b1              ),
    .scan_cg_en_i          ( 1'b0              ),
    .boot_addr_i           ( core_boot_addr    ),
    .mtvec_addr_i          ( BASE_ADDR         ),
    .dm_halt_addr_i        ( '0                ),
    .hart_id_i             ( '0                ),
    .dm_exception_addr_i   ( '0                ),
    
    .instr_req_o           ( core_instr_req         ),
    .instr_gnt_i           ( core_instr_gnt         ),
    .instr_rvalid_i        ( core_instr_rvalid      ),
    .instr_addr_o          ( core_instr_addr        ),
    .instr_rdata_i         ( core_instr_rdata       ),
    
    .data_req_o            ( core_data_req          ),
    .data_gnt_i            ( core_data_gnt          ),
    .data_rvalid_i         ( core_data_rvalid       ),
    .data_we_o             ( core_data_we           ),
    .data_be_o             ( core_data_be           ),
    .data_addr_o           ( core_data_addr         ),
    .data_wdata_o          ( core_data_wdata        ),
    .data_rdata_i          ( core_data_rdata        ),

    .irq_i                  ( '0                 ), 
    .irq_ack_o              (                    ),
    .irq_id_o               (                    ), 

    .debug_req_i            ( '0                     ),
    .debug_havereset_o      (                        ),
    .debug_running_o        (                        ),
    .debug_halted_o         (                        ),

    .fetch_enable_i         ( fetch_enable_i         ),
    .core_sleep_o           ( core_sleep             ),

    .auteur_ame_tcdm        ( auteur_ame_tcdm_with_id )
  );


  int errors = -1;
  always_ff @(posedge clk_i)
  begin
    if((core_data_addr == RESULT_ADDR ) &&
       (core_data_we & core_data_req == 1'b1)) begin
      errors = core_data_wdata;
    end
    if((core_data_addr == PRINT_ADDR ) &&
       (core_data_we & core_data_req == 1'b1)) begin
      $write("%c", core_data_wdata);
    end
  end

  initial begin
    integer id;
    automatic int cnt_rd = 0;
    automatic int cnt_wr = 0;

    if (!$value$plusargs("STIM_INSTR=%s", stim_instr)) stim_instr = DEFAULT_STIM_INSTR;
    if (!$value$plusargs("STIM_DATA=%s", stim_data)) stim_data = DEFAULT_STIM_DATA;

    test_mode = 1'b0;
    core_boot_addr = 32'h1C000080;

    // Load instruction and data memory
    $readmemh(stim_instr, auteur_ame_tb.i_dummy_imemory.memory);
    $readmemh(stim_data,  auteur_ame_tb.i_dummy_dmemory.memory);

    // End: WFI + returned != -1 signals end-of-computation
    while(~core_sleep || errors==-1) @(posedge clk_i);
    
    for(int ii=0; ii<(MP+1); ii++) begin 
      cnt_rd += auteur_ame_tb.i_dummy_dmemory.cnt_rd[ii];
      cnt_wr += auteur_ame_tb.i_dummy_dmemory.cnt_wr[ii];
    end

    $display("[TB] - cnt_rd=%-8d", cnt_rd);
    $display("[TB] - cnt_wr=%-8d", cnt_wr);
    if(errors != 0) begin
      $display("[TB] - Fail!");
      $error("[TB] - errors=%08x", errors);
    end else begin
      $display("[TB] - Success!");
      $display("[TB] - errors=%08x", errors);
    end
    $finish;
  end

endmodule // auteur_ame_testbench
