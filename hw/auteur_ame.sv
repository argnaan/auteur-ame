
module auteur_ame
#(
    parameter int unsigned    NrRows = 4,           // AME_N
    parameter int unsigned    NrCols = NrRows,      // AME_N
    parameter int unsigned    NrIn   = 16,          // AME_N * max_pack_factor = NrCols * MaxInWidth
    parameter int unsigned    BlockSize = 16,       // min block size
    parameter int unsigned    BaseInFmtWidth = 4,   // min datatype size (AME_UNIT_DATATYPE_SIZE/max_pack_factor)
    parameter int unsigned    ScaleInFmtWidth = 8,  // scale datatype size
    parameter int unsigned    OutFmtWidth = 16,     // AME_MAX_DATATYPE_SIZE (same as unit in this implementation)
    parameter int unsigned    NrAccRegs = 8,       // AME_NUM_ACC_REGS

    // Super fmt parameters
    parameter int unsigned    InSuperFmtManBits = 1,
    parameter int unsigned    InSuperFmtExpBits = 1,
    parameter int unsigned    OutSuperFmtManBits = 1,
    parameter int unsigned    OutSuperFmtExpBits = 1,
    parameter int unsigned    ScaleSuperFmtManBits = 1,
    parameter int unsigned    ScaleSuperFmtExpBits = 1,
    
    // Other parameters 
    parameter bit             InManUnnorm = 0,
    parameter int unsigned    AccRoundBits = 1,
    parameter int unsigned    YDelay = 0,
    parameter int unsigned    ScalesDelay = 0,
    parameter dotp_pipe_cfg_t PipeCfg = '{default: '0},
    parameter int unsigned    NrInFormats = 1,
    parameter fp_encoding_t   InFpEncoding [NrInFormats-1:0] = '{default: '0},
    parameter int unsigned    NrScaleFormats = 1,
    parameter fp_encoding_t   ScaleFpEncoding [NrScaleFormats-1:0] = '{default: '0},
    parameter int unsigned    NrOutFormats = 1,
    parameter fp_encoding_t   OutFpEncoding [NrOutFormats-1:0] = '{default: '0},

    localparam int unsigned MaxInWidth  = NrIn / NrCols,
    localparam int unsigned NrMaxJoins  = $clog2(MaxInWidth),
    localparam int unsigned InPackWidth    = MaxInWidth * (1 + InSuperFmtExpBits + InSuperFmtManBits + InManUnnorm),
    localparam int unsigned ScalePackWidth = (1 + ScaleSuperFmtExpBits + ScaleSuperFmtManBits),
    localparam int unsigned OutPackWidth   = (1 + OutSuperFmtExpBits + OutSuperFmtManBits),

    // format map tables
    parameter logic [InPackWidth-1:0][NrInFormats-1:0][31:0]       InFormatMapTable    = '{default: '0},
    parameter logic [ScalePackWidth-1:0][NrScaleFormats-1:0][31:0] ScaleFormatMapTable = '{default: '0},
    parameter logic [OutPackWidth-1:0][NrOutFormats-1:0][31:0]     OutFormatMapTable   = '{default: '0},
    
    localparam int unsigned     NrBlocks = NrIn / BlockSize,
    localparam int unsigned     WideWordWidth = NrIn * BaseInFmtWidth + NrBlocks * ScaleInFmtWidth,
    localparam int unsigned     NrAccRegsWidth = $clog2(NrAccRegs),

    localparam type fmt_cfg_t = struct packed {
        logic [$clog2(NrInFormats)-1:0]    in_fmt;
        logic [$clog2(NrScaleFormats)-1:0] scale_fmt;
        logic [$clog2(NrOutFormats)-1:0]   out_fmt;
    }
)(
    input logic clk_i,
    input logic rst_ni,

    // XIF interface
    // Compressed interface
    input   logic   x_compressed_valid_i,
    output  logic   x_compressed_ready_o,
    input   x_compressed_req_t  x_compressed_req_i,
    output  x_compressed_resp_t x_compressed_resp_o,

    // Issue Interface
    input   logic   x_issue_valid_i,
    output  logic   x_issue_ready_o,
    input   x_issue_req_t  x_issue_req_i,
    output  x_issue_resp_t x_issue_resp_o,

    // Commit Interface
    input   logic   x_commit_valid_i,
    input   x_commit_t  x_commit_i,

    // Memory request/response Interface
    output  logic   x_mem_valid_o,
    input   logic   x_mem_ready_i,
    output  x_mem_req_t   x_mem_req_o,
    input   x_mem_resp_t  x_mem_resp_i,

    // Memory Result Interface
    input   logic   x_mem_result_valid_i,
    input   x_mem_result_t  x_mem_result_i,

    // Result Interface
    output  logic   x_result_valid_o,
    input   logic   x_result_ready_i,
    output  x_result_t  x_result_o

    
    // Memory interface
    // OBI ??? 
);


// controller


// MRF


// datapath


// LSU


endmodule
