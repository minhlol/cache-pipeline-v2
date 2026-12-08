// Integration point. Owns the CPU request queue, the store buffer front end, the
// load queue, the replay path, the response queue and the memory side.
//
// Ordering rules that keep this correct:
//  - a request is issued to the lookup only when no MSHR entry tracks its line, so a
//    fetch never starts twice;
//  - a store leaves the store buffer only after a lookup that hit, so the write is
//    confirmed before the entry disappears;
//  - a response payload is registered, so it is stable while cpu_rsp_ready is low.
`ifndef CACHE_TOP_SV
`define CACHE_TOP_SV
`include "cache_config.svh"

module cache_top #(
    parameter int SETS       = `CACHE_SETS,
    parameter int WAYS       = `CACHE_WAYS,
    parameter int LINE_WORDS = `CACHE_LINE_WORDS,
    parameter int BANKS      = `CACHE_BANKS,
    parameter int MSHRS      = `CACHE_MSHRS,
    parameter int ADDR_W     = `CACHE_ADDR_W,
    parameter int DATA_W     = `CACHE_DATA_W,
    parameter int ID_W       = `CACHE_ID_W
) (
    input  logic clk,
    input  logic rst_n,

    // CPU side
    input  logic              cpu_req_valid,
    output logic              cpu_req_ready,
    input  logic [ADDR_W-1:0] cpu_req_addr,
    input  logic              cpu_req_we,
    input  logic [DATA_W-1:0] cpu_req_wdata,
    input  logic [3:0]        cpu_req_wmask,
    input  logic [ID_W-1:0]   cpu_req_id,

    output logic              cpu_rsp_valid,
    input  logic              cpu_rsp_ready,
    output logic [DATA_W-1:0] cpu_rsp_rdata,
    output logic [ID_W-1:0]   cpu_rsp_id,
    output logic              cpu_rsp_error,

    // memory side
    output logic              mem_req_valid,
    input  logic              mem_req_ready,
    output logic [ADDR_W-1:0] mem_req_addr,
    output logic              mem_req_we,
    output logic [DATA_W-1:0] mem_req_wdata,
    output logic [3:0]        mem_req_wmask,
    output logic [ID_W-1:0]   mem_req_id,

    input  logic              mem_rsp_valid,
    output logic              mem_rsp_ready,
    input  logic [DATA_W-1:0] mem_rsp_data,
    input  logic [7:0]        mem_rsp_beat,
    input  logic              mem_rsp_last,
    input  logic [ID_W-1:0]   mem_rsp_id,
    input  logic              mem_rsp_error,

    // counters
    output logic [31:0] stat_cycles,
    output logic [31:0] stat_accepted,
    output logic [31:0] stat_completed,
    output logic [31:0] stat_hits,
    output logic [31:0] stat_misses,
    output logic [31:0] stat_merges,
    output logic [31:0] stat_retries,
    output logic [31:0] stat_bank_stalls,
    output logic [31:0] stat_mem_reads,
    output logic [31:0] stat_mem_writes,
    output logic [31:0] stat_writebacks,
    output logic [31:0] stat_mshr_occupied,

    // debug
    output logic [MSHRS-1:0]             mshr_busy,
    output logic [MSHRS-1:0][ADDR_W-1:0] mshr_line
);
    localparam int LDQ_D = `CACHE_RSPQ_DEPTH;
    localparam int RSP_D = `CACHE_RSPQ_DEPTH;
    localparam int LINE_AW = $clog2(LINE_WORDS * 4);

    function automatic logic [ADDR_W-1:0] line_of(input logic [ADDR_W-1:0] a);
        line_of = (a >> LINE_AW) << LINE_AW;
    endfunction

    // ------------------------------------------------------------------ wiring
    logic              lk_valid, lk_ready, lk_we;
    logic [ADDR_W-1:0] lk_addr;
    logic [DATA_W-1:0] lk_wdata;
    logic [3:0]        lk_wmask;
    logic [ID_W-1:0]   lk_id;

    logic              res_valid, res_ready, res_hit;
    logic [DATA_W-1:0] res_rdata;
    logic [ID_W-1:0]   res_id;

    logic                  miss_valid;
    logic [ADDR_W-1:0]     miss_line;
    logic [LINE_WORDS-1:0] miss_word;

    logic                  rf_valid, rf_last, rf_grant;
    logic [ADDR_W-1:0]     rf_line;
    logic [LINE_WORDS-1:0] rf_word;
    logic [DATA_W-1:0]     rf_data;

    logic              alloc_pipe_valid;
    logic [ADDR_W-1:0] alloc_line;

    logic              lk_grant;
    logic [7:0]        lk_bank_o;
    logic              lk_want;

    logic              wb_valid, wb_ready;
    logic [ADDR_W-1:0] wb_line;
    logic [DATA_W-1:0] wb_data;
    logic [7:0]        wb_word;

    logic [31:0] pipe_hits, pipe_misses, pipe_writebacks;

    logic              sb_push;
    logic [ADDR_W-1:0] sb_addr;
    logic [DATA_W-1:0] sb_data;
    logic [3:0]        sb_mask;
    logic [ID_W-1:0]   sb_id;
    logic              sb_push_ok, sb_full;
    logic              sb_drain_ready;
    logic              probe_req, sb_probe_hit, sb_probe_cover;
    logic [DATA_W-1:0] sb_probe_rdata;
    logic              sb_drain_valid;
    logic [ADDR_W-1:0] sb_drain_addr;
    logic [DATA_W-1:0] sb_drain_data;
    logic [3:0]        sb_drain_mask;
    logic [ID_W-1:0]   sb_drain_id;
    logic [7:0]        sb_count;

    logic                  alloc_ok, alloc_merge;
    logic [31:0]           alloc_idx;
    logic                  fill_valid, fill_done, fill_last;
    logic [31:0]           fill_idx;
    logic [LINE_WORDS-1:0] fill_word;
    logic [DATA_W-1:0]     fill_data;
    logic                  wtr_valid, wtr_ready;
    logic [ID_W-1:0]       wtr_id;
    logic [LINE_WORDS-1:0] wtr_word;
    logic [DATA_W-1:0]     wtr_data;
    logic                  mshr_full;
    logic [MSHRS-1:0]      mshr_busy_w;
    logic [MSHRS-1:0][ADDR_W-1:0] mshr_line_w;
    logic [31:0]           mshr_occ;

    logic              rq_push, rq_push_ok, rq_full, rq_pop, rq_pop_v;
    logic [ADDR_W-1:0] rq_addr, rq_q_addr;
    logic [DATA_W-1:0] rq_wdata, rq_q_wdata;
    logic [3:0]        rq_wmask, rq_q_wmask;
    logic [ID_W-1:0]   rq_id, rq_q_id;
    logic              rq_we, rq_q_we;
    logic [7:0]        rq_count;

    logic [31:0] arb_conflicts;

    // ------------------------------------------------------------- queues state
    logic [ADDR_W-1:0] ldq_addr [LDQ_D-1:0];
    logic [ID_W-1:0]   ldq_id   [LDQ_D-1:0];
    logic [31:0]       ldq_head, ldq_tail, ldq_count;

    logic [DATA_W-1:0] rsp_data [RSP_D-1:0];
    logic [ID_W-1:0]   rsp_id   [RSP_D-1:0];
    logic              rsp_err  [RSP_D-1:0];
    logic [31:0]       rsp_head, rsp_tail, rsp_count;

    logic        inflight_active, inflight_is_store;
    logic [15:0] store_ids;
    logic        rr_store;
    logic [MSHRS-1:0] msent;
    logic        miss_fire;

    // ------------------------------------------------------------- submodules
    cache_pipeline #(
        .SETS(SETS), .WAYS(WAYS), .LINE_WORDS(LINE_WORDS), .BANKS(BANKS),
        .ADDR_W(ADDR_W), .DATA_W(DATA_W), .ID_W(ID_W)
    ) u_pipe (
        .clk(clk), .rst_n(rst_n),
        .lk_valid(lk_valid), .lk_ready(lk_ready), .lk_addr(lk_addr), .lk_we(lk_we),
        .lk_wdata(lk_wdata), .lk_wmask(lk_wmask), .lk_id(lk_id),
        .res_valid(res_valid), .res_ready(res_ready), .res_hit(res_hit),
        .res_rdata(res_rdata), .res_id(res_id),
        .miss_valid(miss_valid), .miss_line(miss_line), .miss_word(miss_word),
        .rf_valid(rf_valid), .rf_line(rf_line), .rf_word(rf_word), .rf_data(rf_data),
        .rf_last(rf_last), .rf_grant(rf_grant),
        .alloc_valid(alloc_pipe_valid), .alloc_line(alloc_line),
        .lk_grant(lk_grant), .lk_bank_o(lk_bank_o), .lk_want(lk_want),
        .wb_valid(wb_valid), .wb_ready(wb_ready), .wb_line(wb_line),
        .wb_data(wb_data), .wb_word(wb_word),
        .stat_hits(pipe_hits), .stat_misses(pipe_misses),
        .stat_writebacks(pipe_writebacks)
    );

    mshr_controller #(
        .MSHRS(MSHRS), .WAITERS(`CACHE_WAITERS), .LINE_WORDS(LINE_WORDS),
        .ADDR_W(ADDR_W), .DATA_W(DATA_W), .ID_W(ID_W)
    ) u_mshr (
        .clk(clk), .rst_n(rst_n),
        .alloc_valid(miss_fire), .alloc_line(miss_line), .alloc_word(miss_word),
        .alloc_id(res_id),
        .alloc_ok(alloc_ok), .alloc_merge(alloc_merge), .alloc_idx(alloc_idx),
        .fill_valid(fill_valid), .fill_idx(fill_idx), .fill_word(fill_word),
        .fill_data(fill_data), .fill_last(fill_last), .fill_done(fill_done),
        .wtr_valid(wtr_valid), .wtr_ready(wtr_ready), .wtr_id(wtr_id),
        .wtr_word(wtr_word), .wtr_data(wtr_data),
        .full(mshr_full), .busy(mshr_busy_w), .line(mshr_line_w),
        .occupied_cycles(mshr_occ), .stat_merges(stat_merges)
    );

    logic [7:0] rf_bank_w;
    assign rf_bank_w = mem_rsp_beat % BANKS;

    bank_arbiter #(.BANKS(BANKS)) u_arb (
        .clk(clk), .rst_n(rst_n),
        .lk_req(lk_want), .lk_bank(lk_bank_o),
        .rf_req(mem_rsp_valid), .rf_bank(rf_bank_w),
        .lk_gnt(lk_grant), .rf_gnt(rf_grant), .busy(),
        .stat_conflicts(arb_conflicts)
    );

    store_buffer #(
        .DEPTH(`CACHE_SB_DEPTH), .ADDR_W(ADDR_W), .DATA_W(DATA_W), .ID_W(ID_W)
    ) u_sb (
        .clk(clk), .rst_n(rst_n),
        .push(sb_push), .p_addr(sb_addr), .p_data(sb_data), .p_mask(sb_mask),
        .p_id(sb_id), .push_ok(sb_push_ok), .full(sb_full),
        .squash(1'b0), .squash_id('0),
        .probe(probe_req), .probe_addr(cpu_req_addr),
        .probe_hit(sb_probe_hit), .probe_cover(sb_probe_cover),
        .probe_rdata(sb_probe_rdata),
        .drain_valid(sb_drain_valid), .drain_ready(sb_drain_ready),
        .drain_addr(sb_drain_addr), .drain_data(sb_drain_data),
        .drain_mask(sb_drain_mask), .drain_id(sb_drain_id), .count_o(sb_count)
    );

    replay_queue #(
        .DEPTH(`CACHE_REPLAY_DEPTH), .ADDR_W(ADDR_W), .DATA_W(DATA_W), .ID_W(ID_W)
    ) u_replay (
        .clk(clk), .rst_n(rst_n),
        .push(rq_push), .p_addr(rq_addr), .p_we(1'b0), .p_wdata(rq_wdata),
        .p_wmask(rq_wmask), .p_id(rq_id), .push_ok(rq_push_ok), .full(rq_full),
        .pop(rq_pop), .pop_v(rq_pop_v), .q_addr(rq_q_addr), .q_we(rq_q_we),
        .q_wdata(rq_q_wdata), .q_wmask(rq_q_wmask), .q_id(rq_q_id),
        .count_o(rq_count)
    );

    // ------------------------------------------------------------------ routing
    logic rsp_room;
    logic fwd_ok;
    logic [DATA_W-1:0] fwd_data;
    logic accept_req;

    assign probe_req = cpu_req_valid && !cpu_req_we;
    assign fwd_ok    = cpu_req_valid && cpu_req_ready && !cpu_req_we && sb_probe_cover;
    assign fwd_data  = sb_probe_rdata;

    assign cpu_req_ready = rst_n && (ldq_count < LDQ_D) && !sb_full && (rsp_count < RSP_D);
    assign accept_req    = cpu_req_valid && cpu_req_ready;

    // A store enters the buffer on the same edge it is accepted, so a load accepted in
    // the next cycle already probes an entry that exists.
    assign sb_push = accept_req && cpu_req_we;
    assign sb_addr = cpu_req_addr;
    assign sb_data = cpu_req_wdata;
    assign sb_mask = cpu_req_wmask;
    assign sb_id   = cpu_req_id;

    // ------------------------------------------------------------- issue choice
    logic line_tracked_ld, line_tracked_st;
    logic ld_go, st_go, issue_ld, issue_st, issue_fire, issue_ld_fire;

    always_comb begin
        line_tracked_ld = 1'b0;
        line_tracked_st = 1'b0;
        for (int i = 0; i < MSHRS; i++) begin
            if (mshr_busy_w[i] && mshr_line_w[i] == line_of(ldq_addr[ldq_head % LDQ_D]))
                line_tracked_ld = 1'b1;
            if (mshr_busy_w[i] && mshr_line_w[i] == line_of(sb_drain_addr))
                line_tracked_st = 1'b1;
        end
    end

    assign ld_go = (ldq_count != 0) && !line_tracked_ld;
    assign st_go = (sb_count != 0) && sb_drain_valid && !line_tracked_st;
    assign issue_ld = ld_go && (!st_go || !rr_store);
    assign issue_st = st_go && (!ld_go || rr_store);

    assign lk_valid = rst_n && !inflight_active && (issue_ld || issue_st);
    // The queue head may leave only when the lookup actually takes it.
    assign issue_fire = lk_valid && lk_ready;
    assign issue_ld_fire = issue_fire && issue_ld;
    assign lk_addr  = issue_st ? sb_drain_addr : ldq_addr[ldq_head % LDQ_D];
    assign lk_we    = issue_st;
    assign lk_wdata = issue_st ? sb_drain_data : '0;
    assign lk_wmask = issue_st ? sb_drain_mask : 4'h0;
    assign lk_id    = issue_st ? sb_drain_id : ldq_id[ldq_head % LDQ_D];

    // The lookup holds one request at a time, so nothing new starts until the result
    // has somewhere to go.
    assign res_ready = rst_n && (rsp_count < RSP_D);

    // ---------------------------------------------------------------- responses
    logic              rsp_push, rsp_push_err, rsp_pop;
    logic [DATA_W-1:0] rsp_push_data;
    logic [ID_W-1:0]   rsp_push_id;

    assign cpu_rsp_valid = rst_n && (rsp_count != 0);
    assign cpu_rsp_rdata = rsp_data[rsp_head % RSP_D];
    assign cpu_rsp_id    = rsp_id[rsp_head % RSP_D];
    assign cpu_rsp_error = rsp_err[rsp_head % RSP_D];
    assign rsp_pop       = cpu_rsp_valid && cpu_rsp_ready;
    assign rsp_room      = (rsp_count < RSP_D) || rsp_pop;

    // ------------------------------------------------------------- memory issue
    logic        send_sel;
    logic [31:0] send_idx;
    logic        mem_fire;

    always_comb begin
        send_sel = 1'b0;
        send_idx = 0;
        for (int i = MSHRS-1; i >= 0; i--) begin
            if (mshr_busy_w[i] && !msent[i]) begin
                send_sel = 1'b1;
                send_idx = i;
            end
        end
    end

    logic mem_write_sel;
    assign mem_write_sel = wb_valid;
    assign mem_req_valid = rst_n && (mem_write_sel || send_sel);
    assign mem_req_we    = mem_write_sel;
    assign mem_req_addr  = mem_write_sel ? (wb_line + (wb_word << 2))
                                         : mshr_line_w[send_idx];
    assign mem_req_wdata = mem_write_sel ? wb_data : '0;
    assign mem_req_wmask = mem_write_sel ? 4'hf : 4'h0;
    assign mem_req_id    = mem_write_sel ? '0 : send_idx[ID_W-1:0];
    assign wb_ready      = mem_write_sel && mem_req_ready;
    assign mem_fire      = mem_req_valid && mem_req_ready;

    // ------------------------------------------------------------------ refill
    logic refill_now;
    assign refill_now    = mem_rsp_valid && rf_grant;
    assign mem_rsp_ready = rst_n && rf_grant;
    assign rf_valid      = refill_now;
    assign rf_line       = mshr_line_w[mem_rsp_id];
    assign rf_word       = mem_rsp_beat[$clog2(LINE_WORDS)-1:0];
    assign rf_data       = mem_rsp_data;
    assign rf_last       = mem_rsp_last;
    assign fill_valid    = refill_now;
    assign fill_idx      = mem_rsp_id;
    assign fill_word     = mem_rsp_beat[$clog2(LINE_WORDS)-1:0];
    assign fill_data     = mem_rsp_data;
    assign fill_last     = mem_rsp_last;

    // --------------------------------------------------------------- MSHR alloc
    assign miss_fire        = res_valid && !res_hit;
    assign alloc_pipe_valid = miss_fire && alloc_ok && !alloc_merge;
    assign alloc_line       = miss_line;

    // A load whose miss cannot get an entry waits in the replay queue. The address is
    // rebuilt from the miss report, because the lookup has already left the queue.
    assign rq_push  = miss_fire && !alloc_ok && !inflight_is_store;
    assign rq_addr  = miss_line + ({{(ADDR_W-LINE_WORDS){1'b0}}, miss_word} << 2);
    assign rq_wdata = '0;
    assign rq_wmask = 4'h0;
    assign rq_id    = res_id;
    assign rq_pop   = rq_pop_v && !accept_req && (ldq_count < (LDQ_D - 1));

    // --------------------------------------------------------------- responses
    logic wtr_is_store;
    assign wtr_is_store = store_ids[wtr_id];
    assign wtr_ready    = rsp_room || wtr_is_store;

    // The store leaves the buffer in the same cycle its lookup is confirmed, so the
    // head cannot be looked up twice.
    assign sb_drain_ready = res_valid && res_ready && res_hit && inflight_is_store;

    always_comb begin
        rsp_push      = 1'b0;
        rsp_push_data = '0;
        rsp_push_id   = '0;
        rsp_push_err  = 1'b0;
        if (res_valid && res_hit && !inflight_is_store && rsp_room) begin
            rsp_push      = 1'b1;
            rsp_push_data = res_rdata;
            rsp_push_id   = res_id;
        end else if (fwd_ok && rsp_room) begin
            rsp_push      = 1'b1;
            rsp_push_data = fwd_data;
            rsp_push_id   = cpu_req_id;
        end else if (accept_req && cpu_req_we && rsp_room) begin
            rsp_push      = 1'b1;
            rsp_push_data = '0;
            rsp_push_id   = cpu_req_id;
        end else if (wtr_valid && !wtr_is_store && rsp_room) begin
            rsp_push      = 1'b1;
            rsp_push_data = wtr_data;
            rsp_push_id   = wtr_id;
        end
    end

    // -------------------------------------------------------------- sequential
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            stat_cycles        <= '0;
            stat_accepted      <= '0;
            stat_completed     <= '0;
            stat_retries       <= '0;
            stat_mem_reads     <= '0;
            stat_mem_writes    <= '0;
            stat_mshr_occupied <= '0;
            ldq_head <= '0;
            ldq_tail <= '0;
            ldq_count <= '0;
            rsp_head <= '0;
            rsp_tail <= '0;
            rsp_count <= '0;
            inflight_active   <= 1'b0;
            inflight_is_store <= 1'b0;
            store_ids         <= '0;
            rr_store          <= 1'b0;
            msent             <= '0;
        end else begin
            stat_cycles        <= stat_cycles + 1'b1;
            stat_mshr_occupied <= stat_mshr_occupied + mshr_occ;

            // ---- CPU accept
            if (accept_req) begin
                stat_accepted <= stat_accepted + 1'b1;
                if (cpu_req_we) begin
                    store_ids[cpu_req_id] <= 1'b1;
                end else if (!fwd_ok) begin
                    ldq_addr[ldq_tail % LDQ_D] <= cpu_req_addr;
                    ldq_id[ldq_tail % LDQ_D]   <= cpu_req_id;
                    ldq_tail <= ldq_tail + 1'b1;
                end
            end

            // ---- load queue and replay
            if (issue_ld_fire) begin
                ldq_head <= ldq_head + 1'b1;
            end
            if (rq_pop) begin
                ldq_addr[ldq_tail % LDQ_D] <= rq_q_addr;
                ldq_id[ldq_tail % LDQ_D]   <= rq_q_id;
                ldq_tail <= ldq_tail + 1'b1;
            end
            ldq_count <= ldq_count + ((accept_req && !cpu_req_we && !fwd_ok) ? 1 : 0)
                                  + (rq_pop ? 1 : 0) - (issue_ld_fire ? 1 : 0);

            if (rq_push && rq_push_ok) stat_retries <= stat_retries + 1'b1;

            // ---- in-flight tracking
            if (lk_valid && lk_ready) begin
                inflight_active   <= 1'b1;
                inflight_is_store <= issue_st;
                rr_store          <= !issue_st;
            end
            if (res_valid && res_ready) inflight_active <= 1'b0;

            // ---- a store leaves the buffer only on a confirmed hit
            if (sb_drain_ready) store_ids[res_id] <= 1'b0;

            // ---- MSHR bookkeeping
            if (mem_fire && !mem_req_we) begin
                msent[send_idx] <= 1'b1;
                stat_mem_reads  <= stat_mem_reads + 1'b1;
            end
            if (mem_fire && mem_req_we) stat_mem_writes <= stat_mem_writes + 1'b1;
            if (fill_done) msent[fill_idx] <= 1'b0;

            // ---- response queue
            if (rsp_push && rsp_room) begin
                rsp_data[rsp_tail % RSP_D] <= rsp_push_data;
                rsp_id[rsp_tail % RSP_D]   <= rsp_push_id;
                rsp_err[rsp_tail % RSP_D]  <= rsp_push_err;
                rsp_tail <= rsp_tail + 1'b1;
            end
            if (rsp_pop) begin
                rsp_head      <= rsp_head + 1'b1;
                stat_completed <= stat_completed + 1'b1;
            end
            rsp_count <= rsp_count + (rsp_push && rsp_room ? 1 : 0) - (rsp_pop ? 1 : 0);
        end
    end

    assign stat_hits        = pipe_hits;
    assign stat_misses      = pipe_misses;
    assign stat_bank_stalls = arb_conflicts;
    assign stat_writebacks  = pipe_writebacks;
    assign mshr_busy        = mshr_busy_w;
    assign mshr_line        = mshr_line_w;
endmodule
`endif
