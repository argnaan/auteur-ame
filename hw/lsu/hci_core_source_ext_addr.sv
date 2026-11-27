/*
 * hci_core_source_ext_addr.sv
 * Francesco Conti <f.conti@unibo.it>
 * Arpan Suravi Prasad <prasadar@iis.ee.ethz.ch>
 * Andrea Argnani <andrea.argnani5@studio.unibo.it>
 *
 * Copyright (C) 2014-2022 ETH Zurich, University of Bologna
 * Copyright and related rights are licensed under the Solderpad Hardware
 * License, Version 0.51 (the "License"); you may not use this file except in
 * compliance with the License.  You may obtain a copy of the License at
 * http://solderpad.org/licenses/SHL-0.51. Unless required by applicable law
 * or agreed to in writing, software, hardware and materials distributed under
 * this License is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR
 * CONDITIONS OF ANY KIND, either express or implied. See the License for the
 * specific language governing permissions and limitations under the License.
 */

/**
 * Derived from hci_core_source: the internal address generator, and control FSM 
 * have been removed.
 * It has no control interface, as soon the address stream is valid, the source 
 * will start issuing requests to the HCI-Core interface.
 * 
 * The **hci_core_source_ext_addr** module is the high-level source streamer
 * performing a series of loads on a HCI-Core interface
 * and producing a HWPE-Stream data stream to feed a HWPE engine/datapath.
 * The source streamer is a composite module that makes use of many other
 * fundamental IPs.
 *
 * Fundamentally, a source streamer acts as a specialized load engine that
 * receives its addresses from an external HWPE-Stream (`addr_i`) and performs
 * the corresponding loads via a HCI-Core interface, producing a HWPE-Stream
 * data stream from the HCI-Core `r_data` field. Responses are returned in the
 * same order as the incoming addresses.
 *
 * By default, the HCI-Core streamer supports delayed accesses using a HCI-Core
 * interface.
 *
 * Misaligned accesses are supported by widening the HCI-Core data width by one
 * memory-bank data width (`BANK_DATA_WIDTH = ELEMENT_WIDTH * ELEMENTS_PER_BANK`,
 * 32 bits by default) compared to the HWPE-Stream that gets produced by the
 * streamer. Unused bytes are simply ignored. This feature can be deactivated by
 * unsetting the `MISALIGNED_ACCESSES` parameter; in this case, the source will
 * only work correctly if all data is aligned to a bank-word boundary.
 *
 * In principle, the source streamer is insensitive to latency.
 * However, when configured to support misaligned memory accesses, the address FIFO
 * depth sets the maximum supported latency.
 * This parameter can be controlled by the `ADDR_MIS_DEPTH` parameter (default 8).
 *
 * .. tabularcolumns:: |l|l|J|
 * .. _hci_core_source_params:
 * .. table:: **hci_core_source** design-time parameters.
 *
 *   +-----------------------+-------------+--------------------------------------------------------------------------------------------------------------------------+
 *   | **Name**              | **Default** | **Description**                                                                                                          |
 *   +-----------------------+-------------+--------------------------------------------------------------------------------------------------------------------------+
 *   | *LATCH_FIFO*          | 0           | If 1, use latches instead of flip-flops (requires special constraints in synthesis).                                     |
 *   +-----------------------+-------------+--------------------------------------------------------------------------------------------------------------------------+
 *   | *TRANS_CNT*           | 16          | Number of bits supported in the transaction counter of the address generator, which will overflow at 2^ `TRANS_CNT`.     |
 *   +-----------------------+-------------+--------------------------------------------------------------------------------------------------------------------------+
 *   | *ADDR_MIS_DEPTH*      | 8           | Depth of the misaligned address FIFO. This **must** be equal to the max-latency between the HCI-Core `gnt` and `r_valid`.|
 *   +-----------------------+-------------+--------------------------------------------------------------------------------------------------------------------------+
 *   | *MISALIGNED_ACCESSES* | 1           | If set to 0, the source will not support non-bank-word-aligned HCI-Core accesses.                                        |
 *   +-----------------------+-------------+--------------------------------------------------------------------------------------------------------------------------+
 *   | *PASSTHROUGH_FIFO*    | 0           | If set to 1, the address FIFO will be capable of fall-through operation (i.e., skipping the FIFO latency entirely).      |
 *   +-----------------------+-------------+--------------------------------------------------------------------------------------------------------------------------+
 *   | *UPSTREAM_FIFO_DEPTH* | 0           | Depth of the upstream FIFO (if any) controlling the `ready` signal of the `stream` port.                                 |
 *   +-----------------------+-------------+--------------------------------------------------------------------------------------------------------------------------+
 *   | *RESP_FIFO_DEPTH*     | 0           | If > 0, responses are buffered through a HWPE-Stream FIFO of this depth before reaching the output stream.               |
 *   +-----------------------+-------------+--------------------------------------------------------------------------------------------------------------------------+
 *   | *ELEMENT_WIDTH*       | 8           | Bit-width of a single data element; with `ELEMENTS_PER_BANK` it sets the bank data width.                                |
 *   +-----------------------+-------------+--------------------------------------------------------------------------------------------------------------------------+
 *   | *ELEMENTS_PER_BANK*   | 4           | Number of elements stored in one memory bank; sets the bank data width.                                                  |
 *   +-----------------------+-------------+--------------------------------------------------------------------------------------------------------------------------+
 *
 */

