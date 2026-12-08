// Unit test for mshr_controller: miss tracking, waiter merging, the release rule and
// the two counters. Every case prints PASS <case>; any failure prints FAIL <case>.
`timescale 1ns/1ps
`include "cache_config.svh"

module tb_mshr;
    localparam int LINE_WORDS = `CACHE_LINE_WORDS;
    localparam int ADDR_W     = `CACHE_ADDR_W;
    localparam int DATA_W     = `CACHE_DATA_W;
    localparam int ID_W       = `CACHE_ID_W;
    localparam int MSHRS      = `CACHE_MSHRS;
    localparam int WAITERS    = `CACHE_WAITERS;
    localparam int LINE_STRIDE = `CACHE_LINE_BYTES;

    logic clk = 1'b0;
    logic rst_n = 1'b0;

    logic                    alloc_valid = 1'b0;
    logic [ADDR_W-1:0]       alloc_line  = '0;
    logic [LINE_WORDS-1:0]   alloc_word  = '0;
    logic [ID_W-1:0]         alloc_id    = '0;
    logic                    alloc_ok;
    logic                    alloc_merge;
    logic [31:0]             alloc_idx;

    logic                    fill_valid = 1'b0;
    logic [31:0]             fill_idx   = '0;
    logic [LINE_WORDS-1:0]   fill_word  = '0;
    logic [DATA_W-1:0]       fill_data  = '0;
    logic                    fill_last  = 1'b0;
    logic                    fill_done;

    logic                    wtr_valid;
    logic                    wtr_ready = 1'b0;
    logic [ID_W-1:0]         wtr_id;
    logic [LINE_WORDS-1:0]   wtr_word;
    logic [DATA_W-1:0]       wtr_data;

    logic                    full;
    logic [MSHRS-1:0]        busy;
    logic [MSHRS-1:0][ADDR_W-1:0] line_out;
    logic [31:0]             occupied_cycles;
    logic [31:0]             stat_merges;

    mshr_controller dut (
        .clk(clk), .rst_n(rst_n),
        .alloc_valid(alloc_valid), .alloc_line(alloc_line), .alloc_word(alloc_word),
        .alloc_id(alloc_id), .alloc_ok(alloc_ok), .alloc_merge(alloc_merge),
        .alloc_idx(alloc_idx),
        .fill_valid(fill_valid), .fill_idx(fill_idx), .fill_word(fill_word),
        .fill_data(fill_data), .fill_last(fill_last), .fill_done(fill_done),
        .wtr_valid(wtr_valid), .wtr_ready(wtr_ready), .wtr_id(wtr_id),
        .wtr_word(wtr_word), .wtr_data(wtr_data),
        .full(full), .busy(busy), .line(line_out),
        .occupied_cycles(occupied_cycles), .stat_merges(stat_merges)
    );

    always #5 clk = ~clk;

    localparam logic [ADDR_W-1:0] LINE_A = 32'h0000_1000;
    localparam logic [ADDR_W-1:0] LINE_B = 32'h0000_1000 + LINE_STRIDE;

    int              ref_occ;
    int              done_pulses;
    int              cases_run;
    integer          k, m;
    logic            a_ok, a_merge, a_full, b_done;
    logic [31:0]     a_idx;
    logic [ID_W-1:0] t_id;
    logic [LINE_WORDS-1:0] t_word;
    logic [DATA_W-1:0]     t_data;

    int                    idx_seen [0:MSHRS-1];
    logic [ID_W-1:0]       gw_id    [0:3];
    logic [LINE_WORDS-1:0] gw_word  [0:3];
    logic [DATA_W-1:0]     gw_data  [0:3];

    // Area under the busy bitmap, sampled on the falling edge (registered state is
    // settled there, and the DUT adds the same value at the following rising edge).
    always @(negedge clk) if (rst_n) ref_occ = ref_occ + $countones(busy);
    always @(negedge clk) if (rst_n && fill_done) done_pulses = done_pulses + 1;

    // Invariant 1: two entries never track the same line.
    always @(posedge clk) if (rst_n) begin
        for (k = 0; k < MSHRS; k = k + 1)
            for (m = k + 1; m < MSHRS; m = m + 1)
                if (busy[k] && busy[m] && line_out[k] == line_out[m]) begin
                    $display("FAIL duplicate-line: entries %0d and %0d both track %h",
                             k, m, line_out[k]);
                    $fatal(1, "two entries on one line");
                end
    end

    function automatic logic [DATA_W-1:0] pdat(input integer w);
        pdat = DATA_W'(32'hA5A5_0000 | (w & 32'hffff));
    endfunction

    function automatic logic [ID_W-1:0] pid(input integer w);
        pid = ID_W'(4'h8 + w);
    endfunction

    task automatic fail(input string name, input string msg);
        begin
            $display("FAIL %0s: %0s", name, msg);
            $fatal(1, "case %0s failed", name);
        end
    endtask

    task automatic pass(input string name);
        begin
            cases_run = cases_run + 1;
            $display("PASS %0s", name);
        end
    endtask

    task automatic reset_dut;
        begin
            @(negedge clk);
            rst_n = 1'b0;
            alloc_valid = 1'b0; alloc_line = '0; alloc_word = '0; alloc_id = '0;
            fill_valid = 1'b0; fill_idx = '0; fill_word = '0; fill_data = '0; fill_last = 1'b0;
            wtr_ready = 1'b0;
            repeat (3) @(negedge clk);
            ref_occ = 0;
            done_pulses = 0;
            @(negedge clk);
            rst_n = 1'b1;
            repeat (3) @(negedge clk);
            #1;
        end
    endtask

    task automatic do_alloc(input logic [ADDR_W-1:0] ln, input logic [LINE_WORDS-1:0] wd,
                            input logic [ID_W-1:0] id);
        begin
            @(negedge clk);
            alloc_valid = 1'b1; alloc_line = ln; alloc_word = wd; alloc_id = id;
            #1;
            a_ok = alloc_ok; a_merge = alloc_merge; a_idx = alloc_idx; a_full = full;
            @(posedge clk);
            @(negedge clk);
            alloc_valid = 1'b0;
            #1;
        end
    endtask

    task automatic do_beat(input integer idx, input logic [LINE_WORDS-1:0] wd,
                           input logic [DATA_W-1:0] d, input logic last);
        begin
            @(negedge clk);
            fill_valid = 1'b1; fill_idx = idx[31:0]; fill_word = wd;
            fill_data = d; fill_last = last;
            @(posedge clk);
            @(negedge clk);
            fill_valid = 1'b0; fill_last = 1'b0;
            b_done = fill_done;
            #1;
        end
    endtask

    task automatic do_drain(output logic [ID_W-1:0] oid, output logic [LINE_WORDS-1:0] oword,
                            output logic [DATA_W-1:0] odata);
        begin
            @(negedge clk);
            if (!wtr_valid) fail("waiter-stream", "do_drain called with wtr_valid low");
            oid = wtr_id; oword = wtr_word; odata = wtr_data;
            wtr_ready = 1'b1;
            @(posedge clk);
            @(negedge clk);
            wtr_ready = 1'b0;
            #1;
        end
    endtask

    // ---------------------------------------------------------------- case 1
    task automatic case_alloc_full;
        integer i, j, e;
        begin
            reset_dut();
            for (i = 0; i < MSHRS; i = i + 1) begin
                do_alloc(LINE_A + i * LINE_STRIDE, i, ID_W'(i + 1));
                if (!a_ok || a_merge)
                    fail("alloc-full", "an independent alloc was rejected or merged");
                if (a_full) fail("alloc-full", "full asserted while a free entry exists");
                if (a_idx >= MSHRS) fail("alloc-full", "alloc_idx out of range");
                for (j = 0; j < i; j = j + 1)
                    if (idx_seen[j] == int'(a_idx))
                        fail("alloc-full", "two allocs got the same entry index");
                idx_seen[i] = int'(a_idx);
            end
            if ($countones(busy) != MSHRS)
                fail("alloc-full", "not every allocation became busy");
            // fifth: no free entry, distinct line -> full, nothing accepted
            do_alloc(LINE_A + (MSHRS + 4) * LINE_STRIDE, '0, ID_W'(MSHRS + 1));
            if (!a_full) fail("alloc-full", "fifth alloc did not report full");
            if (a_ok)    fail("alloc-full", "fifth alloc reported alloc_ok");
            if ($countones(busy) != MSHRS) fail("alloc-full", "fifth alloc changed the entry set");
            @(negedge clk); #1;
            if ($countones(busy) != MSHRS) fail("alloc-full", "an entry was dropped under backpressure");
            pass("alloc-full");
        end
    endtask

    // ---------------------------------------------------------------- case 2
    task automatic case_merge;
        integer e0, w, mbase;
        begin
            reset_dut();
            mbase = int'(stat_merges);
            do_alloc(LINE_A, '0, pid(0));
            if (!a_ok || a_merge) fail("merge-one-line", "first alloc of the line was not a new entry");
            e0 = int'(a_idx);
            for (w = 1; w < 4; w = w + 1) begin
                do_alloc(LINE_A, LINE_WORDS'(w), pid(w));
                if (!a_ok)     fail("merge-one-line", "merge into a live entry was refused");
                if (!a_merge)  fail("merge-one-line", "second request for the line did not merge");
                if (int'(a_idx) != e0) fail("merge-one-line", "merge named a different entry");
            end
            if (int'(stat_merges) - mbase != 3)
                fail("merge-one-line", "stat_merges did not count three appends");
            // Waiter list is now full (WAITERS == 4): one more request for the same line
            // must backpressure, not corrupt the ring.
            do_alloc(LINE_A, '0, pid(0));
            if (!a_full) fail("merge-one-line", "a full waiter list did not report full");
            if (a_ok)    fail("merge-one-line", "a full waiter list still reported alloc_ok");
            @(negedge clk); #1;
            if ($countones(busy) != 1)
                fail("merge-one-line", "more than one entry is busy for a single line");
            if (!busy[e0]) fail("merge-one-line", "the entry for the line is not busy");
            for (k = 0; k < MSHRS; k = k + 1)
                if (busy[k] && line_out[k] != LINE_A)
                    fail("merge-one-line", "a busy entry tracks the wrong line");
            pass("merge-one-line");
        end
    endtask

    // ---------------------------------------------------------------- case 3
    task automatic case_waiter_words;
        integer e0, w, n, seen;
        begin
            reset_dut();
            do_alloc(LINE_A, '0, pid(0));
            if (!a_ok || a_merge) fail("waiter-words", "entry for the line was not allocated");
            e0 = int'(a_idx);
            for (w = 1; w < 4; w = w + 1) begin
                do_alloc(LINE_A, LINE_WORDS'(w), pid(w));
                if (!a_ok || !a_merge || int'(a_idx) != e0)
                    fail("waiter-words", "waiter append failed");
            end
            if (wtr_valid) fail("waiter-words", "a waiter was served before its word arrived");

            n = 0; seen = 0;
            for (w = 0; w < LINE_WORDS; w = w + 1) begin
                do_beat(e0, LINE_WORDS'(w), pdat(w), (w == LINE_WORDS - 1));
                while (wtr_valid) begin
                    do_drain(t_id, t_word, t_data);
                    if (n > 3) fail("waiter-words", "more waiters came out than were queued");
                    gw_id[n] = t_id; gw_word[n] = t_word; gw_data[n] = t_data;
                    n = n + 1;
                end
            end
            if (n != 4) fail("waiter-words", "the four waiters did not all come out");
            for (k = 0; k < 4; k = k + 1) begin
                if (gw_word[k] >= 4) fail("waiter-words", "waiting word index out of range");
                if (gw_id[k] != pid(int'(gw_word[k])))
                    fail("waiter-words", "a waiter came back with the wrong ID");
                if (gw_data[k] !== pdat(int'(gw_word[k])))
                    fail("waiter-words", "a waiter came back with the wrong word data");
                seen = seen | (1 << int'(gw_word[k]));
            end
            if (seen != 4'b1111) fail("waiter-words", "waiter word indices were not distinct");
            if (wtr_valid) fail("waiter-words", "a waiter is still queued after all were served");
            if ($countones(busy) != 0) fail("waiter-words", "the entry was not released");
            if (done_pulses != 1) fail("waiter-words", "fill_done did not pulse exactly once");
            pass("waiter-words");
        end
    endtask

    // ---------------------------------------------------------------- case 4
    task automatic case_release;
        integer e0, w, n;
        begin
            reset_dut();
            do_alloc(LINE_A, '0, pid(0));
            if (!a_ok || a_merge) fail("release-on-last-beat", "entry was not allocated");
            e0 = int'(a_idx);
            n = 0;
            for (w = 0; w < LINE_WORDS; w = w + 1) begin
                do_beat(e0, LINE_WORDS'(w), pdat(w), (w == LINE_WORDS - 1));
                while (wtr_valid) begin
                    do_drain(t_id, t_word, t_data);
                    if (t_word != '0 || t_data !== pdat(0))
                        fail("release-on-last-beat", "waiter payload is wrong");
                    n = n + 1;
                end
                if (w < LINE_WORDS - 1) begin
                    if (!busy[e0])
                        fail("release-on-last-beat", "a non-last beat released the entry");
                    if (b_done)
                        fail("release-on-last-beat", "fill_done pulsed on a non-last beat");
                    if (done_pulses != 0)
                        fail("release-on-last-beat", "fill_done pulsed before the last beat");
                end
            end
            if (n != 1) fail("release-on-last-beat", "the single waiter did not leave once");
            if (!b_done) fail("release-on-last-beat", "fill_done did not pulse on the last beat");
            if (busy[e0]) fail("release-on-last-beat", "the entry survived the last beat");
            if (done_pulses != 1) fail("release-on-last-beat", "fill_done count is wrong");
            pass("release-on-last-beat");
        end
    endtask

    // ---------------------------------------------------------------- case 5
    task automatic case_waiter_blocks;
        integer e0, w, lastw;
        begin
            reset_dut();
            lastw = LINE_WORDS - 1;
            do_alloc(LINE_A, LINE_WORDS'(lastw), pid(lastw));
            if (!a_ok || a_merge) fail("waiter-blocks-release", "entry was not allocated");
            e0 = int'(a_idx);
            for (w = 0; w < lastw; w = w + 1) begin
                do_beat(e0, LINE_WORDS'(w), pdat(w), 1'b0);
                if (wtr_valid)
                    fail("waiter-blocks-release", "a waiter was served before its word arrived");
                if (!busy[e0])
                    fail("waiter-blocks-release", "the entry left before the last beat");
            end
            do_beat(e0, LINE_WORDS'(lastw), pdat(lastw), 1'b1);
            if (b_done)
                fail("waiter-blocks-release", "fill_done pulsed while a waiter was still queued");
            if (!busy[e0])
                fail("waiter-blocks-release", "the entry was freed with a waiter still queued");
            if (!wtr_valid)
                fail("waiter-blocks-release", "the last waiter's word did not become available");
            do_drain(t_id, t_word, t_data);
            if (t_word != LINE_WORDS'(lastw) || t_id != pid(lastw) || t_data !== pdat(lastw))
                fail("waiter-blocks-release", "the queued waiter came out with the wrong payload");
            if (!fill_done)
                fail("waiter-blocks-release", "fill_done did not pulse once the last waiter left");
            if (busy[e0])
                fail("waiter-blocks-release", "the entry was not freed after the last waiter left");
            if (done_pulses != 1)
                fail("waiter-blocks-release", "fill_done pulsed more than once");
            pass("waiter-blocks-release");
        end
    endtask

    // ---------------------------------------------------------------- case 6
    task automatic case_occupied;
        integer e0, e1, w;
        begin
            reset_dut();
            do_alloc(LINE_A, '0, pid(0));
            if (!a_ok) fail("occupied-cycles", "line A was not allocated");
            e0 = int'(a_idx);
            do_alloc(LINE_B, LINE_WORDS'(1), pid(1));
            if (!a_ok) fail("occupied-cycles", "line B was not allocated");
            e1 = int'(a_idx);
            if (e0 == e1) fail("occupied-cycles", "two lines share one entry");

            for (w = 0; w < LINE_WORDS; w = w + 1) begin
                do_beat(e0, LINE_WORDS'(w), pdat(w), (w == LINE_WORDS - 1));
                while (wtr_valid) do_drain(t_id, t_word, t_data);
                for (k = 0; k < MSHRS; k = k + 1)
                    if (busy[k] && line_out[k] != LINE_A && line_out[k] != LINE_B)
                        fail("occupied-cycles", "an entry tracks an unexpected line");
            end
            for (w = 0; w < LINE_WORDS; w = w + 1) begin
                do_beat(e1, LINE_WORDS'(w), pdat(w), (w == LINE_WORDS - 1));
                while (wtr_valid) do_drain(t_id, t_word, t_data);
            end
            if ($countones(busy) != 0) fail("occupied-cycles", "entries were not all released");
            repeat (3) @(negedge clk);
            #1;
            if (occupied_cycles !== ref_occ[31:0])
                fail("occupied-cycles", $sformatf("occupied_cycles=%0d reference=%0d",
                                                  occupied_cycles, ref_occ));
            if (occupied_cycles == 0) fail("occupied-cycles", "the counter never moved");
            pass("occupied-cycles");
        end
    endtask

    initial begin
        cases_run = 0;
        ref_occ = 0;
        done_pulses = 0;
        case_alloc_full();
        case_merge();
        case_waiter_words();
        case_release();
        case_waiter_blocks();
        case_occupied();
        $display("DONE %0d/%0d cases passed (line_words=%0d, mshrs=%0d, waiters=%0d)",
                 cases_run, 6, LINE_WORDS, MSHRS, WAITERS);
        $finish;
    end

    initial begin
        #200000;
        $display("FAIL watchdog: simulation did not finish");
        $fatal(1, "timeout");
    end
endmodule
