`include "auteur/timing.svh"

module auteur_ame_datapath
  import auteur_pkg::*;
#(
    parameter int unsigned    NrRows = 4,           // AME_N
    parameter int unsigned    NrCols = NrRows,      // AME_N
    parameter int unsigned    NrIn   = 16,          // AME_N * max_pack_factor = NrCols * MaxInWidth
    parameter int unsigned    BlockSize = 16,       // min block size
    parameter int unsigned    BaseInFmtWidth = 4,   // min datatype size (AME_UNIT_DATATYPE_SIZE/max_pack_factor)
    parameter int unsigned    ScaleInFmtWidth = 8,  // scale datatype size
    parameter int unsigned    OutFmtWidth = 16,     // AME_MAX_DATATYPE_SIZE (same as unit in this implementation)
    parameter int unsigned    NrAccRegs = 8,       // AME_NUM_ACC_REGS

    // super fmt parameters
    parameter int unsigned    InSuperFmtManBits = 1,
    parameter int unsigned    InSuperFmtExpBits = 1,
    parameter int unsigned    OutSuperFmtManBits = 1,
    parameter int unsigned    OutSuperFmtExpBits = 1,
    parameter int unsigned    ScaleSuperFmtManBits = 1,
    parameter int unsigned    ScaleSuperFmtExpBits = 1,
    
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
    
    input logic             fmt_cfg_valid_i,
    input fmt_cfg_t         fmt_cfg_i,
    
    // MMUL interface
    input logic                                 in_valid_i,
    input logic [NrAccRegsWidth-1:0]            yz_sel_i,
    input logic [NrRows-1:0][WideWordWidth-1:0] x_i,
    input logic [NrCols-1:0][WideWordWidth-1:0] w_i,

    output logic                                z_valid_o,
    output logic [NrAccRegsWidth-1:0]           z_sel_delayed_o,

    // ACC REGS Interface
    input logic                                           acc_w_valid_i,
    input logic [NrAccRegsWidth-1:0]                      acc_w_sel_i,
    input logic [NrRows-1:0][NrCols-1:0][OutFmtWidth-1:0] acc_w_data_i,
    
    input  logic [NrAccRegsWidth-1:0]                      acc_r_sel_i,
    output logic [NrRows-1:0][NrCols-1:0][OutFmtWidth-1:0] acc_r_data_o,

    input logic                       acc_zero_valid_i,
    input logic [NrAccRegsWidth-1:0]  acc_zero_sel_i
);
    
    // CEs pipeline delay handling: 
    localparam int unsigned CeDelay = get_total_delay(PipeCfg);
    logic [NrAccRegsWidth-1:0] z_sel_delayed;

    `AUTEUR_PIPE(z_sel_wb_pipe, CeDelay, logic [NrAccRegsWidth-1:0], yz_sel_i, z_sel_delayed, in_valid_i)
    
    // split data and scale
    logic [NrRows-1:0][NrIn-1:0][BaseInFmtWidth-1:0] x_data;
    logic [NrCols-1:0][NrIn-1:0][BaseInFmtWidth-1:0] w_data;
    logic [NrRows-1:0][NrBlocks-1:0][ScaleInFmtWidth-1:0] x_scale;
    logic [NrCols-1:0][NrBlocks-1:0][ScaleInFmtWidth-1:0] w_scale;

    for (genvar r = 0; r < NrRows; r++) begin : gen_x_split
        assign {x_scale[r], x_data[r]} = x_i[r];
    end
    for (genvar c = 0; c < NrCols; c++) begin : gen_w_split
        assign {w_scale[c], w_data[c]} = w_i[c];
    end


    // signals used to handle acc regs scoreboard status
    logic [NrRows-1:0][NrCols-1:0] ce_z_valid;
    assign z_valid_o = &ce_z_valid;
    assign z_sel_delayed_o = z_sel_delayed;

    // instantiate CEs and AccRegs

    for(genvar r = 0; r < NrRows ; r++) begin : gen_row
        logic [NrCols-1:0][OutFmtWidth-1:0] ce_y, ce_z;
                     

        auteur_ame_acc_regs #(
            .NrAccRegs  ( NrAccRegs  ),
            .NrCols     ( NrCols     ),
            .OutFmtWidth( OutFmtWidth)
        ) i_auteur_acc_regs (
            .clk_i  ( clk_i  ),
            .rst_ni ( rst_ni ),

            // interface to CEs
            .y_sel_i             ( yz_sel_i           ),
            .y_o                 ( ce_y               ),

            .z_valid_i           ( z_valid_o       ), 
            .z_sel_i             ( z_sel_delayed           ), // delayed explicitly
            .z_i                 ( ce_z               ), // delayed internally by CE

            // interface to MRF
            .acc_w_valid_i       ( acc_w_valid_i      ),
            .acc_w_sel_i         ( acc_w_sel_i        ),
            .acc_w_data_i        ( acc_w_data_i[r]    ),

            .acc_r_sel_i         ( acc_r_sel_i        ),
            .acc_r_data_o        ( acc_r_data_o[r]    ),

            // zero acc_reg
            .zero_valid_i        ( acc_zero_valid_i       ),
            .zero_sel_i          ( acc_zero_sel_i         )
        );

        for(genvar c = 0; c < NrCols ; c++) begin : gen_col
            auteur_ce #(
                .BaseInFmtWidth(BaseInFmtWidth),
                .ScaleFmtWidth(ScaleInFmtWidth),
                .OutFmtWidth(OutFmtWidth),
                .NrIn(NrIn),
                .NrMaxJoins(NrMaxJoins),
                .BlockSize(BlockSize),
                .InSuperFmtManBits(InSuperFmtManBits),
                .InSuperFmtExpBits(InSuperFmtExpBits),
                .OutSuperFmtManBits(OutSuperFmtManBits),
                .OutSuperFmtExpBits(OutSuperFmtExpBits),
                .ScaleSuperFmtManBits(ScaleSuperFmtManBits),
                .ScaleSuperFmtExpBits(ScaleSuperFmtExpBits),
                .InManUnnorm(InManUnnorm),
                .AccRoundBits(AccRoundBits),
                .YDelay(YDelay),
                .ScalesDelay(ScalesDelay),
                .PipeCfg(PipeCfg),
                .NrInFormats(NrInFormats),
                .InFpEncoding(InFpEncoding),
                .NrScaleFormats(NrScaleFormats),
                .ScaleFpEncoding(ScaleFpEncoding),
                .NrOutFormats(NrOutFormats),
                .OutFpEncoding(OutFpEncoding),
                .InFormatMapTable(InFormatMapTable),
                .ScaleFormatMapTable(ScaleFormatMapTable),
                .OutFormatMapTable(OutFormatMapTable)
            ) i_auteur_ce (
                .clk_i  ( clk_i  ),
                .rst_ni ( rst_ni ),

                .cfg_valid_i ( fmt_cfg_valid_i  ),
                .cfg_i       ( fmt_cfg_i        ),

                .in_valid_i     ( in_valid_i    ),
                .x_i            ( x_data[r]        ),
                .w_i            ( w_data[c]        ),
                
                .scale_valid_i  ( in_valid_i    ),
                .x_scale_i      ( x_scale[r]    ),
                .w_scale_i      ( w_scale[c]    ),

                .y_valid_i  ( in_valid_i ),
                .y_i        ( ce_y[c]    ),

                .z_valid_o  ( ce_z_valid[r][c] ),
                .z_o        ( ce_z[c]    )
            );
        end
    end
endmodule