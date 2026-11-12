
module auteur_ame_commit_queue
#(
    parameter int unsigned QueueDepth = 4 
)(
    input  logic clk_i,
    input  logic rst_ni,

    input  logic            x_issue_valid_i,
    input  x_issue_req_t    x_issue_req_i,
    output logic            x_issue_ready_o,

    input  logic            x_commit_valid_i,
    input  x_commit_t       x_commit_i,

    input logic             dispatched_i,
    output logic            committed_req_valid_o,
    output x_issue_req_t    committed_req_o,
)