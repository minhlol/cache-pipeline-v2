// Stores that have not drained yet. A load forwards from the youngest overlapping
// store, byte by byte. Older entries drain to the cache in order. A squash removes
// only entries that were never committed.
`ifndef STORE_BUFFER_SV
`define STORE_BUFFER_SV
`include "cache_config.svh"

module store_buffer #(
    parameter int DEPTH  = `CACHE_SB_DEPTH,
    parameter int ADDR_W = `CACHE_ADDR_W,
    parameter int DATA_W = `CACHE_DATA_W,
    parameter int ID_W   = `CACHE_ID_W
) (
    input  logic clk,
    input  logic rst_n,

    // commit, one store per cycle
    input  logic              push,
    input  logic [ADDR_W-1:0] p_addr,
    input  logic [DATA_W-1:0] p_data,
    input  logic [3:0]        p_mask,
    input  logic [ID_W-1:0]   p_id,
    output logic              push_ok,
    output logic              full,

    // squash, clears entries whose id matches and that never drained
    input  logic            squash,
    input  logic [ID_W-1:0] squash_id,

    // probe for a pending load, one address per cycle
    input  logic              probe,
    input  logic [ADDR_W-1:0] probe_addr,
    output logic              probe_hit,    // some entry overlaps
    output logic              probe_cover,  // bytes 0..3 all covered, load can finish here
    output logic [DATA_W-1:0] probe_rdata,

    // drain toward the cache write port
    output logic              drain_valid,
    input  logic              drain_ready,
    output logic [ADDR_W-1:0] drain_addr,
    output logic [DATA_W-1:0] drain_data,
    output logic [3:0]        drain_mask,
    output logic [ID_W-1:0]   drain_id,

    output logic [7:0]        count_o
);
    localparam int AGE_W = 32;
    localparam int CNT_W = 8;

    // Entry 0 is the oldest store and entry count_q-1 the youngest, so storage order
    // and commit order agree: drain reads index 0, probe walks old to young.
    logic [CNT_W-1:0]  count_q;
    logic [AGE_W-1:0]  age_seq_q;
    logic [ADDR_W-1:0] addr_q [DEPTH];
    logic [DATA_W-1:0] data_q [DEPTH];
    logic [3:0]        mask_q [DEPTH];
    logic [ID_W-1:0]   id_q   [DEPTH];
    logic [AGE_W-1:0]  age_q  [DEPTH];

    // Entries that survive this cycle's drain and squash, packed from index 0.
    logic [CNT_W-1:0]  keep_cnt;
    logic [ADDR_W-1:0] keep_addr [DEPTH];
    logic [DATA_W-1:0] keep_data [DEPTH];
    logic [3:0]        keep_mask [DEPTH];
    logic [ID_W-1:0]   keep_id   [DEPTH];
    logic [AGE_W-1:0]  keep_age  [DEPTH];

    logic drain_fire;

    assign drain_valid = (count_q != '0);
    assign drain_addr  = addr_q[0];
    assign drain_data  = data_q[0];
    assign drain_mask  = mask_q[0];
    assign drain_id    = id_q[0];
    assign drain_fire  = drain_valid && drain_ready;

    // A drain this cycle frees a slot, so a push into a full buffer still lands.
    assign full    = (keep_cnt >= CNT_W'(DEPTH));
    assign push_ok = push && !full;
    assign count_o = count_q;

    function automatic logic age_younger(input logic [AGE_W-1:0] a, input logic [AGE_W-1:0] b);
        logic [AGE_W-1:0] delta;
        delta = a - b;
        age_younger = ((delta >> (AGE_W - 1)) == {AGE_W{1'b0}}) && (delta != {AGE_W{1'b0}});
    endfunction

    // The drained entry leaves before the squash looks at it, so one edge never
    // removes the same entry twice and the count follows exactly.
    always_comb begin
        int n;
        n = 0;
        for (int i = 0; i < DEPTH; i++) begin
            keep_addr[i] = '0;
            keep_data[i] = '0;
            keep_mask[i] = '0;
            keep_id[i]   = '0;
            keep_age[i]  = '0;
        end
        for (int i = 0; i < DEPTH; i++) begin
            if ((i < int'(count_q))
                && !(drain_fire && (i == 0))
                && !(squash && (id_q[i] == squash_id))) begin
                keep_addr[n] = addr_q[i];
                keep_data[n] = data_q[i];
                keep_mask[n] = mask_q[i];
                keep_id[n]   = id_q[i];
                keep_age[n]  = age_q[i];
                n++;
            end
        end
        keep_cnt = CNT_W'(n);
    end

    always_comb begin
        logic [DEPTH-1:0] word_hit;
        logic [3:0]       covered;
        logic             found;
        logic [AGE_W-1:0] best_age;

        probe_hit   = 1'b0;
        probe_cover = 1'b0;
        probe_rdata = '0;
        covered     = '0;
        found       = 1'b0;
        best_age    = '0;

        for (int e = 0; e < DEPTH; e++) begin
            word_hit[e] = (e < int'(count_q))
                          && ((addr_q[e] & ~ADDR_W'(3)) == (probe_addr & ~ADDR_W'(3)));
        end

        if (probe) begin
            for (int b = 0; b < 4; b++) begin
                found    = 1'b0;
                best_age = '0;
                for (int e = 0; e < DEPTH; e++) begin
                    if (word_hit[e] && mask_q[e][b] && (!found || age_younger(age_q[e], best_age))) begin
                        probe_rdata[b*8 +: 8] = data_q[e][b*8 +: 8];
                        best_age = age_q[e];
                        found    = 1'b1;
                    end
                end
                covered[b] = found;
            end
            probe_hit   = |word_hit;
            probe_cover = &covered;
        end
    end

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            count_q   <= '0;
            age_seq_q <= '0;
            for (int i = 0; i < DEPTH; i++) begin
                addr_q[i] <= '0;
                data_q[i] <= '0;
                mask_q[i] <= '0;
                id_q[i]   <= '0;
                age_q[i]  <= '0;
            end
        end else begin
            for (int i = 0; i < DEPTH; i++) begin
                addr_q[i] <= keep_addr[i];
                data_q[i] <= keep_data[i];
                mask_q[i] <= keep_mask[i];
                id_q[i]   <= keep_id[i];
                age_q[i]  <= keep_age[i];
            end
            count_q <= keep_cnt + (push_ok ? CNT_W'(1) : CNT_W'(0));
            if (push_ok) begin
                addr_q[keep_cnt] <= p_addr;
                data_q[keep_cnt] <= p_data;
                mask_q[keep_cnt] <= p_mask;
                id_q[keep_cnt]   <= p_id;
                age_q[keep_cnt]  <= age_seq_q;
                age_seq_q        <= age_seq_q + AGE_W'(1);
            end
        end
    end
endmodule
`endif
