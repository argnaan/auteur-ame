// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani

`include "hci_helpers.svh"

module auteur_ame_core_wrapper 
    import core_v_xif_pkg::*;
#(
    // core parameters: 
    parameter COREV_PULP = 0, // PULP ISA Extension (incl. custom CSRs and hardware loop, excl. cv.elw)
    parameter COREV_CLUSTER = 0,  // PULP Cluster interface (incl. cv.elw)
    parameter FPU = 0,  // Floating Point Unit (interfaced via APU interface)
    parameter FPU_ADDMUL_LAT = 0,  // Floating-Point ADDition/MULtiplication computing lane pipeline registers number
    parameter FPU_OTHERS_LAT = 0,  // Floating-Point COMParison/CONVersion computing lanes pipeline registers number
    parameter ZFINX = 0,  // Float-in-General Purpose registers
    parameter NUM_MHPMCOUNTERS = 1,

    // AME parameters
    parameter hci_size_parameter_t `HCI_SIZE_PARAM(auteur_ame_tcdm) = '0
)(
    input logic clk_i,
    input logic rst_ni,

    // core signals:

    input logic pulp_clock_en_i,  // PULP clock enable (only used if COREV_CLUSTER = 1)
    input logic scan_cg_en_i,  // Enable all clock gates for testing
    // Core ID, Cluster ID, debug mode halt address and boot address are considered more or less static
    input logic [31:0] boot_addr_i,
    input logic [31:0] mtvec_addr_i,
    input logic [31:0] dm_halt_addr_i,
    input logic [31:0] hart_id_i,
    input logic [31:0] dm_exception_addr_i,

    // Instruction memory interface
    output logic        instr_req_o,
    input  logic        instr_gnt_i,
    input  logic        instr_rvalid_i,
    output logic [31:0] instr_addr_o,
    input  logic [31:0] instr_rdata_i,

    // Data memory interface
    output logic        data_req_o,
    input  logic        data_gnt_i,
    input  logic        data_rvalid_i,
    output logic        data_we_o,
    output logic [ 3:0] data_be_o,
    output logic [31:0] data_addr_o,
    output logic [31:0] data_wdata_o,
    input  logic [31:0] data_rdata_i,

    // Interrupt inputs
    input  logic [31:0] irq_i,  // CLINT interrupts + CLINT extension interrupts
    output logic        irq_ack_o,
    output logic [ 4:0] irq_id_o,

    // Debug Interface
    input  logic debug_req_i,
    output logic debug_havereset_o,
    output logic debug_running_o,
    output logic debug_halted_o,

    // CPU Control Signals
    input  logic fetch_enable_i,
    output logic core_sleep_o,


    // Auteur AME memory interface
    hci_core_intf.initiator auteur_ame_tcdm 
);

// xif signals:
// Compressed interface
logic               x_compressed_valid;
logic               x_compressed_ready;
x_compressed_req_t  x_compressed_req;
x_compressed_resp_t x_compressed_resp;
// Issue Interface
logic               x_issue_valid;
logic               x_issue_ready;
x_issue_req_t       x_issue_req;
x_issue_resp_t      x_issue_resp;
// Commit Interface
logic               x_commit_valid;
x_commit_t          x_commit;
// Memory request/response Interface
logic               x_mem_valid;
logic               x_mem_ready;
x_mem_req_t         x_mem_req;
x_mem_resp_t        x_mem_resp;
// Memory Result Interface
logic               x_mem_result_valid;
x_mem_result_t      x_mem_result;
// Result Interface
logic               x_result_valid;
logic               x_result_ready;
x_result_t          x_result;


