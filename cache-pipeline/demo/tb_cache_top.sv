// Demo and trace testbench for cache_top.
//
// Seven directed demos (A..G) print one PASS/FAIL line each. Every expected load
// value comes from this file's own architectural array, never from a value the cache
// returned. A per-ID scoreboard counts accepted requests and responses, so a
// duplicate or a lost response is measured here and not taken on trust from the DUT.
//
// Two optional modes:
//   +TRACE=<name>   replay traces/<name>.txt in the CONTRACT format
//   +BREAK_DATA     (or -DBREAK_DATA at compile time) flip one bit in every word the
//                   memory model returns, so the data checker must catch it.
`timescale 1ns/1ps
`include "cache_config.svh"

module tb_cache_top;
    localparam int ADDR_W     = `CACHE_ADDR_W;
    localparam int DATA_W     = `CACHE_DATA_W;
    localparam int ID_W       = `CACHE_ID_W;
    localparam int LINE_WORDS = `CACHE_LINE_WORDS;
    localparam int MSHRS      = `CACHE_MSHRS;
    localparam int SB_DEPTH   = `CACHE_SB_DEPTH;
    localparam int N_IDS      = 1 << ID_W;
    localparam int MEM_LAT    = 4;
    localparam int MEM_WORDS  = 1 << 17;
    localparam int LINE_BYTES = LINE_WORDS * 4;

    logic clk = 1'b0;
    logic rst_n = 1'b0;
    always #5 clk = ~clk;

    // ---------------- CPU side
    logic              cpu_req_valid = 1'b0;
    logic              cpu_req_ready;
    logic [ADDR_W-1:0] cpu_req_addr = '0;
    logic              cpu_req_we = 1'b0;
    logic [DATA_W-1:0] cpu_req_wdata = '0;
    logic [3:0]        cpu_req_wmask = '0;
    logic [ID_W-1:0]   cpu_req_id = '0;

    logic              cpu_rsp_valid;
    logic              cpu_rsp_ready = 1'b1;
    logic [DATA_W-1:0] cpu_rsp_rdata;
    logic [ID_W-1:0]   cpu_rsp_id;
    logic              cpu_rsp_error;

    // ---------------- memory side
    logic              mem_req_valid;
    logic              mem_req_ready;
    logic [ADDR_W-1:0] mem_req_addr;
    logic              mem_req_we;
    logic [DATA_W-1:0] mem_req_wdata;
    logic [3:0]        mem_req_wmask;
    logic [ID_W-1:0]   mem_req_id;

    logic              mem_rsp_valid;
    logic              mem_rsp_ready;
    logic [DATA_W-1:0] mem_rsp_data;
    logic [7:0]        mem_rsp_beat;
    logic              mem_rsp_last;
    logic [ID_W-1:0]   mem_rsp_id;
    logic              mem_rsp_error = 1'b0;

    logic [31:0] stat_cycles, stat_accepted, stat_completed, stat_hits, stat_misses;
    logic [31:0] stat_merges, stat_retries, stat_bank_stalls, stat_mem_reads;
    logic [31:0] stat_mem_writes, stat_writebacks, stat_mshr_occupied;
    logic [MSHRS-1:0]             mshr_busy;
    logic [MSHRS-1:0][ADDR_W-1:0] mshr_line;

    cache_top dut (
        .clk(clk), .rst_n(rst_n),
        .cpu_req_valid(cpu_req_valid), .cpu_req_ready(cpu_req_ready),
        .cpu_req_addr(cpu_req_addr), .cpu_req_we(cpu_req_we),
        .cpu_req_wdata(cpu_req_wdata), .cpu_req_wmask(cpu_req_wmask),
        .cpu_req_id(cpu_req_id),
        .cpu_rsp_valid(cpu_rsp_valid), .cpu_rsp_ready(cpu_rsp_ready),
        .cpu_rsp_rdata(cpu_rsp_rdata), .cpu_rsp_id(cpu_rsp_id),
        .cpu_rsp_error(cpu_rsp_error),
        .mem_req_valid(mem_req_valid), .mem_req_ready(mem_req_ready),
        .mem_req_addr(mem_req_addr), .mem_req_we(mem_req_we),
        .mem_req_wdata(mem_req_wdata), .mem_req_wmask(mem_req_wmask),
        .mem_req_id(mem_req_id),
        .mem_rsp_valid(mem_rsp_valid), .mem_rsp_ready(mem_rsp_ready),
        .mem_rsp_data(mem_rsp_data), .mem_rsp_beat(mem_rsp_beat),
        .mem_rsp_last(mem_rsp_last), .mem_rsp_id(mem_rsp_id),
        .mem_rsp_error(mem_rsp_error),
        .stat_cycles(stat_cycles), .stat_accepted(stat_accepted),
        .stat_completed(stat_completed), .stat_hits(stat_hits),
        .stat_misses(stat_misses), .stat_merges(stat_merges),
        .stat_retries(stat_retries), .stat_bank_stalls(stat_bank_stalls),
        .stat_mem_reads(stat_mem_reads), .stat_mem_writes(stat_mem_writes),
        .stat_writebacks(stat_writebacks), .stat_mshr_occupied(stat_mshr_occupied),
        .mshr_busy(mshr_busy), .mshr_line(mshr_line)
    );

    // ---------------- reference memory
    // ref_mem is the backing store the DUT reads and writes. arch_mem is what the
    // program must observe: it is updated when a store is accepted, so a load that
    // is in flight while later stores retire still checks against the value that was
    // current when the load was issued.
    logic [DATA_W-1:0] ref_mem  [0:MEM_WORDS-1];
    logic [DATA_W-1:0] arch_mem [0:MEM_WORDS-1];

    function automatic logic [DATA_W-1:0] init_word(input longint idx);
        logic [63:0] mix;
        mix = (idx + 64'd1) * 64'h9E37_79B9_7F4A_7C15;
        init_word = mix[31:0] ^ 32'hA5A5_0000;
    endfunction

    `ifdef BREAK_DATA
    logic break_data = 1'b1;
    `else
    logic break_data = 1'b0;
    `endif

    function automatic logic [DATA_W-1:0] break_val(input logic [DATA_W-1:0] v);
        break_val = break_data ? (v ^ 32'h0000_0001) : v;
    endfunction

    function automatic logic [DATA_W-1:0] ref_word(input int widx);
        ref_word = ref_mem[widx % MEM_WORDS];
    endfunction

    // ---------------- memory model
    logic              rd_inflight   = 1'b0;
    logic              rsp_pending   = 1'b0;
    logic [ID_W-1:0]   rd_id         = '0;
    int                rd_wait       = 0;
    int                rd_widx       = 0;
    logic [DATA_W-1:0] rsp_data_q    = '0;
    logic [7:0]        rsp_beat_q    = '0;
    logic              rsp_last_q    = 1'b0;
    logic [ID_W-1:0]   rsp_id_q      = '0;
    int                ref_reads     = 0;
    int                ref_writes    = 0;

    assign mem_req_ready = !rd_inflight;
    assign mem_rsp_valid = rsp_pending;
    assign mem_rsp_data  = rsp_data_q;
    assign mem_rsp_beat  = rsp_beat_q;
    assign mem_rsp_last  = rsp_last_q;
    assign mem_rsp_id    = rsp_id_q;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rd_inflight <= 1'b0;
            rsp_pending <= 1'b0;
            rd_wait     <= 0;
            rd_widx     <= 0;
            rsp_beat_q  <= '0;
            rsp_last_q  <= 1'b0;
        end else begin
            if (rsp_pending && mem_rsp_ready) begin
                if (rsp_last_q) begin
                    rsp_pending <= 1'b0;
                    rsp_last_q  <= 1'b0;
                    rd_inflight <= 1'b0;
                    rd_widx     <= 0;
                    rsp_beat_q  <= '0;
                end else begin
                    rd_widx    <= rd_widx + 1;
                    rsp_beat_q <= rsp_beat_q + 1'b1;
                    rsp_data_q <= break_val(ref_word(rd_widx + 1));
                    rsp_last_q <= ((rsp_beat_q + 1) == (LINE_WORDS - 1));
                end
            end else if (!rsp_pending && rd_inflight) begin
                if (rd_wait == 0) begin
                    rsp_pending <= 1'b1;
                    rsp_beat_q  <= 8'd0;
                    rsp_data_q  <= break_val(ref_word(rd_widx));
                    rsp_last_q  <= (LINE_WORDS == 1);
                    rsp_id_q    <= rd_id;
                end else begin
                    rd_wait <= rd_wait - 1;
                end
            end

            if (mem_req_valid && mem_req_ready) begin
                if (mem_req_we) begin
                    for (int b = 0; b < 4; b++) begin
                        if (mem_req_wmask[b])
                            ref_mem[(mem_req_addr >> 2) % MEM_WORDS][b*8 +: 8]
                                <= mem_req_wdata[b*8 +: 8];
                    end
                    ref_writes <= ref_writes + 1;
                end else begin
                    rd_inflight <= 1'b1;
                    rd_widx     <= (mem_req_addr >> 2) % MEM_WORDS;
                    rd_id       <= mem_req_id;
                    rd_wait     <= MEM_LAT;
                    ref_reads   <= ref_reads + 1;
                end
            end
        end
    end

    // ---------------- scoreboard
    int                outstanding [0:N_IDS-1];
    logic [DATA_W-1:0] exp_data    [0:N_IDS-1];
    logic              exp_is_rd   [0:N_IDS-1];
    int                store_seq   [0:N_IDS-1];
    int                acc_total   = 0;
    int                rsp_total   = 0;
    int                cmp_total   = 0;
    int                store_accepted = 0;
    int                sb_dup      = 0;
    int                sb_lost     = 0;
    int                sb_data_err = 0;
    int                sb_proto_err = 0;
    int                tb_cycles   = 0;
    int                id_cursor   = 0;
    int                next_occ;
    integer            i, j;

    always @(posedge clk) if (rst_n) tb_cycles <= tb_cycles + 1;

    function automatic logic [DATA_W-1:0] arch_load(input logic [ADDR_W-1:0] addr);
        arch_load = arch_mem[(addr >> 2) % MEM_WORDS];
    endfunction

    task automatic arch_store(input logic [ADDR_W-1:0] addr,
                              input logic [DATA_W-1:0] data,
                              input logic [3:0] mask);
        int idx;
        idx = (addr >> 2) % MEM_WORDS;
        for (int b = 0; b < 4; b++) begin
            if (mask[b]) arch_mem[idx][b*8 +: 8] = data[b*8 +: 8];
        end
    endtask

    function automatic int outstanding_total;
        int t, k;
        t = 0;
        for (k = 0; k < N_IDS; k = k + 1) t = t + outstanding[k];
        outstanding_total = t;
    endfunction

    // Accept and completion are sampled once, at the edge where they handshake, and
    // the occupancy of every ID is written from a single expression so an accept and
    // a response in the same cycle cannot overwrite one another.
    always @(posedge clk) begin
        if (rst_n) begin
            if (cpu_req_valid && cpu_req_ready) begin
                acc_total <= acc_total + 1;
                if (cpu_req_we) begin
                    exp_is_rd[cpu_req_id] <= 1'b0;
                    arch_store(cpu_req_addr, cpu_req_wdata, cpu_req_wmask);
                    store_accepted <= store_accepted + 1;
                    store_seq[cpu_req_id] <= store_accepted + 1;
                end else begin
                    exp_is_rd[cpu_req_id] <= 1'b1;
                    exp_data[cpu_req_id]  <= arch_load(cpu_req_addr);
                end
            end

            if (cpu_rsp_valid) begin
                rsp_total <= rsp_total + 1;
                if (outstanding[cpu_rsp_id] == 0) begin
                    sb_dup <= sb_dup + 1;
                    $display("DUPLICATE id=%0d data=%h", cpu_rsp_id, cpu_rsp_rdata);
                end else begin
                    cmp_total <= cmp_total + 1;
                    if (exp_is_rd[cpu_rsp_id] && (cpu_rsp_rdata !== exp_data[cpu_rsp_id])) begin
                        sb_data_err <= sb_data_err + 1;
                        $display("DATA-ERROR id=%0d got=%h exp=%h",
                                 cpu_rsp_id, cpu_rsp_rdata, exp_data[cpu_rsp_id]);
                    end
                end
            end

            if (cpu_req_valid && cpu_req_ready && cpu_rsp_valid && (cpu_req_id == cpu_rsp_id)) begin
                sb_proto_err <= sb_proto_err + 1;
                $display("ID-COLLISION id=%0d accepted and answered in one cycle", cpu_req_id);
            end

            for (i = 0; i < N_IDS; i = i + 1) begin
                next_occ = outstanding[i]
                         + ((cpu_req_valid && cpu_req_ready && (cpu_req_id == i)) ? 1 : 0)
                         - ((cpu_rsp_valid && (cpu_rsp_id == i)) ? 1 : 0);
                outstanding[i] <= next_occ;
            end
        end
    end

    // ---------------- stimulus helpers
    int    demo_bad  = 0;
    int    demo_fails = 0;
    int    req_timeout = 0;
    string demo_why  = "";
    string trace_name;

    task automatic note(input string why);
        demo_bad = demo_bad + 1;
        if (demo_why.len() == 0) demo_why = why;
    endtask

    task automatic do_reset;
        int guard;
        int t;
        guard = 0;
        while ((outstanding_total() != 0) && (guard < 20000)) begin
            @(negedge clk);
            guard = guard + 1;
        end
        t = outstanding_total();
        if (t != 0) sb_lost = sb_lost + t;
        for (int k = 0; k < N_IDS; k++) outstanding[k] = 0;
        req_timeout   = 0;
        cpu_req_valid = 1'b0;
        rst_n = 1'b0;
        repeat (3) @(posedge clk);
        rst_n = 1'b1;
        repeat (2) @(posedge clk);
    endtask

    task automatic send_req(input logic [ADDR_W-1:0] addr,
                            input logic we,
                            input logic [DATA_W-1:0] wdata,
                            input logic [3:0] wmask,
                            input logic [ID_W-1:0] id);
        int guard;
        @(negedge clk);
        cpu_req_valid = 1'b1;
        cpu_req_addr  = addr;
        cpu_req_we    = we;
        cpu_req_wdata = wdata;
        cpu_req_wmask = wmask;
        cpu_req_id    = id;
        guard = 0;
        while (1) begin
            @(posedge clk);
            if (cpu_req_ready) break;
            guard = guard + 1;
            if (guard > 20000) begin
                req_timeout = 1;
                note("request-timeout");
                @(negedge clk);
                cpu_req_valid = 1'b0;
                return;
            end
            @(negedge clk);
        end
        @(negedge clk);
        cpu_req_valid = 1'b0;
    endtask

    task automatic get_rsp(output logic [DATA_W-1:0] data, output logic [ID_W-1:0] id);
        int guard;
        guard = 0;
        while (!cpu_rsp_valid && (guard < 20000)) begin
            @(negedge clk);
            guard = guard + 1;
        end
        if (!cpu_rsp_valid) begin
            note("response-timeout");
            data = 'x;
            id   = 'x;
            return;
        end
        data = cpu_rsp_rdata;
        id   = cpu_rsp_id;
        @(posedge clk);   // cpu_rsp_ready is held high, so the response leaves here
        @(negedge clk);
    endtask

    task automatic drain_check(input string label);
        int guard;
        guard = 0;
        while ((outstanding_total() != 0) && (guard < 20000)) begin
            @(negedge clk);
            guard = guard + 1;
        end
        if (outstanding_total() != 0) note({label, "-response-lost"});
    endtask

    // An id is free when no request with it is un-answered and any store that used it
    // has certainly left the store buffer. Four newer store accepts prove that,
    // because the buffer holds SB_DEPTH entries and drains in order.
    task automatic pick_id(output logic [ID_W-1:0] id, output logic ok);
        int k, off;
        k = 0;
        while (1) begin
            for (j = 0; j < N_IDS; j = j + 1) begin
                off = (id_cursor + j) % N_IDS;
                if ((outstanding[off] == 0) &&
                    ((store_seq[off] < 0) || ((store_accepted - store_seq[off]) >= SB_DEPTH))) begin
                    id = off[ID_W-1:0];
                    id_cursor = (off + 1) % N_IDS;
                    ok = 1'b1;
                    return;
                end
            end
            @(negedge clk);
            k = k + 1;
            if (k > 200000) begin
                id = '0;
                ok = 1'b0;
                return;
            end
        end
    endtask

    // ---------------- demos
    // Responses may return in any order, so a set of concurrent requests is checked
    // by matching each response id to the request that carried it.
    logic [ADDR_W-1:0] dm_addrs [0:7];
    logic [ID_W-1:0]   dm_ids   [0:7];
    logic [DATA_W-1:0] rsp_word [0:7];
    logic              rsp_seen [0:7];

    task automatic collect_responses(input int n);
        logic [DATA_W-1:0] d;
        logic [ID_W-1:0]   id;
        int idx;
        for (int k = 0; k < 8; k++) begin
            rsp_seen[k] = 1'b0;
            rsp_word[k] = '0;
        end
        for (int k = 0; k < n; k++) begin
            get_rsp(d, id);
            idx = -1;
            for (int m = 0; m < n; m++) begin
                if ((dm_ids[m] === id) && !rsp_seen[m]) idx = m;
            end
            if (idx < 0) note("unexpected-id");
            else begin
                rsp_seen[idx] = 1'b1;
                rsp_word[idx] = d;
                if (d !== arch_load(dm_addrs[idx])) note("data");
            end
        end
        for (int k = 0; k < n; k++) begin
            if (!rsp_seen[k]) note("missing-id");
        end
    endtask

    task automatic demo_a;
        logic [DATA_W-1:0] d;
        logic [ID_W-1:0]   id;
        int r0;
        logic [31:0] h0;
        demo_bad = 0; demo_why = "";
        do_reset();
        r0 = ref_reads;
        h0 = stat_hits;
        send_req(32'h0000_0040, 1'b0, '0, 4'h0, 4'd1);
        get_rsp(d, id);
        if (id !== 4'd1) note("miss-id");
        if (d !== arch_load(32'h0000_0040)) note("miss-data");
        if (ref_reads != r0 + 1) note("miss-reads");
        send_req(32'h0000_0044, 1'b0, '0, 4'h0, 4'd2);
        get_rsp(d, id);
        if (id !== 4'd2) note("hit-id");
        if (d !== arch_load(32'h0000_0044)) note("hit-data");
        if (ref_reads != r0 + 1) note("hit-extra-read");
        if (stat_hits == h0) note("no-hit-recorded");
        drain_check("A");
        if (demo_bad == 0) $display("PASS A");
        else begin $display("FAIL A %0s", demo_why); demo_fails = demo_fails + 1; end
    endtask

    task automatic demo_b;
        int r0;
        demo_bad = 0; demo_why = "";
        do_reset();
        r0 = ref_reads;
        for (int k = 0; k < 4; k++) begin
            dm_addrs[k] = 32'h0000_0100 + k * LINE_BYTES;
            dm_ids[k]   = k[ID_W-1:0] + 4'd1;
            send_req(dm_addrs[k], 1'b0, '0, 4'h0, dm_ids[k]);
        end
        collect_responses(4);
        if (ref_reads != r0 + 4) note("read-count");
        drain_check("B");
        if (demo_bad == 0) $display("PASS B");
        else begin $display("FAIL B %0s", demo_why); demo_fails = demo_fails + 1; end
    endtask

    task automatic demo_c;
        int r0;
        demo_bad = 0; demo_why = "";
        do_reset();
        r0 = ref_reads;
        for (int k = 0; k < 4; k++) begin
            dm_addrs[k] = 32'h0000_0200 + k * 4;
            dm_ids[k]   = k[ID_W-1:0] + 4'd1;
            send_req(dm_addrs[k], 1'b0, '0, 4'h0, dm_ids[k]);
        end
        collect_responses(4);
        if (ref_reads != r0 + 1) note("not-one-read");
        for (int a = 0; a < 4; a++)
            for (int b = a + 1; b < 4; b++)
                if (rsp_word[a] === rsp_word[b]) note("words-not-distinct");
        drain_check("C");
        if (demo_bad == 0) $display("PASS C");
        else begin $display("FAIL C %0s", demo_why); demo_fails = demo_fails + 1; end
    endtask

    task automatic demo_d;
        logic [DATA_W-1:0] d;
        logic [ID_W-1:0]   id;
        demo_bad = 0; demo_why = "";
        do_reset();
        send_req(32'h0000_0300, 1'b1, 32'hcafe_f00d, 4'hf, 4'd1);
        get_rsp(d, id);
        if (id !== 4'd1) note("store-ack-id");
        send_req(32'h0000_0300, 1'b0, '0, 4'h0, 4'd2);
        get_rsp(d, id);
        if (d !== 32'hcafe_f00d) note("store-then-load");
        drain_check("D");
        if (demo_bad == 0) $display("PASS D");
        else begin $display("FAIL D %0s", demo_why); demo_fails = demo_fails + 1; end
    endtask

    task automatic demo_e;
        int r0;
        demo_bad = 0; demo_why = "";
        do_reset();
        r0 = ref_reads;
        for (int k = 0; k < 6; k++) begin
            dm_addrs[k] = 32'h0000_0400 + k * LINE_BYTES;
            dm_ids[k]   = k[ID_W-1:0] + 4'd1;
            send_req(dm_addrs[k], 1'b0, '0, 4'h0, dm_ids[k]);
        end
        collect_responses(6);
        if (ref_reads != r0 + 6) note("read-count");
        drain_check("E");
        if (demo_bad == 0) $display("PASS E");
        else begin $display("FAIL E %0s", demo_why); demo_fails = demo_fails + 1; end
    endtask

    task automatic demo_f;
        logic [DATA_W-1:0] d;
        logic [ID_W-1:0]   id;
        demo_bad = 0; demo_why = "";
        do_reset();
        send_req(32'h0000_0500, 1'b1, 32'hdead_beef, 4'hf, 4'd1);
        get_rsp(d, id);
        send_req(32'h0000_0500, 1'b1, 32'h0000_00a5, 4'h1, 4'd2);
        get_rsp(d, id);
        send_req(32'h0000_0500, 1'b0, '0, 4'h0, 4'd3);
        get_rsp(d, id);
        if (d !== 32'hdead_bea5) note("byte-merge");
        if (d !== arch_load(32'h0000_0500)) note("arch-mismatch");
        drain_check("F");
        if (demo_bad == 0) $display("PASS F");
        else begin $display("FAIL F %0s", demo_why); demo_fails = demo_fails + 1; end
    endtask

    task automatic demo_g;
        logic [DATA_W-1:0] d;
        logic [ID_W-1:0]   id;
        demo_bad = 0; demo_why = "";
        do_reset();
        send_req(32'h0000_0600, 1'b1, 32'h1234_5678, 4'hf, 4'd1);
        get_rsp(d, id);
        if (id !== 4'd1) note("store-ack-id");
        send_req(32'h0000_0600, 1'b0, '0, 4'h0, 4'd2);
        get_rsp(d, id);
        if (d !== 32'h1234_5678) note("absent-line-store");
        drain_check("G");
        if (demo_bad == 0) $display("PASS G");
        else begin $display("FAIL G %0s", demo_why); demo_fails = demo_fails + 1; end
    endtask

    task automatic run_demos;
        int errors;
        int exit_code;
        do_reset();
        demo_a();
        demo_b();
        demo_c();
        demo_d();
        demo_e();
        demo_f();
        demo_g();
        sb_lost = sb_lost + outstanding_total();
        errors    = demo_fails + sb_dup + sb_lost + sb_data_err + sb_proto_err;
        exit_code = (errors != 0) ? 1 : 0;
        $display("DEMO A..G accepted=%0d completed=%0d mem_reads=%0d mem_writes=%0d duplicate=%0d lost=%0d errors=%0d exit=%0d",
                 acc_total, cmp_total, ref_reads, ref_writes, sb_dup, sb_lost, errors, exit_code);
        $display("data errors: %0d", sb_data_err);
        if (errors != 0) $fatal(1, "demo suite failed");
        $finish;
    endtask
    // ---------------- trace mode
    task automatic run_trace(input string name);
        integer fd;
        int     code;
        int     nreq;
        int     guard;
        int     parse_err;
        int     acc0, rsp0, rr0, rw0, dup0, err0, cyc0, lost_now;
        int     reqs, rsps, reads, writes, dup, errs, cycles, exit_code;
        int     stalled, loop_err;
        logic [ADDR_W-1:0] a;
        logic [31:0]       we_v, d_v, m_v;
        logic [ID_W-1:0]   id;
        logic              id_ok;
        string  line;
        string  path;

        do_reset();
        path = {"traces/", name, ".txt"};
        fd = $fopen(path, "r");
        if (fd == 0) begin
            $display("FAIL trace-file %0s", path);
            $display("TRACE %0s requests=0 responses=0 mem_reads=0 duplicate=0 lost=0 errors=1 cycles=0", name);
            $fatal(1, "missing trace file");
        end

        acc0 = acc_total; rsp0 = rsp_total; rr0 = ref_reads; rw0 = ref_writes;
        dup0 = sb_dup; err0 = sb_data_err + sb_proto_err; cyc0 = tb_cycles;
        parse_err = 0;
        nreq = 0;
        loop_err = 0;
        req_timeout = 0;

        while (!$feof(fd)) begin
            code = $fgets(line, fd);
            if (code <= 0) break;
            if (line.len() == 0) continue;
            if (line[0] == 8'h23) begin
                continue;
            end
            code = $sscanf(line, "%h %d %h %h", a, we_v, d_v, m_v);
            if (code != 4) begin
                if (line.len() > 1) begin
                    parse_err = parse_err + 1;
                    $display("FAIL trace-parse [%0s]", line);
                end
                continue;
            end
            pick_id(id, id_ok);
            if (!id_ok) begin
                $display("FAIL trace-stalled: no free id for request %0d", nreq + 1);
                loop_err = 1;
                break;
            end
            send_req(a, we_v[0], d_v, m_v[3:0], id);
            if (req_timeout) begin
                $display("FAIL trace-stalled: request %0d was never accepted", nreq + 1);
                loop_err = 1;
                break;
            end
            nreq = nreq + 1;
        end
        $fclose(fd);

        guard = 0;
        while ((outstanding_total() != 0) && (guard < 200000)) begin
            @(negedge clk);
            guard = guard + 1;
        end

        lost_now = outstanding_total();
        reqs   = acc_total - acc0;
        rsps   = rsp_total - rsp0;
        reads  = ref_reads - rr0;
        writes = ref_writes - rw0;
        dup    = sb_dup - dup0;
        errs   = (sb_data_err + sb_proto_err) - err0 + parse_err + loop_err;
        cycles = tb_cycles - cyc0;
        if (reqs != nreq) errs = errs + 1;
        exit_code = ((reqs == rsps) && (dup == 0) && (lost_now == 0) && (errs == 0)) ? 0 : 1;

        $display("TRACE %0s requests=%0d responses=%0d mem_reads=%0d duplicate=%0d lost=%0d errors=%0d cycles=%0d",
                 name, reqs, rsps, reads, dup, lost_now, errs, cycles);
        $display("TRACE_STATS %0s requests=%0d responses=%0d mem_reads=%0d mem_writes=%0d duplicate=%0d lost=%0d errors=%0d cycles=%0d",
                 name, reqs, rsps, reads, writes, dup, lost_now, errs, cycles);
        if (exit_code != 0) $fatal(1, "trace failed");
        $finish;
    endtask

    // ---------------- start
    initial begin
        for (int k = 0; k < N_IDS; k++) begin
            outstanding[k] = 0;
            exp_data[k]    = '0;
            exp_is_rd[k]   = 1'b0;
            store_seq[k]   = -1;
        end
        for (int k = 0; k < MEM_WORDS; k++) begin
            ref_mem[k]  = init_word(k);
            arch_mem[k] = init_word(k);
        end
        cpu_rsp_ready = 1'b1;
        if ($test$plusargs("BREAK_DATA")) break_data = 1'b1;
        if ($value$plusargs("TRACE=%s", trace_name)) begin
            run_trace(trace_name);
        end else begin
            run_demos();
        end
    end

    initial begin
        #10_000_000;
        $display("FAIL global-timeout");
        $fatal(1, "global timeout");
    end
endmodule
