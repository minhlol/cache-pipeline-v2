// Miss tracking. One entry per active line, a waiter list per entry that keeps each
// requester's own word offset and ID, and a release rule that fires only after the
// last refill beat has handshaken and the waiter list has been transferred out.
`ifndef MSHR_CONTROLLER_SV
`define MSHR_CONTROLLER_SV
`include "cache_config.svh"

module mshr_controller #(
    parameter int MSHRS      = `CACHE_MSHRS,
    parameter int WAITERS    = `CACHE_WAITERS,
    parameter int LINE_WORDS = `CACHE_LINE_WORDS,
    parameter int ADDR_W     = `CACHE_ADDR_W,
    parameter int DATA_W     = `CACHE_DATA_W,
    parameter int ID_W       = `CACHE_ID_W
) (
    input  logic clk,
    input  logic rst_n,

    // allocation, from a lookup that missed
    input  logic                    alloc_valid,
    input  logic [ADDR_W-1:0]       alloc_line,
    input  logic [LINE_WORDS-1:0]   alloc_word,
    input  logic [ID_W-1:0]         alloc_id,
    output logic                    alloc_ok,     // entry or waiter accepted
    output logic                    alloc_merge,  // accepted as a waiter on a live entry
    output logic [31:0]             alloc_idx,

    // refill beats arrive here first, then go to cache_pipeline for the array write
    input  logic                    fill_valid,
    input  logic [31:0]             fill_idx,
    input  logic [LINE_WORDS-1:0]   fill_word,
    input  logic [DATA_W-1:0]       fill_data,
    input  logic                    fill_last,
    output logic                    fill_done,    // entry released this cycle

    // waiter responses, one per cycle
    output logic                    wtr_valid,
    input  logic                    wtr_ready,
    output logic [ID_W-1:0]         wtr_id,
    output logic [LINE_WORDS-1:0]   wtr_word,
    output logic [DATA_W-1:0]       wtr_data,

    // state for the top level
    output logic                    full,         // no entry and no waiter slot
    output logic [MSHRS-1:0]        busy,
    output logic [MSHRS-1:0][ADDR_W-1:0] line,
    output logic [31:0]             occupied_cycles,
    output logic [31:0]             stat_merges
);
    localparam logic [LINE_WORDS-1:0] WORD_ONE = 1'b1;

    logic                  ev    [MSHRS];
    logic [ADDR_W-1:0]     eline [MSHRS];
    logic [LINE_WORDS-1:0] eok   [MSHRS];
    logic                  elast [MSHRS];
    logic [DATA_W-1:0]     wbuf  [MSHRS][LINE_WORDS];
    logic [ID_W-1:0]       wid   [MSHRS][WAITERS];
    logic [LINE_WORDS-1:0] wword [MSHRS][WAITERS];
    integer                wcount[MSHRS];
    integer                whead [MSHRS];

    integer ci, cj, si, sj;
    integer sel_e, sel_w, fidx, match_e, free_e, occ_now;
    logic [ID_W-1:0]       sel_id;
    logic [LINE_WORDS-1:0] sel_word;
    logic [DATA_W-1:0]     sel_data;
    logic                  pop_q        [MSHRS];
    logic                  push_q       [MSHRS];
    logic                  last_now     [MSHRS];
    logic                  will_complete[MSHRS];
    logic                  full_c, alloc_ok_c;
    logic [31:0]           alloc_idx_c;

    assign wtr_valid = (sel_e >= 0);
    assign wtr_id    = sel_id;
    assign wtr_word  = sel_word;
    assign wtr_data  = sel_data;

    assign full        = full_c;
    assign alloc_ok    = alloc_valid && alloc_ok_c;
    assign alloc_merge = alloc_valid && alloc_ok_c && (match_e >= 0);
    assign alloc_idx   = alloc_idx_c;

    // Waiter egress picks the first entry holding a waiter whose word data has landed.
    // A completion candidate is excluded from allocation for one cycle so the entry
    // that is releasing this edge is never also handed a new waiter.
    always @* begin
        sel_e = -1; sel_w = 0; fidx = -1;
        sel_id = {ID_W{1'b0}}; sel_word = {LINE_WORDS{1'b0}}; sel_data = {DATA_W{1'b0}};

        for (ci = 0; ci < MSHRS; ci = ci + 1) begin
            if (sel_e < 0 && ev[ci] && (wcount[ci] > 0)) begin
                if (eok[ci][wword[ci][whead[ci]]]) begin
                    sel_e = ci;
                    sel_w = wword[ci][whead[ci]];
                end
            end
        end
        if (sel_e >= 0) begin
            sel_id   = wid[sel_e][whead[sel_e]];
            sel_word = wword[sel_e][whead[sel_e]];
            sel_data = wbuf[sel_e][sel_w];
        end

        if (fill_idx < MSHRS) fidx = fill_idx;

        for (ci = 0; ci < MSHRS; ci = ci + 1) begin
            pop_q[ci]    = (sel_e == ci) && wtr_ready;
            last_now[ci] = fill_valid && (fidx == ci) && fill_last;
            // Release: last beat present and no waiter left after this cycle's hand-out.
            will_complete[ci] = ev[ci] && (elast[ci] || last_now[ci]) &&
                                ((wcount[ci] - (pop_q[ci] ? 1 : 0)) == 0);
        end

        match_e = -1; free_e = -1;
        for (ci = 0; ci < MSHRS; ci = ci + 1) begin
            if (!will_complete[ci]) begin
                if (!ev[ci]) begin
                    if (free_e < 0) free_e = ci;
                end else if ((eline[ci] == alloc_line) && (match_e < 0)) begin
                    match_e = ci;
                end
            end
        end

        if (match_e >= 0) begin
            alloc_ok_c  = (wcount[match_e] < WAITERS);
            alloc_idx_c = match_e[31:0];
        end else begin
            alloc_ok_c  = (free_e >= 0);
            alloc_idx_c = (free_e >= 0) ? free_e[31:0] : 32'd0;
        end
        full_c = !alloc_ok_c;

        occ_now = 0;
        for (ci = 0; ci < MSHRS; ci = ci + 1) begin
            push_q[ci] = alloc_valid && alloc_ok_c && (match_e == ci);
            busy[ci]   = ev[ci];
            line[ci]   = eline[ci];
            if (ev[ci]) occ_now = occ_now + 1;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            fill_done       <= 1'b0;
            occupied_cycles <= 32'd0;
            stat_merges     <= 32'd0;
            for (si = 0; si < MSHRS; si = si + 1) begin
                ev[si]    <= 1'b0;
                eline[si] <= {ADDR_W{1'b0}};
                eok[si]   <= {LINE_WORDS{1'b0}};
                elast[si] <= 1'b0;
                wcount[si] <= 0;
                whead[si]  <= 0;
                for (sj = 0; sj < WAITERS; sj = sj + 1) begin
                    wid[si][sj]   <= {ID_W{1'b0}};
                    wword[si][sj] <= {LINE_WORDS{1'b0}};
                end
                for (sj = 0; sj < LINE_WORDS; sj = sj + 1)
                    wbuf[si][sj] <= {DATA_W{1'b0}};
            end
        end else begin
            fill_done       <= 1'b0;
            occupied_cycles <= occupied_cycles + occ_now[31:0];

            if (alloc_valid && alloc_ok_c && (match_e >= 0))
                stat_merges <= stat_merges + 1'b1;

            if (alloc_valid && alloc_ok_c && (match_e < 0) && (free_e >= 0)) begin
                ev[free_e]    <= 1'b1;
                eline[free_e] <= alloc_line;
                eok[free_e]   <= {LINE_WORDS{1'b0}};
                elast[free_e] <= 1'b0;
                wcount[free_e] <= 1;
                whead[free_e]  <= 0;
                wid[free_e][0]   <= alloc_id;
                wword[free_e][0] <= alloc_word;
            end

            if (fill_valid && (fidx >= 0) && ev[fidx] && !will_complete[fidx]) begin
                wbuf[fidx][fill_word] <= fill_data;
                eok[fidx]  <= eok[fidx] | (WORD_ONE << fill_word);
                if (fill_last) elast[fidx] <= 1'b1;
            end

            for (si = 0; si < MSHRS; si = si + 1) begin
                if (will_complete[si]) begin
                    ev[si]    <= 1'b0;
                    eok[si]   <= {LINE_WORDS{1'b0}};
                    elast[si] <= 1'b0;
                    wcount[si] <= 0;
                    whead[si]  <= 0;
                    fill_done  <= 1'b1;
                end else if (!(alloc_valid && alloc_ok_c && (match_e < 0) && (free_e == si))) begin
                    if (push_q[si]) begin
                        wid[si][(whead[si] + wcount[si]) % WAITERS]   <= alloc_id;
                        wword[si][(whead[si] + wcount[si]) % WAITERS] <= alloc_word;
                    end
                    if (pop_q[si]) whead[si] <= (whead[si] + 1) % WAITERS;
                    wcount[si] <= wcount[si] + (push_q[si] ? 1 : 0) - (pop_q[si] ? 1 : 0);
                end
            end
        end
    end
`ifndef SYNTHESIS
    always @(posedge clk) if (rst_n) begin
        for (ci = 0; ci < MSHRS; ci = ci + 1)
            if (wcount[ci] < 0 || wcount[ci] > WAITERS)
                $fatal(1, "MSHR waiter count out of range %0d", wcount[ci]);
        for (ci = 0; ci < MSHRS; ci = ci + 1)
            for (cj = ci + 1; cj < MSHRS; cj = cj + 1)
                if (ev[ci] && ev[cj] && eline[ci] == eline[cj])
                    $fatal(1, "Two MSHR entries on one line %h", eline[ci]);
    end
`endif
endmodule
`endif