cv32e40px_top #(
    .COREV_X_IF             ( 1 ),
    .COREV_PULP             ( COREV_PULP ),
    .COREV_CLUSTER          ( COREV_CLUSTER ),
    .FPU                    ( FPU ),
    .FPU_ADDMUL_LAT         ( FPU_ADDMUL_LAT ),
    .FPU_OTHERS_LAT         ( FPU_OTHERS_LAT ),
    .ZFINX                  ( ZFINX ),
    .NUM_MHPMCOUNTERS       ( NUM_MHPMCOUNTERS )
) i_core (
    .clk_i  ( clk_i ),
    .rst_ni ( rst_ni ),
    
    .pulp_clock_en_i    ( pulp_clock_en_i ),
    .scan_cg_en_i       ( scan_cg_en_i    ),

    .boot_addr_i        ( boot_addr_i     ),
    .mtvec_addr_i       ( mtvec_addr_i    ),
    .dm_halt_addr_i     ( dm_halt_addr_i  ),
    .hart_id_i          ( hart_id_i       ),
    .dm_exception_addr_i( dm_exception_addr_i ),

    // Instruction memory interface
    .instr_req_o        ( instr_req_o     ),
    .instr_gnt_i        ( instr_gnt_i     ),
    .instr_rvalid_i     ( instr_rvalid_i  ),
    .instr_addr_o       ( instr_addr_o    ),
    .instr_rdata_i      ( instr_rdata_i   ),

    // Data memory interface
    .data_req_o         ( data_req_o      ),
    .data_gnt_i         ( data_gnt_i      ),
    .data_rvalid_i      ( data_rvalid_i   ),
    .data_we_o          ( data_we_o       ),
    .data_be_o          ( data_be_o       ),
    .data_addr_o        ( data_addr_o     ),
    .data_wdata_o       ( data_wdata_o    ),
    .data_rdata_i       ( data_rdata_i    ),

    // CORE-V-XIF
    // Compressed interface
    .x_compressed_valid_o( x_compressed_valid   ),
    .x_compressed_ready_i( x_compressed_ready   ),
    .x_compressed_req_o  ( x_compressed_req     ),
    .x_compressed_resp_i ( x_compressed_resp    ),

    // Issue Interface
    .x_issue_valid_o     ( x_issue_valid        ),
    .x_issue_ready_i     ( x_issue_ready        ),
    .x_issue_req_o       ( x_issue_req          ),
    .x_issue_resp_i      ( x_issue_resp         ),

    // Commit Interface
    .x_commit_valid_o    ( x_commit_valid       ),
    .x_commit_o          ( x_commit             ),

    // Memory request/response Interface
    .x_mem_valid_o       ( x_mem_valid          ),
    .x_mem_ready_i       ( x_mem_ready          ),
    .x_mem_req_o         ( x_mem_req            ),
    .x_mem_resp_i        ( x_mem_resp           ),

    // Memory Result Interface
    .x_mem_result_valid_o( x_mem_result_valid   ),
    .x_mem_result_o      ( x_mem_result         ),
    .x_mem_result_ready_i( x_mem_result_ready   ),
    .x_mem_result_valid_i( x_mem_result_valid   ),

    // Result Interface
    .x_result_valid_o    ( x_result_valid       ),
    .x_result_ready_i    ( x_result_ready       ),
    .x_result_o          ( x_result             ),


    // Interrupt inputs
    .irq_i               ( irq_i                ),
    .irq_ack_o           ( irq_ack_o            ),
    .irq_id_o            ( irq_id_o             ),

    // Debug Interface
    .debug_req_i         ( debug_req_i          ),
    .debug_havereset_o   ( debug_havereset_o    ),
    .debug_running_o     ( debug_running_o      ),
    .debug_halted_o      ( debug_halted_o       ),

    // CPU Control Signals
    .fetch_enable_i      ( fetch_enable_i       ),
    .core_sleep_o        ( core_sleep_o         )
);


// Auteur-AME
auteur_ame #(
    .`HCI_SIZE_PARAM(tcdm) ( `HCI_SIZE_PARAM(auteur_ame_tcdm) )
) i_auteur_ame (
    .clk_i  ( clk_i ),
    .rst_ni ( rst_ni ),

    // CORE-V-XIF
    // Compressed interface
    .x_compressed_valid_i( x_compressed_valid   ),
    .x_compressed_ready_o( x_compressed_ready   ),
    .x_compressed_req_i  ( x_compressed_req     ),
    .x_compressed_resp_o ( x_compressed_resp    ),

    // Issue Interface
    .x_issue_valid_i     ( x_issue_valid        ),
    .x_issue_ready_o     ( x_issue_ready        ),
    .x_issue_req_i       ( x_issue_req          ),
    .x_issue_resp_o      ( x_issue_resp         ),

    // Commit Interface
    .x_commit_valid_i    ( x_commit_valid       ),
    .x_commit_i          ( x_commit             ),

    // Memory request/response Interface
    .x_mem_valid_o       ( x_mem_valid          ),
    .x_mem_ready_i       ( x_mem_ready          ),
    .x_mem_req_o         ( x_mem_req            ),
    .x_mem_resp_i        ( x_mem_resp           ),

    // Memory Result Interface
    .x_mem_result_valid_i( x_mem_result_valid   ),
    .x_mem_result_i      ( x_mem_result         ),

    // Result Interface
    .x_result_valid_o    ( x_result_valid       ),
    .x_result_ready_i    ( x_result_ready       ),
    .x_result_o          ( x_result             ),


    // Memory interface
    .tcdm                ( auteur_ame_tcdm      )
);

endmodule