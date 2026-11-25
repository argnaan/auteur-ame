// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani

module auteur_ame_commit_queue
    import core_v_xif_pkg::*;
#(
    parameter bit FallThrough = 1'b0,
    parameter int unsigned QueueDepth = 8,
    localparam int unsigned QueueDepthWidth = $clog2(QueueDepth+1)
)(
    input  logic clk_i,
    input  logic rst_ni,

    input  logic            accepted_i, // from xif_decoder

    input  logic            x_issue_valid_i,
    input  x_issue_req_t    x_issue_req_i,
    output logic            x_issue_ready_o,

    input  logic            x_commit_valid_i,
    input  x_commit_t       x_commit_i,

    input logic             dispatch_ready_i,

    output logic            dispatch_valid_o,
    output x_issue_req_t    dispatch_req_o
);

typedef struct packed{
    x_issue_req_t req;
    logic accepted;
    logic committed;    
} commit_entry_t;

// registers
commit_entry_t [QueueDepth-1:0] queue_q;
commit_entry_t [QueueDepth:0]   queue_d;

logic [QueueDepthWidth-1:0] tail_d, tail_q; // point to first free entry in the queue

// signal:
logic shift_queue;
logic new_entry;
logic match_found;
logic [QueueDepthWidth-1:0] match_idx;

// unaccepted reqs are not dispatched, so shift can happen even if dispatch is not ready
assign shift_queue = (tail_q != 0) & queue_q[0].committed & (dispatch_ready_i | ~queue_q[0].accepted);
assign new_entry = x_issue_valid_i & x_issue_ready_o;


// sequential logic
always_ff @(posedge clk_i or negedge rst_ni) begin : commit_queue_seq
    if(!rst_ni) begin
        queue_q <= '0;
        tail_q <= '0;
    end else begin
        if(shift_queue) begin
            queue_q <= queue_d[QueueDepth:1];
            tail_q <= tail_d - 1'b1;
        end else begin
            queue_q <= queue_d;
            tail_q <= tail_d;
        end
    end
end

// combinational logic
always_comb begin : commit_queue_comb
    queue_d[QueueDepth] = 'b0;
    queue_d[QueueDepth-1:0] = queue_q;
    tail_d = tail_q;

    if(new_entry) begin
        queue_d[tail_q].req = x_issue_req_i;
        queue_d[tail_q].accepted = accepted_i;
        queue_d[tail_q].committed = 1'b0;
        tail_d = tail_q + 1'b1;
    end

    // search for entry with matching id
    match_found = 1'b0;
    match_idx = '0;
    for(int i=0; i<QueueDepth; i++) begin
        if (queue_d[i].req.id == x_commit_i.id & i<tail_d) begin
            match_found = x_commit_valid_i;
            match_idx = QueueDepthWidth'(i);
        end
    end

    if(match_found) begin
        if(queue_d[match_idx].committed == 1'b0) begin
            if(x_commit_i.commit_kill) begin
                tail_d = match_idx;
            end else begin
                for(int i=0; i<QueueDepth; i++) begin 
                    if(i<=match_idx) queue_d[i].committed = 1'b1;
                end
            end
        end
    end
end


// queue ready
assign x_issue_ready_o = (tail_q != QueueDepth);

// pop entry:

// TODO: add FallThough option
assign dispatch_valid_o = (tail_q != 0) & queue_q[0].committed & queue_q[0].accepted;
assign dispatch_req_o = queue_q[0].req;

endmodule