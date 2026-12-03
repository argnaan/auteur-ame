// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani

module auteur_ame_datatype_regs
    import auteur_ame_pkg::*;
    import auteur_ame_instr_pkg::*;
#(
    parameter int unsigned NrInFormats = auteur_dtypes::NrElementTypes,
    parameter int unsigned NrScaleFormats = auteur_dtypes::NrScaleTypes,
    parameter int unsigned NrOutFormats = auteur_dtypes::NrOutTypes,
)(
    input logic clk_i,
    input logic rst_ni,

    input logic         in_valid_i,
    input operation_t   operation_i,
    input reg_use_t     reg_use_i,
    input logic [31:0]  datatype_encoding_i,

    output logic        fmt_cfg_valid_o,
    output fmt_cfg_t    fmt_cfg_o,
    output logic        unsupported_o
);

// signal
logic m_set_type_unsupported ;
logic acc_set_type_unsupported ;

// datatype registers
logic [NrMRegs-1:0][$clog2(NrInFormats)-1:0]     dt_m_data_d, dt_m_data_q;
logic [NrMRegs-1:0][$clog2(NrScaleFormats)-1:0]  dt_m_scale_d, dt_m_scale_q;
logic [NrMRegs-1:0]                              dt_m_is_block_scaled_d, dt_m_is_block_scaled_q;
logic [NrAccRegs-1:0][$clog2(NrOutFormats)-1:0]  dt_acc_d, dt_acc_q;

// Sequential logic for registers
always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
        dt_m_data_q   <= '0;
        dt_m_scale_q  <= '0;
        dt_m_is_block_scaled_q <= '0;
        dt_acc_q      <= '0;
    end else begin
        if ( in_valid_i ) begin
            dt_m_data_q   <= dt_m_data_d;
            dt_m_scale_q  <= dt_m_scale_d;
            dt_acc_q      <= dt_acc_d;
            dt_m_is_block_scaled_q <= dt_m_is_block_scaled_d;
        end
    end
end

// Update register logic 
always_comb begin
    // default assignments
    dt_m_data_d   = dt_m_data_q;
    dt_m_scale_d  = dt_m_scale_q;
    dt_acc_d      = dt_acc_q;
    dt_m_is_block_scaled_d = dt_m_is_block_scaled_q;

    m_set_type_unsupported = 1'b0;
    acc_set_type_unsupported = 1'b0;

    // SET MREGISTER DATATYPE
    if ( operation_i == OP_MSETTYP ) begin
        casez (datatype_encoding_i)
            // ENC_INT4:    begin
            //     dt_m_data_d[reg_use_i.m_rd_sel] = IN_INT4;
            //     dt_m_is_block_scaled_d[reg_use_i.m_rd_sel] = 1'b0;
            // end
            // ENC_INT8:    begin
            //     dt_m_data_d[reg_use_i.m_rd_sel] = IN_INT8;
            //     dt_m_is_block_scaled_d[reg_use_i.m_rd_sel] = 1'b0;
            // end
            // ENC_INT16:   begin
            //     dt_m_data_d[reg_use_i.m_rd_sel] = IN_INT16;
            //     dt_m_is_block_scaled_d[reg_use_i.m_rd_sel] = 1'b0;
            // end
            ENC_FP16:    begin
                dt_m_data_d[reg_use_i.m_rd_sel] = IN_FP16;
                dt_m_is_block_scaled_d[reg_use_i.m_rd_sel] = 1'b0;
            end
            ENC_BF16:    begin
                dt_m_data_d[reg_use_i.m_rd_sel] = IN_BF16;
                dt_m_is_block_scaled_d[reg_use_i.m_rd_sel] = 1'b0;
            end
            ENC_FP8_E4M3:  begin
                dt_m_data_d[reg_use_i.m_rd_sel] = IN_FP8_E4M3;
                dt_m_is_block_scaled_d[reg_use_i.m_rd_sel] = 1'b0;
            end
            ENC_FP8_E5M2:  begin
                dt_m_data_d[reg_use_i.m_rd_sel] = IN_FP8_E5M2;
                dt_m_is_block_scaled_d[reg_use_i.m_rd_sel] = 1'b0;
            end
            ENC_FP4:      begin
                dt_m_data_d[reg_use_i.m_rd_sel] = IN_FP4;
                dt_m_is_block_scaled_d[reg_use_i.m_rd_sel] = 1'b0;
            end
            ENC_MXFP8_E5M2: begin
                dt_m_data_d[reg_use_i.m_rd_sel] = IN_FP8_E5M2;
                dt_m_scale_d[reg_use_i.m_rd_sel] = SCALE_E8M0;
                dt_m_is_block_scaled_d[reg_use_i.m_rd_sel] = 1'b1;
            end
            ENC_MXFP8_E4M3: begin
                dt_m_data_d[reg_use_i.m_rd_sel] = IN_FP8_E4M3;
                dt_m_scale_d[reg_use_i.m_rd_sel] = SCALE_E8M0;
                dt_m_is_block_scaled_d[reg_use_i.m_rd_sel] = 1'b1;
            end
            ENC_MXFP4: begin
                dt_m_data_d[reg_use_i.m_rd_sel] = IN_FP4;
                dt_m_scale_d[reg_use_i.m_rd_sel] = SCALE_E8M0;
                dt_m_is_block_scaled_d[reg_use_i.m_rd_sel] = 1'b1;
            end
            ENC_NVFP4: begin
                dt_m_data_d[reg_use_i.m_rd_sel] = IN_FP4;
                dt_m_scale_d[reg_use_i.m_rd_sel] = SCALE_E4M3;
                dt_m_is_block_scaled_d[reg_use_i.m_rd_sel] = 1'b1;
            end
            default: begin
                m_set_type_unsupported = 1'b1;
            end
        endcase
    end
    
    // SET ACCUMULATOR DATATYPE
    if ( operation_i == OP_ASETTYP ) begin
        casez (datatype_encoding_i)
            // ENC_FP16:    dt_acc_d[reg_use_i.acc_rd_sel] = OUT_FP16;
            ENC_BF16:    dt_acc_d[reg_use_i.acc_rd_sel] = OUT_BF16;
            // ENC_FP32:    dt_acc_d[reg_use_i.acc_rd_sel] = OUT_FP32;
            default:acc_set_type_unsupported = 1'b1;
        endcase
    end