`include "hci_helpers.svh"

module hci_core_source_ext_addr
  import hwpe_stream_package::*;
  import hci_package::*;
#(
  // Stream interface params
  parameter int unsigned TRANS_CNT            = 16,
  parameter int unsigned ADDR_MIS_DEPTH       = 8, // Beware: this must be >= the maximum latency between TCDM gnt and TCDM r_valid!!!
  parameter int unsigned MISALIGNED_ACCESSES  = 1,
  parameter int unsigned PASSTHROUGH_FIFO     = 0,
  parameter int unsigned UPSTREAM_FIFO_DEPTH  = 0,
  parameter int unsigned RESP_FIFO_DEPTH      = 0,
  parameter int unsigned ELEMENT_WIDTH        = 8,  // e.g., 8 bits per element
  parameter int unsigned ELEMENTS_PER_BANK    = 4,  // number of elements in one memory bank
  parameter int unsigned ADDR_FIFO_DEPTH      = 2,  // depth of the address FIFO
  parameter int unsigned ADDR_WIDTH           = 32, // width of the address bus
  localparam int unsigned BANK_DATA_WIDTH     = ELEMENT_WIDTH * ELEMENTS_PER_BANK,
  localparam int unsigned ADDR_OFFSET         = ELEMENTS_PER_BANK == 1 ? 1 : $clog2(ELEMENTS_PER_BANK),
  parameter hci_size_parameter_t `HCI_SIZE_PARAM(tcdm) = '0
)
(
  input logic clk_i,
  input logic rst_ni,
  input logic test_mode_i,
  input logic clear_i,
  input logic enable_i,

  hci_core_intf.initiator        tcdm,
  hwpe_stream_intf_stream.sink   addr,
  hwpe_stream_intf_stream.source stream
);

  localparam int unsigned DATA_WIDTH = `HCI_SIZE_GET_DW(tcdm);
  localparam int unsigned EHW        = `HCI_SIZE_GET_EHW(tcdm);
  localparam int unsigned STREAM_MISALIGNED_DW = DATA_WIDTH - BANK_DATA_WIDTH;

 
  flags_fifo_t addr_fifo_flags;

  hwpe_stream_intf_stream #(
    .DATA_WIDTH ( ADDR_WIDTH )
  ) addr_pop (
    .clk ( clk_i )
  );

  if (PASSTHROUGH_FIFO) begin : passthrough_gen
    hwpe_stream_fifo_passthrough #(
      .DATA_WIDTH ( ADDR_WIDTH      ),
      .FIFO_DEPTH ( ADDR_FIFO_DEPTH  )
    ) i_fifo_addr (
      .clk_i   ( clk_i           ),
      .rst_ni  ( rst_ni          ),
      .clear_i ( clear_i         ),
      .flags_o ( addr_fifo_flags ),
      .push_i  ( addr            ),
      .pop_o   ( addr_pop        )
    );
  end
  else begin : nopassthrough_gen
    hwpe_stream_fifo #(
      .DATA_WIDTH ( ADDR_WIDTH      ),
      .FIFO_DEPTH ( ADDR_FIFO_DEPTH  )
    ) i_fifo_addr (
      .clk_i   ( clk_i           ),
      .rst_ni  ( rst_ni          ),
      .clear_i ( clear_i         ),
      .flags_o ( addr_fifo_flags ),
      .push_i  ( addr            ),
      .pop_o   ( addr_pop        )
    );
  end

  logic                  stream_valid_q;
  logic [DATA_WIDTH-1:0] stream_data_q;
  logic [ADDR_OFFSET-1:0]addr_misaligned_q;
  logic [DATA_WIDTH-1:0] stream_data_misaligned;
  logic [DATA_WIDTH-1:0] stream_data_aligned;


  // this is simply exploiting the fact that we can make a wider data access than strictly necessary!
  assign stream_data_misaligned = tcdm.r_valid ? tcdm.r_data : stream_data_q; // is this strictly necessary to keep the HWPE-Stream protocol? or can be avoided with a FIFO q?

  // hwpe stream is a factor of 8 hardcoded. Until this is fixed have to use this
  localparam int unsigned ADDR_OFFSET_BYTE = 8*((ADDR_OFFSET + 8 - 1) / 8);

  if (MISALIGNED_ACCESSES==1) begin : misaligned_access_gen
    always_comb
    begin
      stream_data_aligned = '0;
      if (addr_misaligned_q == 0) begin
        stream_data_aligned[DATA_WIDTH-1:0] = stream_data_misaligned[DATA_WIDTH-1:0];
      end
      else begin
        stream_data_aligned[STREAM_MISALIGNED_DW-1:0] = stream_data_misaligned[addr_misaligned_q*ELEMENT_WIDTH +: STREAM_MISALIGNED_DW];
      end
    end

    hwpe_stream_intf_stream #(
      .DATA_WIDTH ( ADDR_OFFSET_BYTE ) // only 2 significant
    ) addr_misaligned_push (
      .clk ( clk_i )
    );
    hwpe_stream_intf_stream #(
      .DATA_WIDTH ( ADDR_OFFSET_BYTE ) // only 2 significant
    ) addr_misaligned_pop (
      .clk ( clk_i )
    );
    if(ADDR_OFFSET_BYTE == ADDR_OFFSET)
      assign addr_misaligned_push.data  = addr_pop.data[ADDR_OFFSET-1:0];
    else
      assign addr_misaligned_push.data  = {{(ADDR_OFFSET_BYTE-ADDR_OFFSET){1'b0}}, addr_pop.data[ADDR_OFFSET-1:0]};
    assign addr_misaligned_push.strb  = '1;
    assign addr_misaligned_push.valid = enable_i & tcdm.req & tcdm.gnt; // check full handshake (req&gnt): hci_core_fifo plugs gnt to a ready, therefore gnt's may be asserted without a related req. BEWARE: pop considered always ready!!!
    assign addr_misaligned_pop.ready  = (tcdm.r_valid | stream_valid_q) & resp_push.ready;
    assign addr_misaligned_q = addr_misaligned_pop.data[ADDR_OFFSET-1:0];

    hwpe_stream_fifo #(
      .DATA_WIDTH ( ADDR_OFFSET_BYTE), // only [1:0] significant
      .FIFO_DEPTH ( ADDR_MIS_DEPTH )
    ) i_addr_misaligned_fifo (
      .clk_i   ( clk_i                ),
      .rst_ni  ( rst_ni               ),
      .clear_i ( clear_i              ),
      .flags_o (                      ),
      .push_i  ( addr_misaligned_push ),
      .pop_o   ( addr_misaligned_pop  )
    );

  end
  else begin
    assign stream_data_aligned[DATA_WIDTH-1:0] = stream_data_misaligned[DATA_WIDTH-1:0];
  end

  // Response FIFO
  logic enable_reqs;

  if (UPSTREAM_FIFO_DEPTH == 0) begin
    assign enable_reqs = stream.ready;
  end else begin
    logic [$clog2(UPSTREAM_FIFO_DEPTH+1)-1:0] op_cnt_q;
    logic req_handshake, rsp_handshake;

    assign req_handshake = tcdm.req & tcdm.gnt;
    assign rsp_handshake = tcdm.r_valid & tcdm.r_ready;

    always_ff @(posedge clk_i or negedge rst_ni)
    begin
      if(~rst_ni)
        op_cnt_q <= '0;
      else if(clear_i)
        op_cnt_q <= '0;
      else if(enable_i) begin
        case ({rsp_handshake,req_handshake})
          2'b01:   op_cnt_q <= op_cnt_q + 1;
          2'b10:   op_cnt_q <= op_cnt_q - 1;
          default: op_cnt_q <= op_cnt_q;
        endcase
      end
    end

    // Only make new requests if the upstream FIFO will be able to accept them
    assign enable_reqs = op_cnt_q != UPSTREAM_FIFO_DEPTH;
  end

  hwpe_stream_intf_stream #(
    .DATA_WIDTH ( DATA_WIDTH )
  ) resp_push (
    .clk ( clk_i )
  );
  hwpe_stream_intf_stream #(
    .DATA_WIDTH ( DATA_WIDTH )
  ) resp_pop (
    .clk ( clk_i )
  );

  assign tcdm.req        = addr_pop.valid & enable_reqs;
  if(ADDR_OFFSET == 1)
    assign tcdm.add      = addr_pop.data[31:0];
  else
    assign tcdm.add      = {addr_pop.data[31:ADDR_OFFSET],{ADDR_OFFSET{1'b0}}};
  assign tcdm.wen        = 1'b1;
  assign tcdm.be         = {ELEMENTS_PER_BANK{1'b0}};
  assign tcdm.data       = '0;
  assign tcdm.user       = '0;
  assign tcdm.id         = '0;
  assign tcdm.ecc        = '0;
  assign resp_push.strb  = '1;
  assign resp_push.data  = stream_data_aligned;
  assign resp_push.valid = enable_i & (tcdm.r_valid | stream_valid_q); // is this strictly necessary to keep the HWPE-Stream protocol? or can be avoided with a FIFO q?
  assign addr_pop.ready  = addr_pop.valid & enable_reqs & tcdm.gnt;
  assign tcdm.r_ready    = resp_push.ready;

  generate
    if (RESP_FIFO_DEPTH > 0) begin : gen_resp_fifo
      hwpe_stream_fifo #(
        .DATA_WIDTH ( DATA_WIDTH     ),
        .FIFO_DEPTH ( RESP_FIFO_DEPTH )
      ) i_resp_fifo (
        .clk_i   ( clk_i     ),
        .rst_ni  ( rst_ni    ),
        .clear_i ( clear_i   ),
        .flags_o (           ),
        .push_i  ( resp_push ),
        .pop_o   ( resp_pop  )
      );
    end else begin : gen_no_resp_fifo
      hwpe_stream_assign i_resp_assign (
        .push_i ( resp_push ),
        .pop_o  ( resp_pop  )
      );
    end
  endgenerate

  assign stream.data    = resp_pop.data;
  assign stream.valid   = resp_pop.valid;
  assign stream.strb    = resp_pop.strb;
  assign resp_pop.ready = stream.ready;

  always_ff @(posedge clk_i or negedge rst_ni)
  begin
    if(~rst_ni)
      stream_valid_q <= 1'b0;
    else if(clear_i)
      stream_valid_q <= 1'b0;
    else if(enable_i) begin
      if(tcdm.r_valid & resp_push.ready)
        stream_valid_q <= 1'b0;
      else if(tcdm.r_valid)
        stream_valid_q <= 1'b1;
      else if(stream_valid_q & resp_push.ready)
        stream_valid_q <= 1'b0;
    end
  end

  always_ff @(posedge clk_i or negedge rst_ni)
  begin
    if(~rst_ni)
      stream_data_q <= '0;
    else if(clear_i)
      stream_data_q <= '0;
    else if(enable_i & tcdm.r_valid)
      stream_data_q <= tcdm.r_data;
  end


/*
 * ECC Handshake signals
 */
  if(EHW > 0) begin : ecc_handshake_gen
    assign tcdm.ereq     = '{default: {tcdm.req}};
    assign tcdm.r_eready = '{default: {tcdm.r_ready}};
  end
  else begin : no_ecc_handshake_gen
    assign tcdm.ereq     = '0;
    assign tcdm.r_eready = '1; // assign all gnt's to 1
  end

/*
 * Interface size asserts
 */
`ifndef SYNTHESIS
`ifndef VERILATOR
`ifndef VCS
  if(MISALIGNED_ACCESSES == 0) begin
    initial
      dw :  assert(stream.DATA_WIDTH == tcdm.DW);
  end
  else begin
    initial
      dw :  assert(stream.DATA_WIDTH <= tcdm.DW);
  end

  `HCI_SIZE_CHECK_ASSERTS(tcdm);
`endif
`endif
`endif

endmodule // hci_core_source_ext_addr
