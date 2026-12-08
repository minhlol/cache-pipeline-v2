// Lookup half of the cache. Owns the tag array, the data array, the per-word valid
// bitmap and the dirty bits. One lookup per cycle. A refill beat writes one word and
// may only proceed on rf_grant. A way being filled stays reserved until rf_last.
`ifndef CACHE_PIPELINE_SV
`define CACHE_PIPELINE_SV
`include "cache_config.svh"

module cache_pipeline #(
    parameter int SETS       = `CACHE_SETS,
    parameter int WAYS       = `CACHE_WAYS,
    parameter int LINE_WORDS = `CACHE_LINE_WORDS,
    parameter int BANKS      = `CACHE_BANKS,
    parameter int ADDR_W     = `CACHE_ADDR_W,
    parameter int DATA_W     = `CACHE_DATA_W,
    parameter int ID_W       = `CACHE_ID_W
) (
    input  logic clk,
    input  logic rst_n,

    // lookup request, accepted only on lk_valid && lk_ready
    input  logic              lk_valid,
    output logic              lk_ready,
    input  logic [ADDR_W-1:0] lk_addr,
    input  logic              lk_we,
    input  logic [DATA_W-1:0] lk_wdata,
    input  logic [3:0]        lk_wmask,
    input  logic [ID_W-1:0]   lk_id,

    // lookup result, payload stable while res_valid && !res_ready
    output logic              res_valid,
    input  logic              res_ready,
    output logic              res_hit,
    output logic [DATA_W-1:0] res_rdata,
    output logic [ID_W-1:0]   res_id,

    // miss report for the MSHR side
    output logic                  miss_valid,
    output logic [ADDR_W-1:0]     miss_line,
    output logic [LINE_WORDS-1:0] miss_word,

    // refill beat write port
    input  logic                  rf_valid,
    input  logic [ADDR_W-1:0]     rf_line,
    input  logic [LINE_WORDS-1:0] rf_word,
    input  logic [DATA_W-1:0]     rf_data,
    input  logic                  rf_last,
    input  logic                  rf_grant,

    // way reservation, taken when a miss allocates an MSHR entry
    input  logic              alloc_valid,
    input  logic [ADDR_W-1:0] alloc_line,

    // bank arbitration, lookup reads the data array only on lk_grant
    input  logic              lk_grant,
    output logic [7:0]        lk_bank_o,
    output logic              lk_want,

    // dirty victim leaves through here before its way is reused
    output logic                  wb_valid,
    input  logic                  wb_ready,
    output logic [ADDR_W-1:0]     wb_line,
    output logic [DATA_W-1:0]     wb_data,
    output logic [7:0]            wb_word,

    // counters
    output logic [31:0] stat_hits,
    output logic [31:0] stat_misses,
    output logic [31:0] stat_writebacks
);
    localparam int LINE_BYTES = LINE_WORDS * 4;
    localparam int LINE_AW    = $clog2(LINE_BYTES);
    localparam int WSLOT      = SETS * WAYS;
    localparam int AQ_D       = `CACHE_MSHRS;

    localparam logic [LINE_WORDS-1:0] ONE = 1'b1;

    function automatic logic [ADDR_W-1:0] line_of(input logic [ADDR_W-1:0] a);
        line_of = (a >> LINE_AW) << LINE_AW;
    endfunction
    function automatic integer set_of(input logic [ADDR_W-1:0] a);
        set_of = (a >> LINE_AW) % SETS;
    endfunction
    function automatic integer word_of(input logic [ADDR_W-1:0] a);
        word_of = (a >> 2) % LINE_WORDS;
    endfunction
    function automatic logic [DATA_W-1:0] be_mask(input logic [3:0] m);
        for (int b = 0; b < 4; b++) be_mask[b*8 +: 8] = {8{m[b]}};
    endfunction

    // tag, per-word valid bitmap, dirty and reserved bits, data array
    logic [ADDR_W-1:0]     tag_q [WSLOT-1:0];
    logic [LINE_WORDS-1:0] vld_q [WSLOT-1:0];
    logic                  drt_q [WSLOT-1:0];
    logic                  rsv_q [WSLOT-1:0];
    logic [DATA_W-1:0]     mem_q [WSLOT*LINE_WORDS-1:0];
    logic [31:0]           rr_q  [SETS-1:0];

    // lookup stage, waits for its bank grant
    logic              s1_valid;
    logic [ADDR_W-1:0] s1_addr;
    logic              s1_we;
    logic [DATA_W-1:0] s1_wdata;
    logic [3:0]        s1_wmask;
    logic [ID_W-1:0]   s1_id;
    logic [ADDR_W-1:0] s1_line;
    integer            s1_set;
    integer            s1_word;
    integer            s1_way;
    logic              s1_hit;

    // allocation queue and the write-back engine that clears a dirty victim
    logic [ADDR_W-1:0] aq_q     [AQ_D-1:0];
    logic [31:0]       aq_head;
    logic [31:0]       aq_tail;
    logic [31:0]       aq_count;
    logic              wb_pending;
    logic [7:0]        wb_ptr;
    logic [ADDR_W-1:0] wb_line_q;
    logic [DATA_W-1:0] wb_data_q;
    logic [ADDR_W-1:0] cur_line;
    integer            cur_set;
    integer            cur_way;

    // refill beats that land while their way is still being written back
    logic [LINE_WORDS-1:0] hold_bm;
    logic [DATA_W-1:0]     hold_data_q [LINE_WORDS-1:0];
    logic                  hold_last;
    integer                hold_way;

    // --------------------------------------------------------- accept decoding
    integer            aset;
    integer            aword;
    integer            ahit;
    logic [ADDR_W-1:0] aline;

    always_comb begin
        aset  = set_of(lk_addr);
        aword = word_of(lk_addr);
        aline = line_of(lk_addr);
        ahit  = -1;
        for (int w = 0; w < WAYS; w++) begin
            if (ahit < 0 &&
                vld_q[aset*WAYS+w][aword] &&
                tag_q[aset*WAYS+w] == aline &&
                !(wb_pending && (aset*WAYS+w) == cur_way))
                ahit = aset*WAYS+w;
        end
    end

    // -------------------------------------------------------- victim selection
    integer vset;
    integer victim;

    always_comb begin
        vset   = 0;
        victim = -1;
        if (aq_count != 0) vset = set_of(aq_q[aq_head % AQ_D]);
        for (int w = 0; w < WAYS; w++) begin
            if (aq_count != 0 && victim < 0 &&
                !rsv_q[vset*WAYS+w] && !(wb_pending && (vset*WAYS+w) == cur_way) &&
                vld_q[vset*WAYS+w] == '0)
                victim = vset*WAYS+w;
        end
        for (int k = 0; k < WAYS; k++) begin
            int w;
            w = (rr_q[vset] + k) % WAYS;
            if (aq_count != 0 && victim < 0 &&
                !rsv_q[vset*WAYS+w] && !(wb_pending && (vset*WAYS+w) == cur_way))
                victim = vset*WAYS+w;
        end
    end

    // ---------------------------------------------------------- refill decoding
    integer rset;
    integer rway;
    integer rword;
    logic   rword_found;

    always_comb begin
        rset        = 0;
        rway        = -1;
        rword       = rf_word;
        rword_found = rf_valid;
        if (rf_valid) begin
            rset = set_of(rf_line);
            for (int w = 0; w < WAYS; w++) begin
                if (rway < 0 && wb_pending && (rset*WAYS+w) == cur_way && cur_line == rf_line)
                    rway = rset*WAYS+w;
                if (rway < 0 && rsv_q[rset*WAYS+w] && tag_q[rset*WAYS+w] == rf_line)
                    rway = rset*WAYS+w;
            end
        end
    end

    // ------------------------------------------------------- held-beat draining
    integer drain_idx;
    logic   drain_found;

    always_comb begin
        drain_idx   = 0;
        drain_found = 1'b0;
        for (int i = 0; i < LINE_WORDS; i++) begin
            if (!drain_found && hold_bm[i]) begin
                drain_idx   = i;
                drain_found = 1'b1;
            end
        end
    end

    // ------------------------------------------------------------- control wires
    logic [7:0] bank_sel;
    logic       s1_done;
    logic       alloc_pop;
    logic       drain_now;

    assign bank_sel  = s1_valid ? (s1_word % BANKS) : (aword % BANKS);
    assign lk_bank_o = bank_sel;
    // The request stands until the bank is granted. Feeding lk_grant back into the
    // request would close a combinational loop through the arbiter.
    assign lk_want   = s1_valid && s1_hit;

    assign s1_done   = s1_valid && (!s1_hit || lk_grant) && (!res_valid || res_ready);
    assign lk_ready  = rst_n && (!s1_valid || s1_done);

    assign alloc_pop = !wb_pending && (aq_count != 0) && (victim >= 0);

    assign drain_now = drain_found && !wb_pending && !s1_done && !(rf_valid && rf_grant);

    assign wb_valid = wb_pending;
    assign wb_line  = wb_line_q;
    assign wb_data  = wb_data_q;
    assign wb_word  = wb_ptr;

    // ---------------------------------------------------------------- sequential
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s1_valid   <= 1'b0;
            s1_addr    <= '0;
            s1_we      <= 1'b0;
            s1_wdata   <= '0;
            s1_wmask   <= '0;
            s1_id      <= '0;
            s1_line    <= '0;
            s1_set     <= 0;
            s1_word    <= 0;
            s1_way     <= -1;
            s1_hit     <= 1'b0;
            res_valid  <= 1'b0;
            res_hit    <= 1'b0;
            res_rdata  <= '0;
            res_id     <= '0;
            miss_valid <= 1'b0;
            miss_line  <= '0;
            miss_word  <= '0;
            aq_head    <= '0;
            aq_tail    <= '0;
            aq_count   <= '0;
            wb_pending <= 1'b0;
            wb_ptr     <= '0;
            wb_line_q  <= '0;
            wb_data_q  <= '0;
            cur_line   <= '0;
            cur_set    <= 0;
            cur_way    <= -1;
            hold_bm    <= '0;
            hold_last  <= 1'b0;
            hold_way   <= -1;
            stat_hits       <= '0;
            stat_misses     <= '0;
            stat_writebacks <= '0;
            for (int i = 0; i < AQ_D; i++) aq_q[i] <= '0;
            for (int i = 0; i < LINE_WORDS; i++) hold_data_q[i] <= '0;
            for (int i = 0; i < WSLOT; i++) begin
                tag_q[i] <= '0;
                vld_q[i] <= '0;
                drt_q[i] <= 1'b0;
                rsv_q[i] <= 1'b0;
            end
            for (int i = 0; i < WSLOT*LINE_WORDS; i++) mem_q[i] <= '0;
            for (int s = 0; s < SETS; s++) rr_q[s] <= '0;
        end else begin
            miss_valid <= 1'b0;

            // ---------------------------------------------------- allocation queue
            if (alloc_valid) begin
                aq_q[aq_tail % AQ_D] <= alloc_line;
                aq_tail              <= aq_tail + 1'b1;
            end
            aq_count <= aq_count + (alloc_valid ? 1'b1 : 1'b0) - (alloc_pop ? 1'b1 : 1'b0);

            if (alloc_pop) begin
                aq_head    <= aq_head + 1'b1;
                cur_line   <= aq_q[aq_head % AQ_D];
                cur_set    <= vset;
                cur_way    <= victim;
                rr_q[vset] <= ((victim % WAYS) + 1 == WAYS) ? 0 : (victim % WAYS) + 1;
                if (drt_q[victim]) begin
                    // a dirty victim leaves before its way is reused
                    wb_pending <= 1'b1;
                    wb_ptr     <= '0;
                    wb_line_q  <= tag_q[victim];
                    wb_data_q  <= mem_q[victim*LINE_WORDS];
                end else begin
                    vld_q[victim] <= '0;
                    drt_q[victim] <= 1'b0;
                    tag_q[victim] <= aq_q[aq_head % AQ_D];
                    rsv_q[victim] <= 1'b1;
                    cur_way       <= -1;
                end
            end else if (wb_pending) begin
                if (wb_ready) begin
                    if (wb_ptr == LINE_WORDS - 1) begin
                        wb_pending      <= 1'b0;
                        vld_q[cur_way]  <= '0;
                        drt_q[cur_way]  <= 1'b0;
                        tag_q[cur_way]  <= cur_line;
                        rsv_q[cur_way]  <= 1'b1;
                        stat_writebacks <= stat_writebacks + 1'b1;
                    end else begin
                        wb_ptr    <= wb_ptr + 1'b1;
                        wb_data_q <= mem_q[cur_way*LINE_WORDS + wb_ptr + 1];
                    end
                end
            end

            // ------------------------------------------------- refill beat write
            if (rf_valid && rf_grant) begin
                if (rway >= 0) begin
                    if (wb_pending && rway == cur_way) begin
                        hold_bm[rword]     <= 1'b1;
                        hold_data_q[rword] <= rf_data;
                        hold_way           <= rway;
                        if (rf_last) hold_last <= 1'b1;
                    end else begin
                        mem_q[rway*LINE_WORDS + rword] <= rf_data;
                        vld_q[rway] <= vld_q[rway] | (ONE << rword);
                        if (rf_last) rsv_q[rway] <= 1'b0;
                    end
                end
            end

            // -------------------------------------------- drain held refill beats
            if (drain_now) begin
                mem_q[hold_way*LINE_WORDS + drain_idx] <= hold_data_q[drain_idx];
                vld_q[hold_way] <= vld_q[hold_way] | (ONE << drain_idx);
                hold_bm[drain_idx] <= 1'b0;
                if (hold_bm == (ONE << drain_idx)) begin
                    if (hold_last) rsv_q[hold_way] <= 1'b0;
                    hold_last <= 1'b0;
                    hold_way  <= -1;
                end
            end

            // ------------------------------------------------------ lookup result
            if (s1_done) begin
                if (s1_hit) begin
                    stat_hits <= stat_hits + 1'b1;
                    res_hit   <= 1'b1;
                    if (s1_we) begin
                        mem_q[s1_way*LINE_WORDS + s1_word] <=
                            (mem_q[s1_way*LINE_WORDS + s1_word] & ~be_mask(s1_wmask)) |
                            (s1_wdata & be_mask(s1_wmask));
                        drt_q[s1_way] <= 1'b1;
                        res_rdata     <= '0;
                    end else begin
                        res_rdata <= mem_q[s1_way*LINE_WORDS + s1_word];
                    end
                end else begin
                    stat_misses <= stat_misses + 1'b1;
                    res_hit     <= 1'b0;
                    res_rdata   <= '0;
                    miss_valid  <= 1'b1;
                    miss_line   <= s1_line;
                    miss_word   <= s1_word;
                end
                res_valid <= 1'b1;
                res_id    <= s1_id;
                s1_valid  <= 1'b0;
            end else if (res_valid && res_ready) begin
                res_valid <= 1'b0;
            end

            // ------------------------------------------------------ lookup accept
            if (lk_valid && lk_ready) begin
                s1_valid <= 1'b1;
                s1_addr  <= lk_addr;
                s1_we    <= lk_we;
                s1_wdata <= lk_wdata;
                s1_wmask <= lk_wmask;
                s1_id    <= lk_id;
                s1_line  <= aline;
                s1_set   <= aset;
                s1_word  <= aword;
                s1_hit   <= (ahit >= 0);
                s1_way   <= ahit;
            end
        end
    end

`ifndef SYNTHESIS
    // Structural invariants the rest of the design relies on.
    always @(posedge clk) begin
        if (rst_n && rf_valid && rf_grant) begin
            if (rway < 0)
                $fatal(1, "cache_pipeline: refill for a line no way is reserved for: %h", rf_line);
            if (!rword_found)
                $fatal(1, "cache_pipeline: refill beat with no word index");
            else if (rsv_q[rway] && vld_q[rway][rword])
                $fatal(1, "cache_pipeline: duplicate refill word %0d line %h", rword, rf_line);
            if (s1_done && s1_hit && (rway >= 0) && (s1_word % BANKS) == (rword % BANKS))
                $fatal(1, "cache_pipeline: lookup and refill were granted the same bank");
        end
        if (aq_count > AQ_D)
            $fatal(1, "cache_pipeline: allocation queue overflow");
    end

    initial begin
        if (DATA_W % 8 != 0 || LINE_WORDS < 1 || WAYS < 1 || SETS < 1 || BANKS < 1)
            $fatal(1, "cache_pipeline: unsupported geometry");
    end
`endif
endmodule
`endif
