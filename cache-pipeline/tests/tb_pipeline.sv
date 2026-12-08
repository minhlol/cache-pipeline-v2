// Directed tests for the lookup half of the cache. Every case prints one PASS line.
`timescale 1ns/1ps
`include "cache_config.svh"

module tb_pipeline;
    localparam int SETS       = `CACHE_SETS;
    localparam int WAYS       = `CACHE_WAYS;
    localparam int LINE_WORDS = `CACHE_LINE_WORDS;
    localparam int BANKS      = `CACHE_BANKS;
    localparam int ADDR_W     = `CACHE_ADDR_W;
    localparam int DATA_W     = `CACHE_DATA_W;
    localparam int ID_W       = `CACHE_ID_W;
    localparam int LINE_BYTES = LINE_WORDS * 4;
    localparam int SET_STRIDE = SETS * LINE_BYTES;   // two lines this far apart share a set

    localparam logic [LINE_WORDS-1:0] ONE = 1'b1;

    logic clk = 1'b0;
    logic rst_n = 1'b0;

    logic              lk_valid = 1'b0;
    logic              lk_ready;
    logic [ADDR_W-1:0] lk_addr = '0;
    logic              lk_we = 1'b0;
    logic [DATA_W-1:0] lk_wdata = '0;
    logic [3:0]        lk_wmask = '0;
    logic [ID_W-1:0]   lk_id = '0;

    logic              res_valid;
    logic              res_ready = 1'b1;
    logic              res_hit;
    logic [DATA_W-1:0] res_rdata;
    logic [ID_W-1:0]   res_id;

    logic                  miss_valid;
    logic [ADDR_W-1:0]     miss_line;
    logic [LINE_WORDS-1:0] miss_word;

    logic                  rf_valid = 1'b0;
    logic [ADDR_W-1:0]     rf_line = '0;
    logic [LINE_WORDS-1:0] rf_word = '0;
    logic [DATA_W-1:0]     rf_data = '0;
    logic                  rf_last = 1'b0;
    logic                  rf_grant = 1'b0;

    logic              alloc_valid = 1'b0;
    logic [ADDR_W-1:0] alloc_line = '0;

    logic       lk_grant = 1'b1;
    logic [7:0] lk_bank_o;

    logic              wb_valid;
    logic              wb_ready = 1'b1;
    logic [ADDR_W-1:0] wb_line;
    logic [DATA_W-1:0] wb_data;
    logic [7:0]        wb_word;

    logic [31:0] stat_hits, stat_misses, stat_writebacks;

    cache_pipeline dut (
        .clk(clk), .rst_n(rst_n),
        .lk_valid(lk_valid), .lk_ready(lk_ready), .lk_addr(lk_addr),
        .lk_we(lk_we), .lk_wdata(lk_wdata), .lk_wmask(lk_wmask), .lk_id(lk_id),
        .res_valid(res_valid), .res_ready(res_ready), .res_hit(res_hit),
        .res_rdata(res_rdata), .res_id(res_id),
        .miss_valid(miss_valid), .miss_line(miss_line), .miss_word(miss_word),
        .rf_valid(rf_valid), .rf_line(rf_line), .rf_word(rf_word),
        .rf_data(rf_data), .rf_last(rf_last), .rf_grant(rf_grant),
        .alloc_valid(alloc_valid), .alloc_line(alloc_line),
        .lk_grant(lk_grant), .lk_bank_o(lk_bank_o),
        .wb_valid(wb_valid), .wb_ready(wb_ready), .wb_line(wb_line),
        .wb_data(wb_data), .wb_word(wb_word),
        .stat_hits(stat_hits), .stat_misses(stat_misses),
        .stat_writebacks(stat_writebacks)
    );

    always #5 clk = ~clk;

    initial begin
        #200000;
        $fatal(1, "timeout");
    end

    // ------------------------------------------------------------ write-back log
    integer            wb_ev = 0;
    logic [ADDR_W-1:0] wb_ev_line [0:255];
    logic [DATA_W-1:0] wb_ev_data [0:255];
    logic [7:0]        wb_ev_word [0:255];

    always @(posedge clk) begin
        if (rst_n && wb_valid && wb_ready) begin
            if (wb_ev < 256) begin
                wb_ev_line[wb_ev] = wb_line;
                wb_ev_data[wb_ev] = wb_data;
                wb_ev_word[wb_ev] = wb_word;
            end
            wb_ev = wb_ev + 1;
        end
    end

    // -------------------------------------------------------------------- helpers
    function automatic logic [DATA_W-1:0] wpat(input logic [7:0] t, input int idx);
        logic [31:0] v;
        v = {t, 8'h00, 8'h00, 8'h00};
        v = v | ({24'h0, idx[7:0]} << 8);
        v = v | {24'h0, idx[7:0] + 8'h01};
        wpat = v;
    endfunction

    task automatic do_alloc(input logic [ADDR_W-1:0] line);
        @(negedge clk);
        alloc_valid = 1'b1;
        alloc_line  = line;
        @(posedge clk);
        @(negedge clk);
        alloc_valid = 1'b0;
        alloc_line  = '0;
    endtask

    task automatic do_refill(input logic [ADDR_W-1:0] line, input int idx,
                             input logic [DATA_W-1:0] data, input logic last);
        @(negedge clk);
        rf_valid = 1'b1;
        rf_line  = line;
        rf_word  = idx[LINE_WORDS-1:0];
        rf_data  = data;
        rf_last  = last;
        rf_grant = 1'b1;
        @(posedge clk);
        @(negedge clk);
        rf_valid = 1'b0;
        rf_grant = 1'b0;
        rf_last  = 1'b0;
        rf_word  = '0;
    endtask

    task automatic do_refill_nogrant(input logic [ADDR_W-1:0] line, input int idx,
                                     input logic [DATA_W-1:0] data);
        @(negedge clk);
        rf_valid = 1'b1;
        rf_line  = line;
        rf_word  = idx[LINE_WORDS-1:0];
        rf_data  = data;
        rf_last  = 1'b0;
        rf_grant = 1'b0;              // the arbiter denied this beat its bank
        @(posedge clk);
        @(negedge clk);
        rf_valid = 1'b0;
        rf_word  = '0;
    endtask

    task automatic wait_res(output logic hit, output logic [DATA_W-1:0] data,
                            output logic [ID_W-1:0] id);
        int guard;
        guard = 0;
        @(negedge clk);
        while (!res_valid) begin
            @(negedge clk);
            guard = guard + 1;
            if (guard > 500) begin
                $display("FAIL result never appeared");
                $fatal(1, "no res_valid");
            end
        end
        hit  = res_hit;
        data = res_rdata;
        id   = res_id;
        @(posedge clk);
    endtask

    task automatic do_lookup(input logic [ADDR_W-1:0] addr, input logic we,
                             input logic [DATA_W-1:0] wdata, input logic [3:0] wmask,
                             input logic [ID_W-1:0] id, output logic hit,
                             output logic [DATA_W-1:0] data);
        logic [ID_W-1:0] rid;
        @(negedge clk);
        lk_valid = 1'b1;
        lk_addr  = addr;
        lk_we    = we;
        lk_wdata = wdata;
        lk_wmask = wmask;
        lk_id    = id;
        while (!lk_ready) @(negedge clk);
        @(posedge clk);
        @(negedge clk);
        lk_valid = 1'b0;
        lk_we    = 1'b0;
        lk_wdata = '0;
        lk_wmask = '0;
        lk_id    = '0;
        wait_res(hit, data, rid);
    endtask

    // --------------------------------------------------------------------- tests
    task automatic run_tests;
        logic hit;
        logic [DATA_W-1:0] data;
        logic [ID_W-1:0]   rid;
        logic [31:0] exp_hits, exp_misses;
        int i, k, miss_seen;
        logic miss_ok;
        logic [ADDR_W-1:0] la, lb, lc, q0, q1, q2, d0;
        logic [31:0] wb_word_pat;

        exp_hits   = 0;
        exp_misses = 0;

        // ---------------------------------------------------------------- case 1
        // warm a line by refill, then two back-to-back hits at initiation interval 1
        la = '0;
        do_alloc(la);
        for (i = 0; i < LINE_WORDS; i = i + 1)
            do_refill(la, i, wpat(8'hA5, i), (i == LINE_WORDS - 1));

        @(negedge clk);
        lk_valid = 1'b1;
        lk_addr  = la;
        lk_we    = 1'b0;
        lk_id    = 4'd1;
        if (!lk_ready) begin
            $display("FAIL hit-after-refill lk_ready low on the first of two back-to-back lookups");
            $fatal(1, "case 1");
        end
        @(posedge clk);
        @(negedge clk);
        lk_addr = la + 4;
        lk_id   = 4'd2;
        if (!lk_ready) begin
            $display("FAIL hit-after-refill lk_ready low on the second of two back-to-back lookups");
            $fatal(1, "case 1");
        end
        @(posedge clk);
        @(negedge clk);
        lk_valid = 1'b0;
        lk_id    = '0;

        // the first lookup's result is on the bus in this cycle
        if (!res_valid) begin
            $display("FAIL hit-after-refill first lookup produced no result");
            $fatal(1, "case 1");
        end
        hit = res_hit; data = res_rdata; rid = res_id;
        if (hit !== 1'b1 || data !== wpat(8'hA5, 0) || rid !== 4'd1) begin
            $display("FAIL hit-after-refill first lookup hit=%b id=%0d data=%h want %h",
                     hit, rid, data, wpat(8'hA5, 0));
            $fatal(1, "case 1");
        end
        @(posedge clk);       // consumed; the second lookup completes here
        @(negedge clk);
        if (!res_valid) begin
            $display("FAIL hit-after-refill second lookup produced no result");
            $fatal(1, "case 1");
        end
        hit = res_hit; data = res_rdata; rid = res_id;
        if (hit !== 1'b1 || data !== wpat(8'hA5, 1) || rid !== 4'd2) begin
            $display("FAIL hit-after-refill second lookup hit=%b id=%0d data=%h want %h",
                     hit, rid, data, wpat(8'hA5, 1));
            $fatal(1, "case 1");
        end
        @(posedge clk);
        exp_hits = exp_hits + 2;

        // a hit only completes once its bank grant arrives
        @(negedge clk);
        lk_grant = 1'b0;
        lk_valid = 1'b1;
        lk_addr  = la + 4;
        lk_we    = 1'b0;
        lk_id    = 4'd3;
        if (!lk_ready) begin
            $display("FAIL hit-after-refill lk_ready low while accepting the grant-delayed lookup");
            $fatal(1, "case 1");
        end
        @(posedge clk);                       // accepted, but the bank is not granted
        @(negedge clk);
        lk_valid = 1'b0;
        lk_id    = '0;
        if (lk_bank_o !== 8'd1) begin
            $display("FAIL hit-after-refill lk_bank_o=%0d want 1", lk_bank_o);
            $fatal(1, "case 1");
        end
        for (i = 0; i < 4; i = i + 1) begin
            if (res_valid) begin
                $display("FAIL hit-after-refill lookup completed without its bank grant");
                $fatal(1, "case 1");
            end
            if (lk_ready) begin
                $display("FAIL hit-after-refill lk_ready high while the lookup still waits for its bank");
                $fatal(1, "case 1");
            end
            @(negedge clk);
        end
        lk_grant = 1'b1;
        wait_res(hit, data, rid);
        if (hit !== 1'b1 || data !== wpat(8'hA5, 1)) begin
            $display("FAIL hit-after-refill granted lookup hit=%b data=%h want %h",
                     hit, data, wpat(8'hA5, 1));
            $fatal(1, "case 1");
        end
        exp_hits = exp_hits + 1;
        $display("PASS hit-after-refill-ii1");

        // ---------------------------------------------------------------- case 2
        // one miss produces exactly one miss_valid pulse carrying the right line
        lb = 1 * LINE_BYTES;
        @(negedge clk);
        lk_valid = 1'b1;
        lk_addr  = lb + 8;
        lk_we    = 1'b0;
        lk_id    = 4'd0;
        while (!lk_ready) @(negedge clk);
        @(posedge clk);
        @(negedge clk);
        lk_valid = 1'b0;
        lk_id    = '0;

        miss_seen = 0;
        miss_ok   = 1'b1;
        hit       = 1'b1;
        for (i = 0; i < 10; i = i + 1) begin
            if (miss_valid) begin
                miss_seen = miss_seen + 1;
                if (miss_line !== lb) miss_ok = 1'b0;
                if (miss_word != 2) miss_ok = 1'b0;
            end
            if (res_valid) hit = res_hit;
            @(negedge clk);
        end
        if (miss_seen != 1 || !miss_ok) begin
            $display("FAIL single-miss pulses=%0d line_ok=%b", miss_seen, miss_ok);
            $fatal(1, "case 2");
        end
        if (hit !== 1'b0) begin
            $display("FAIL single-miss result reported a hit");
            $fatal(1, "case 2");
        end
        exp_misses = exp_misses + 1;
        $display("PASS single-miss-pulse");

        // ---------------------------------------------------------------- case 3
        // a tag match with a clear valid bit is a miss, never stale data
        lc = 2 * LINE_BYTES;
        do_alloc(lc);
        do_refill(lc, 0, wpat(8'hC7, 0), 1'b0);
        do_lookup(lc + 0, 1'b0, '0, '0, 4'd0, hit, data);
        if (hit !== 1'b1 || data !== wpat(8'hC7, 0)) begin
            $display("FAIL valid-bitmap-word0 refilled word did not hit, hit=%b data=%h", hit, data);
            $fatal(1, "case 3");
        end
        exp_hits = exp_hits + 1;
        do_lookup(lc + 4, 1'b0, '0, '0, 4'd0, hit, data);
        if (hit !== 1'b0) begin
            $display("FAIL valid-bitmap-word1 tag matched with a clear valid bit and reported a hit");
            $fatal(1, "case 3");
        end
        exp_misses = exp_misses + 1;
        $display("PASS clear-valid-bit-is-a-miss");

        // ---------------------------------------------------------------- case 4
        // a byte write over an existing word changes only the masked bytes
        do_lookup(la + 8, 1'b0, '0, '0, 4'd0, hit, data);
        if (hit !== 1'b1 || data !== wpat(8'hA5, 2)) begin
            $display("FAIL byte-write pre-read hit=%b data=%h want %h", hit, data, wpat(8'hA5, 2));
            $fatal(1, "case 4");
        end
        exp_hits = exp_hits + 1;
        do_lookup(la + 8, 1'b1, 32'h11223344, 4'b0010, 4'd0, hit, data);
        if (hit !== 1'b1) begin
            $display("FAIL byte-write write hit reported a miss");
            $fatal(1, "case 4");
        end
        exp_hits = exp_hits + 1;
        do_lookup(la + 8, 1'b0, '0, '0, 4'd0, hit, data);
        if (hit !== 1'b1 || data !== ((wpat(8'hA5, 2) & 32'hFFFF00FF) | 32'h00003300)) begin
            $display("FAIL byte-write masked merge data=%h want %h", data,
                     ((wpat(8'hA5, 2) & 32'hFFFF00FF) | 32'h00003300));
            $fatal(1, "case 4");
        end
        exp_hits = exp_hits + 1;
        do_lookup(la + 4, 1'b0, '0, '0, 4'd0, hit, data);
        if (hit !== 1'b1 || data !== wpat(8'hA5, 1)) begin
            $display("FAIL byte-write neighbour word changed, data=%h want %h", data, wpat(8'hA5, 1));
            $fatal(1, "case 4");
        end
        exp_hits = exp_hits + 1;
        $display("PASS byte-masked-write");

        // ---------------------------------------------------------------- case 5
        // a non-last refill never frees the reserved way, and no later alloc takes it
        q0 = 3 * LINE_BYTES;
        q1 = q0 + SET_STRIDE;
        q2 = q0 + 2 * SET_STRIDE;
        do_alloc(q0);
        do_refill(q0, 0, wpat(8'h51, 0), 1'b0);      // reservation must survive this
        do_alloc(q1);                                 // same set, must take another way
        for (i = 0; i < LINE_WORDS; i = i + 1)
            do_refill(q1, i, wpat(8'h52, i), (i == LINE_WORDS - 1));
        do_lookup(q1 + 8, 1'b0, '0, '0, 4'd0, hit, data);
        if (hit !== 1'b1 || data !== wpat(8'h52, 2)) begin
            $display("FAIL reservation-second-line hit=%b data=%h want %h", hit, data, wpat(8'h52, 2));
            $fatal(1, "case 5");
        end
        exp_hits = exp_hits + 1;
        do_alloc(q2);                                 // must evict q1's way, never the reserved one
        do_lookup(q0, 1'b0, '0, '0, 4'd0, hit, data);
        if (hit !== 1'b1 || data !== wpat(8'h51, 0)) begin
            $display("FAIL reservation-way-taken refilled word of the reserved line hit=%b data=%h want %h",
                     hit, data, wpat(8'h51, 0));
            $fatal(1, "case 5");
        end
        exp_hits = exp_hits + 1;
        for (i = 0; i < LINE_WORDS; i = i + 1)
            do_refill(q2, i, wpat(8'h53, i), (i == LINE_WORDS - 1));
        do_lookup(q2, 1'b0, '0, '0, 4'd0, hit, data);
        if (hit !== 1'b1 || data !== wpat(8'h53, 0)) begin
            $display("FAIL reservation-third-line hit=%b data=%h want %h", hit, data, wpat(8'h53, 0));
            $fatal(1, "case 5");
        end
        exp_hits = exp_hits + 1;
        // a beat presented without a grant must not touch the array
        do_refill_nogrant(q0, 1, 32'hBAD0BAD1);
        do_lookup(q0 + 4, 1'b0, '0, '0, 4'd0, hit, data);
        if (hit !== 1'b0) begin
            $display("FAIL refill-without-grant a denied beat was written, hit=%b data=%h", hit, data);
            $fatal(1, "case 5");
        end
        exp_misses = exp_misses + 1;
        for (i = 1; i < LINE_WORDS; i = i + 1)
            do_refill(q0, i, wpat(8'h51, i), (i == LINE_WORDS - 1));
        do_lookup(q0 + (LINE_WORDS - 1) * 4, 1'b0, '0, '0, 4'd0, hit, data);
        if (hit !== 1'b1 || data !== wpat(8'h51, LINE_WORDS - 1)) begin
            $display("FAIL reservation-first-line-lost hit=%b data=%h want %h", hit, data,
                     wpat(8'h51, LINE_WORDS - 1));
            $fatal(1, "case 5");
        end
        exp_hits = exp_hits + 1;
        $display("PASS reservation-survives-partial-refill");

        // ---------------------------------------------------------------- case 6
        // a dirty victim raises wb_valid with its own data before its way is reused
        d0 = 4 * LINE_BYTES;
        for (k = 0; k < WAYS; k = k + 1) begin
            do_alloc(d0 + k * SET_STRIDE);
            for (i = 0; i < LINE_WORDS; i = i + 1)
                do_refill(d0 + k * SET_STRIDE, i, wpat(8'h60 + k[7:0], i),
                          (i == LINE_WORDS - 1));
        end
        for (k = 0; k < WAYS; k = k + 1) begin
            do_lookup(d0 + k * SET_STRIDE, 1'b1, {24'h0, 8'hD0 + k[7:0]}, 4'b0001,
                      4'd0, hit, data);
            if (hit !== 1'b1) begin
                $display("FAIL dirty-victim write to way line %0d missed", k);
                $fatal(1, "case 6");
            end
            exp_hits = exp_hits + 1;
        end
        wb_ev = 0;
        do_alloc(d0 + WAYS * SET_STRIDE);             // every way in the set is valid+dirty
        for (i = 0; i < LINE_WORDS; i = i + 1)
            do_refill(d0 + WAYS * SET_STRIDE, i, wpat(8'h6F, i), (i == LINE_WORDS - 1));
        do_lookup(d0 + WAYS * SET_STRIDE + 4, 1'b0, '0, '0, 4'd0, hit, data);
        if (hit !== 1'b1 || data !== wpat(8'h6F, 1)) begin
            $display("FAIL dirty-victim refill-into-evicted-way hit=%b data=%h want %h",
                     hit, data, wpat(8'h6F, 1));
            $fatal(1, "case 6");
        end
        exp_hits = exp_hits + 1;
        if (wb_ev !== LINE_WORDS) begin
            $display("FAIL dirty-victim write-back words=%0d want %0d", wb_ev, LINE_WORDS);
            $fatal(1, "case 6");
        end
        wb_word_pat = (wpat(8'h60, 0) & 32'hFFFFFF00) | 32'h000000D0;
        for (i = 0; i < LINE_WORDS; i = i + 1) begin
            if (wb_ev_line[i] !== d0 || wb_ev_word[i] !== i[7:0] ||
                wb_ev_data[i] !== (i == 0 ? wb_word_pat : wpat(8'h60, i))) begin
                $display("FAIL dirty-victim write-back word %0d line=%h want %h data=%h want %h",
                         i, wb_ev_line[i], d0, wb_ev_data[i],
                         (i == 0 ? wb_word_pat : wpat(8'h60, i)));
                $fatal(1, "case 6");
            end
        end
        do_lookup(d0, 1'b0, '0, '0, 4'd0, hit, data);
        if (hit !== 1'b0) begin
            $display("FAIL dirty-victim evicted line still reports a hit");
            $fatal(1, "case 6");
        end
        exp_misses = exp_misses + 1;
        $display("PASS dirty-victim-writeback");

        // ---------------------------------------------------------------- counters
        if (stat_hits !== exp_hits || stat_misses !== exp_misses || stat_writebacks !== 32'd1) begin
            $display("FAIL counters hits=%0d want %0d misses=%0d want %0d writebacks=%0d want 1",
                     stat_hits, exp_hits, stat_misses, exp_misses, stat_writebacks);
            $fatal(1, "counters");
        end
        $display("PASS counters hits=%0d misses=%0d writebacks=%0d",
                 stat_hits, stat_misses, stat_writebacks);
    endtask

    initial begin
        repeat (3) @(posedge clk);
        rst_n = 1'b1;
        repeat (2) @(posedge clk);
        run_tests;
        $display("PASS all");
        $finish;
    end
endmodule