end

// Unsupported signal logic
always_comb begin
    unsupported_o = 1'b0;

    case (operation_i)
        OP_ASETTYP:         unsupported_o = acc_set_type_unsupported;
        OP_MSETTYP:         unsupported_o = m_set_type_unsupported;
        OP_MZERO_2D_ACC:    unsupported_o = 1'b0;
        OP_MZERO_2D_M:      unsupported_o = 1'b0;
        OP_MLS_1R:          unsupported_o = 1'b0;
        OP_MSS_1R:          unsupported_o = 1'b0;
        OP_CSRR:            unsupported_o = 1'b0;
        OP_CSRW:            unsupported_o = 1'b0;
        OP_MMOV_A_M:    // TODO: add support for bf16<--fp32 move (non AME standard) 
            unsupported_o = ~((dt_acc_q[reg_use_i.acc_rd_sel] == OUT_FP16 && dt_m_data_q[reg_use_i.m_rs0_sel] == IN_FP16) ||
                              (dt_acc_q[reg_use_i.acc_rd_sel] == OUT_BF16 && dt_m_data_q[reg_use_i.m_rs0_sel] == IN_BF16) );
                
        OP_MMOV_M_A:
            unsupported_o = ~((dt_acc_q[reg_use_i.acc_rs_sel] == OUT_FP16 && dt_m_data_q[reg_use_i.m_rd_sel] == IN_FP16) ||
                              (dt_acc_q[reg_use_i.acc_rs_sel] == OUT_BF16 && dt_m_data_q[reg_use_i.m_rd_sel] == IN_BF16));
        
        OP_MMULBTACC_2D:
            unsupported_o = (dt_m_data_q[reg_use_i.m_rs0_sel] != dt_m_data_q[reg_use_i.m_rs1_sel]) ||
                            (dt_m_is_block_scaled_q[reg_use_i.m_rs0_sel] != dt_m_is_block_scaled_q[reg_use_i.m_rs1_sel]) || 
                            (dt_m_is_block_scaled_q[reg_use_i.m_rs0_sel] ? 
                                (dt_m_scale_q[reg_use_i.m_rs0_sel] != dt_m_scale_q[reg_use_i.m_rs1_sel]) : 1'b0);
    endcase
end

// mmul fmt congfig output
assign fmt_cfg_valid_o = in_valid_i & (operation_i == OP_MMULBTACC_2D);
assign fmt_cfg_o = '{
    is_block_scaled: dt_m_is_block_scaled_q[reg_use_i.m_rs0_sel],
    in_fmt: dt_m_data_q[reg_use_i.m_rs0_sel],
    scale_fmt: dt_m_scale_q[reg_use_i.m_rs0_sel],
    out_fmt: dt_acc_q[reg_use_i.acc_rd_sel]
};

endmodule // auteur_ame_datatype_regs