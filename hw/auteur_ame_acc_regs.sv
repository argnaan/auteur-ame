module auteur_ame_acc_regs
#(
    parameter int unsigned NrAccRegs = 8,
    parameter int unsigned NrCols = 4,
    parameter int unsigned OutFmtWidth = 16,

    localparam int unsigned NrAccRegsWidth = $clog2(NrAccRegs)
)(
    input logic clk_i,
    input logic rst_ni,

    // Interface to CEs
    input   logic [NrAccRegsWidth-1:0]          y_sel_i,
    output  logic [NrCols-1:0][OutFmtWidth-1:0] y_o,

    input   logic                               z_valid_i,
    input   logic [NrAccRegsWidth-1:0]          z_sel_i,
    input   logic [NrCols-1:0][OutFmtWidth-1:0] z_i,

    // interface to MRF
    input   logic                               acc_w_valid_i,
    input   logic [NrAccRegsWidth-1:0]          acc_w_sel_i,
    input   logic [NrCols-1:0][OutFmtWidth-1:0] acc_w_data_i,
    
    input   logic [NrAccRegsWidth-1:0]          acc_r_sel_i,
    output  logic [NrCols-1:0][OutFmtWidth-1:0] acc_r_data_o,

    // zero acc_reg
    input   logic                       zero_valid_i,
    input   logic  [NrAccRegsWidth-1:0] zero_sel_i
);


    logic [NrAccRegs-1:0][NrCols-1:0][OutFmtWidth-1:0] acc_regs_q, acc_regs_d;

    always_ff @(posedge clk_i or negedge rst_ni) begin : acc_regs_ff
        if(~rst_ni) begin
            acc_regs_q <= '0;
        end else begin
            acc_regs_q <= acc_regs_d;
        end
    end

    // read logic
    assign acc_r_data_o = acc_regs_q[acc_r_sel_i];
    assign y_o = acc_regs_q[y_sel_i];

    // write logic
    always_comb begin : acc_reg_write
        acc_regs_d = acc_regs_q;

        // MRF writes and the CE writes are assumed to be mutually exclusive, otherwise the CE write has priority
        if( acc_w_valid_i ) acc_regs_d[acc_w_sel_i] = acc_w_data_i;
        if( z_valid_i     ) acc_regs_d[z_sel_i] = z_i; 
        if( zero_valid_i  ) acc_regs_d[zero_sel_i] = '0;
    end

// check for write conflicts
assert property (@(posedge clk_i) disable iff (!rst_ni)
  !(mat_w_valid_i && lsu_w_valid_i  && mat_w_sel_i == lsu_w_sel_i))
  else $error("MRF: write conflict between mat/lsu in m%0d", mat_w_sel_i);

assert property (@(posedge clk_i) disable iff (!rst_ni)
  !(mat_w_valid_i && zero_valid_i   && mat_w_sel_i == zero_sel_i))
  else $error("MRF: write conflict between mat/zero in m%0d", mat_w_sel_i);

assert property (@(posedge clk_i) disable iff (!rst_ni)
  !(lsu_w_valid_i && zero_valid_i   && lsu_w_sel_i == zero_sel_i))
  else $error("MRF: write conflict between lsu/zero in m%0d", lsu_w_sel_i);

endmodule // auteur_ame_acc_regs
