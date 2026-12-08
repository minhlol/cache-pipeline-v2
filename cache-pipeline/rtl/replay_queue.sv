// Holds a full request that cannot proceed yet. The count never overflows and never
// drops an accepted request. A push in the same cycle as a pop succeeds at full depth.
`ifndef REPLAY_QUEUE_SV
`define REPLAY_QUEUE_SV
`include "cache_config.svh"

module replay_queue #(
    parameter int DEPTH  = `CACHE_REPLAY_DEPTH,
    parameter int ADDR_W = `CACHE_ADDR_W,
    parameter int DATA_W = `CACHE_DATA_W,
    parameter int ID_W   = `CACHE_ID_W
) (
    input  logic clk,
    input  logic rst_n,

    input  logic              push,
    input  logic [ADDR_W-1:0] p_addr,
    input  logic              p_we,
    input  logic [DATA_W-1:0] p_wdata,
    input  logic [3:0]        p_wmask,
    input  logic [ID_W-1:0]   p_id,
    output logic              push_ok,
    output logic              full,

    input  logic              pop,
    output logic              pop_v,
    output logic [ADDR_W-1:0] q_addr,
    output logic              q_we,
    output logic [DATA_W-1:0] q_wdata,
    output logic [3:0]        q_wmask,
    output logic [ID_W-1:0]   q_id,

    output logic [7:0]        count_o
);
    localparam int PTR_W = (DEPTH > 1) ? $clog2(DEPTH) : 1;

    logic [ADDR_W-1:0] m_addr  [0:DEPTH-1];
    logic              m_we    [0:DEPTH-1];
    logic [DATA_W-1:0] m_wdata [0:DEPTH-1];
    logic [3:0]        m_wmask [0:DEPTH-1];
    logic [ID_W-1:0]   m_id    [0:DEPTH-1];

    logic [PTR_W-1:0] head;
    logic [PTR_W-1:0] tail;
    logic [7:0]       count;

    logic do_pop;

    assign full    = (count == DEPTH);
    assign pop_v   = (count != 8'd0);
    assign count_o = count;

    // A pop only counts when there is an entry that can leave.
    assign do_pop  = pop && (count != 8'd0);
    assign push_ok = push && ((count < DEPTH) || do_pop);

    assign q_addr  = m_addr[head];
    assign q_we    = m_we[head];
    assign q_wdata = m_wdata[head];
    assign q_wmask = m_wmask[head];
    assign q_id    = m_id[head];

    function automatic logic [PTR_W-1:0] next_ptr(input logic [PTR_W-1:0] p);
        next_ptr = (p == (DEPTH - 1)) ? {PTR_W{1'b0}} : p + 1'b1;
    endfunction

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            head  <= '0;
            tail  <= '0;
            count <= 8'd0;
        end else begin
            if (push_ok) begin
                m_addr[tail]  <= p_addr;
                m_we[tail]    <= p_we;
                m_wdata[tail] <= p_wdata;
                m_wmask[tail] <= p_wmask;
                m_id[tail]    <= p_id;
                tail          <= next_ptr(tail);
            end
            if (do_pop) head <= next_ptr(head);
            count <= count + (push_ok ? 8'd1 : 8'd0) - (do_pop ? 8'd1 : 8'd0);
        end
    end
endmodule
`endif
