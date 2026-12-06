// tb_exp002.sv
// EXP-002 RTL side: replay one directed trace through cache_top and write the two record
// streams PROTOCOL-EXP002.md specifies.
//
//   iverilog -g2012 -s tb_exp002 -o build/exp002/exp002a.vvp rtl/*.sv harness/tb_exp002.sv
//   vvp build/exp002/exp002a.vvp +TRACE=trace/directed/exp002a.trace \
//       +EVENTS=results/compare/exp002a/events_rtl.jsonl \
//       +TXN=results/compare/exp002a/transactions_rtl.jsonl
//
// Cycle numbering. A cycle is the interval between two rising edges and is named by the
// index of the interval. Every level sampled just before an edge belongs to that cycle.
// The first interval after reset is cycle 0, which is the interval in which the first
// trace request is presented, so its acceptance is recorded at cycle 0 - the same
// convention the model uses.

`timescale 1ns/1ps

module tb_exp002;

    localparam int ADDR_W     = 32;
    localparam int DATA_W     = 32;
    localparam int SETS       = 128;
    localparam int WAYS       = 4;
    localparam int LINE_WORDS = 16;
    localparam int MSHR_N     = 4;
    localparam int LAT        = 5;      // first beat; the last beat is then at LAT+15 = 20
    localparam int MAXR       = 1024;
    localparam int LINE_BYTES = LINE_WORDS * 4;
    localparam int MAX_CYC    = 20000;

    logic clk = 1'b0;
    logic rst_n = 1'b0;

    logic              cpu_req_valid = 1'b0;
    logic [31:0]       cpu_req_addr  = '0;
    logic              cpu_req_we    = 1'b0;
    logic [3:0]        cpu_req_be    = 4'hF;
    logic [31:0]       cpu_req_wdata = '0;
    logic              cpu_rsp_ready = 1'b1;

    logic              mem_req_ready = 1'b1;
    logic              mem_rsp_valid = 1'b0;
    logic [31:0]       mem_rsp_addr  = '0;
    logic [31:0]       mem_rsp_data  = '0;

    logic              cpu_req_ready;
    logic              cpu_rsp_valid;
    logic [31:0]       cpu_rsp_rdata;
    logic [31:0]       cpu_rsp_addr;
    logic              cpu_rsp_hit;
    logic              mem_req_valid;
    logic [31:0]       mem_req_addr;
    logic              mem_rsp_ready;
    logic [MSHR_N-1:0] mshr_valid_o;
    logic [MSHR_N-1:0][31:0] mshr_line_o;
    logic              mshr_full_o, replay_full_o;
    logic [7:0]        waiters_o, dbg_o, dbg2_o, dbg3_o, rq_dbg_o, mshr_dbg_o;
    logic [2:0]        rq_count_o;
    logic              miss_valid_o;
    logic [31:0]       miss_addr_o;

    cache_top #(.ADDR_W(ADDR_W), .DATA_W(DATA_W), .SETS(SETS), .WAYS(WAYS),
                .LINE_WORDS(LINE_WORDS), .MSHR_N(MSHR_N)) dut (
        .clk(clk), .rst_n(rst_n),
        .cpu_req_valid(cpu_req_valid), .cpu_req_ready(cpu_req_ready),
        .cpu_req_addr(cpu_req_addr), .cpu_req_we(cpu_req_we),
        .cpu_req_be(cpu_req_be), .cpu_req_wdata(cpu_req_wdata),
        .cpu_rsp_valid(cpu_rsp_valid), .cpu_rsp_ready(cpu_rsp_ready),
        .cpu_rsp_rdata(cpu_rsp_rdata), .cpu_rsp_addr(cpu_rsp_addr),
        .cpu_rsp_hit(cpu_rsp_hit),
        .mem_req_valid(mem_req_valid), .mem_req_ready(mem_req_ready),
        .mem_req_addr(mem_req_addr),
        .mem_rsp_valid(mem_rsp_valid), .mem_rsp_ready(mem_rsp_ready),
        .mem_rsp_addr(mem_rsp_addr), .mem_rsp_data(mem_rsp_data),
        .mshr_valid_o(mshr_valid_o), .mshr_line_o(mshr_line_o),
        .mshr_full_o(mshr_full_o), .replay_full_o(replay_full_o),
        .waiters_o(waiters_o),
        .dbg_o(dbg_o), .dbg2_o(dbg2_o), .dbg3_o(dbg3_o),
        .rq_dbg_o(rq_dbg_o), .mshr_dbg_o(mshr_dbg_o), .rq_count_o(rq_count_o),
        .miss_valid_o(miss_valid_o), .miss_addr_o(miss_addr_o)
    );

    // ---------------- trace ----------------
    int          n_req = 0;
    int          t_rid   [0:MAXR-1];
    logic [31:0] t_addr  [0:MAXR-1];
    int          t_we    [0:MAXR-1];
    logic [31:0] t_wdata [0:MAXR-1];
    int          t_arr   [0:MAXR-1];

    // ---------------- bookkeeping ----------------
    int sim_cyc = 0;
    int base_cyc = 0;
    bit dbg_on = 1'b0;
    int n_rsp = 0;
    int n_err = 0;
    int issue_idx = 0;
    int arr_ptr = 0;
    int cur_rid = -1;
    int accept_order = 0;
    int complete_order = 0;

    // shadow of which request occupies each pipeline stage
    logic s1_v = 1'b0, s2_v = 1'b0, s3_v = 1'b0;
    int   s1_rid = -1, s2_rid = -1, s3_rid = -1;

    // line -> the request that allocated its MSHR entry
    longint owner_line [0:MAXR-1];
    int     owner_rid  [0:MAXR-1];
    int     n_owner = 0;
    // per-line refill beat counter
    longint beat_line [0:MAXR-1];
    int     beat_n    [0:MAXR-1];
    int     n_beat = 0;

    // Requests that have been handed to the controller and have not reached stage 1 yet,
    // matched by address. The arbiter, not the CPU port, decides when a request enters
    // S1, and a refused request re-enters from the replay queue, so the rid cannot be
    // carried by the CPU handshake alone.
    longint fifo_addr [0:MAXR-1];
    int     fifo_rid  [0:MAXR-1];
    int     n_fifo = 0;

    // Same again, but popped when the response leaves. A miss answers from the response
    // queue, not from stage 3, so the stage-3 shadow cannot name it; the response address
    // can, and requests to one address are answered in the order they were accepted.
    longint kfifo_addr [0:MAXR-1];
    int     kfifo_rid  [0:MAXR-1];
    int     n_kfifo = 0;

    function automatic void kfifo_push(input [31:0] a, input int rid);
        kfifo_addr[n_kfifo] = {32'd0, a};
        kfifo_rid[n_kfifo]  = rid;
        n_kfifo = n_kfifo + 1;
    endfunction

    function automatic int kfifo_pop(input [31:0] a);
        int i, k, got;
        got = -1;
        for (i = 0; i < n_kfifo; i++) begin
            if (kfifo_addr[i] == {32'd0, a}) begin
                got = kfifo_rid[i];
                for (k = i; k < n_kfifo - 1; k++) begin
                    kfifo_addr[k] = kfifo_addr[k+1];
                    kfifo_rid[k]  = kfifo_rid[k+1];
                end
                n_kfifo = n_kfifo - 1;
                break;
            end
        end
        return got;
    endfunction

    function automatic void fifo_push(input [31:0] a, input int rid);
        fifo_addr[n_fifo] = {32'd0, a} ;
        fifo_rid[n_fifo]  = rid;
        n_fifo = n_fifo + 1;
    endfunction

    function automatic int fifo_pop(input [31:0] a);
        int i, k, got;
        got = -1;
        for (i = 0; i < n_fifo; i++) begin
            if (fifo_addr[i] == {32'd0, a}) begin
                got = fifo_rid[i];
                for (k = i; k < n_fifo - 1; k++) begin
                    fifo_addr[k] = fifo_addr[k+1];
                    fifo_rid[k]  = fifo_rid[k+1];
                end
                n_fifo = n_fifo - 1;
                break;
            end
        end
        return got;
    endfunction

    // per-request transaction state
    int          x_accept_cycle [0:MAXR-1];
    int          x_complete_cycle [0:MAXR-1];
    int          x_accept_order [0:MAXR-1];
    int          x_complete_order [0:MAXR-1];
    int          x_primary [0:MAXR-1];
    logic        x_merged [0:MAXR-1];
    logic        x_refused [0:MAXR-1];
    logic        x_done [0:MAXR-1];

    int fe, ft;

    function automatic [31:0] line_of(input [31:0] a);
        line_of = a & ~(LINE_BYTES - 1);
    endfunction

    function automatic [31:0] mem_word(input [31:0] a);
        mem_word = a ^ 32'hA5A5A5E5;
    endfunction

    function automatic int owner_find(input [31:0] line);
        int i;
        owner_find = -1;
        for (i = 0; i < n_owner; i++)
            if (owner_line[i] == line) owner_find = owner_rid[i];
    endfunction

    function automatic int beat_idx(input [31:0] line);
        int i;
        beat_idx = -1;
        for (i = 0; i < n_beat; i++)
            if (beat_line[i] == line) beat_idx = i;
        return beat_idx;
    endfunction

    // ---------------- mock memory ----------------
    // Latency then one word per beat, one burst at a time; data is a function of the word
    // address, the same function the model uses, so a wrong word is visible as wrong data.
    int   pend_addr [$];
    int   pend_left [$];
    logic burst_active = 1'b0;
    int   burst_line = 0;
    int   burst_beat = 0;

    task automatic drive_memory;
        int i;
        if (!burst_active) begin
            for (i = 0; i < pend_left.size(); i++) begin
                if (pend_left[i] > 0) pend_left[i] = pend_left[i] - 1;
                if (pend_left[i] == 0) begin
                    burst_line   = int'(line_of(pend_addr[i]));
                    burst_beat   = 0;
                    burst_active = 1'b1;
                    pend_addr.delete(i);
                    pend_left.delete(i);
                    break;
                end
            end
        end
        if (burst_active) begin
            mem_rsp_addr  = 32'(burst_line) + 32'(4 * burst_beat);
            mem_rsp_data  = mem_word(mem_rsp_addr);
            mem_rsp_valid = 1'b1;
        end else begin
            mem_rsp_valid = 1'b0;
        end
    endtask

    // ---------------- event writers ----------------
    task automatic ev(input int cyc_q, input int rid, input string what,
                      input string stage, input string state);
        $fdisplay(fe, "{\"cycle\":%0d,\"request_id\":%0d,\"event_type\":\"%s\",\"stage\":\"%s\",\"state\":%s}",
                  cyc_q, rid, what, stage, state);
    endtask

    task automatic write_txn(input int rid, input int cyc_q);
        string op, wd, rd, st;
        int prim;
        if (t_we[rid] == 1) begin
            op = "write";
            wd = $sformatf("%0d", t_wdata[rid]);
            rd = "null";
        end else begin
            op = "read";
            wd = "null";
            rd = $sformatf("%0d", cpu_rsp_rdata);
        end
        if (x_merged[rid]) begin
            st   = "merged_into";
            prim = x_primary[rid];
        end else if (x_refused[rid]) begin
            st   = "replayed";
            prim = rid;
        end else begin
            st   = "ok";
            prim = rid;
        end
        $fdisplay(ft, "{\"request_id\":%0d,\"address\":%0d,\"operation\":\"%s\",\"write_data\":%s,\"response_data\":%s,\"response_status\":\"%s\",\"accept_cycle\":%0d,\"complete_cycle\":%0d,\"mshr_primary\":%0d,\"accept_order\":%0d,\"complete_order\":%0d}",
                  rid, int'(t_addr[rid]), op, wd, rd, st,
                  x_accept_cycle[rid], cyc_q, prim,
                  x_accept_order[rid], x_complete_order[rid]);
    endtask

    // ---------------- one cycle ----------------
    task automatic tick;
        int cyc_q;
        int rid;
        int acc_rid;
        int ln;
        int bi;
        logic accepted, lookup, mem_issue, beat, complete, miss_disp;
        string st_now;
        logic mshr_full_now;
        logic [MSHR_N-1:0] mv;
        logic [31:0] s2_addr_now;
        int way_now;

        clk = 1'b0;
        #1;
        cyc_q = sim_cyc - base_cyc;

        // Workload events belong to the trace, not to the controller: a request that the
        // controller cannot take yet still arrived. The trace must be sorted by arrival.
        while (arr_ptr < n_req && t_arr[arr_ptr] <= cyc_q) begin
            ev(cyc_q, t_rid[arr_ptr], "arrival", "workload",
               $sformatf("{\"queue_depth\":%0d}", n_req - arr_ptr));
            arr_ptr = arr_ptr + 1;
        end

        // present the next trace request while its arrival has passed
        if (cur_rid < 0 && issue_idx < n_req && t_arr[issue_idx] <= (sim_cyc - base_cyc)) begin
            cur_rid       = t_rid[issue_idx];
            cpu_req_valid = 1'b1;
            cpu_req_addr  = t_addr[issue_idx];
            cpu_req_we    = t_we[issue_idx] == 1;
            cpu_req_be    = 4'hF;
            cpu_req_wdata = t_wdata[issue_idx];
        end

        drive_memory();
        #1;                     // let combinational paths settle before sampling

        // ---- sample every level that belongs to this cycle, before the edge ----
        accepted  = cpu_req_valid && cpu_req_ready;
        acc_rid   = cur_rid;
        lookup    = s2_v && dut.u_pipe.s2_ready;
        miss_disp = miss_valid_o;
        mem_issue = mem_req_valid && mem_req_ready;
        if (mem_issue) begin
            pend_addr.push_back(int'(mem_req_addr));
            pend_left.push_back(LAT);
        end
        beat      = mem_rsp_valid && mem_rsp_ready;
        complete  = cpu_rsp_valid && cpu_rsp_ready;
        mv        = mshr_valid_o;
        mshr_full_now = (mv == {MSHR_N{1'b1}});
        s2_addr_now = dut.u_pipe.s2_addr;
        way_now   = dut.u_pipe.s2_hit ? int'(dut.u_pipe.s2_way) : -1;
        if (dbg_on) begin
            $display("D t=%0d cv=%0d crdy=%0d acc=%0d | s1v=%0d s1r=%0d s2v=%0d s2r=%0d s3v=%0d s3r=%0d | dut s1v=%0d s2v=%0d hit=%0d s2rdy=%0d mv=%0d s3v=%0d outv=%0d | mvld=%0d",
                     cyc_q, cpu_req_valid, cpu_req_ready, accepted, s1_v, s1_rid, s2_v, s2_rid, s3_v, s3_rid,
                     dut.u_pipe.s1_valid, dut.u_pipe.s2_valid, dut.u_pipe.s2_hit,
                     dut.u_pipe.s2_ready, dut.miss_valid_o, dut.u_pipe.s3_valid, dut.u_pipe.out_valid,
                     miss_valid_o);
        end

        if (accepted) begin
            rid = acc_rid;
            accept_order = accept_order + 1;
            x_accept_cycle[rid] = cyc_q;
            x_accept_order[rid] = accept_order;
            x_primary[rid]      = rid;
            ev(cyc_q, rid, "accept", "s1",
               $sformatf("{\"bank\":%0d}", int'(cpu_req_addr[7:6])));
            issue_idx = issue_idx + 1;
            cur_rid   = -1;
            cpu_req_valid = 1'b0;
            fifo_push(cpu_req_addr, rid);
            kfifo_push(cpu_req_addr, rid);
        end

        if (lookup) begin
            if (dut.u_pipe.s2_hit) begin
                st_now = $sformatf("{\"hit\":true,\"set\":%0d,\"way\":%0d}",
                                   int'((s2_addr_now >> 6) & (SETS - 1)), way_now);
            end else begin
                st_now = $sformatf("{\"hit\":false,\"set\":%0d,\"way\":%0d}",
                                   int'((s2_addr_now >> 6) & (SETS - 1)), way_now);
            end
            ev(cyc_q, s2_rid, "lookup", "s2", st_now);
        end

        if (miss_disp) begin
            rid = owner_find(line_of(miss_addr_o));
            ln  = int'(line_of(miss_addr_o));
            // a free slot, or the slot whose last beat arrives in this same cycle
            if (rid >= 0) begin
                x_merged[s2_rid]  = 1'b1;
                x_primary[s2_rid] = rid;
                ev(cyc_q, s2_rid, "mshr", "mshr",
                   $sformatf("{\"action\":\"merge\",\"entry\":%0d,\"primary\":%0d}",
                             -1, rid));
            end else if (!mshr_full_now ||
                         (beat && (beat_idx(line_of(mem_rsp_addr)) >= 0) &&
                          beat_n[beat_idx(line_of(mem_rsp_addr))] == LINE_WORDS - 1)) begin
                owner_line[n_owner] = ln;
                owner_rid[n_owner]  = s2_rid;
                n_owner = n_owner + 1;
                ev(cyc_q, s2_rid, "mshr", "mshr",
                   $sformatf("{\"action\":\"allocate\",\"entry\":%0d,\"primary\":%0d}",
                             -1, s2_rid));
            end else begin
                x_refused[s2_rid] = 1'b1;
                // the request goes back into the replay queue and will enter S1 again
                fifo_push(s2_addr_now, s2_rid);
                ev(cyc_q, s2_rid, "mshr", "mshr",
                   $sformatf("{\"action\":\"refuse\",\"entry\":%0d,\"primary\":%0d}", -1, -1));
            end
        end

        if (mem_issue) begin
            rid = owner_find(line_of(mem_req_addr));
            if (rid < 0) begin
                $display("FAIL: memory request for a line with no owner at cycle %0d", cyc_q);
                n_err = n_err + 1;
            end else begin
                ev(cyc_q, rid, "mem_issue", "mem",
                   $sformatf("{\"line\":%0d}", int'(line_of(mem_req_addr) >> 6)));
            end
        end

        if (beat) begin
            ln = int'(line_of(mem_rsp_addr));
            rid = owner_find(ln);
            bi = beat_idx(ln);
            if (bi < 0) begin
                beat_line[n_beat] = ln;
                beat_n[n_beat]    = 1;
                n_beat = n_beat + 1;
            end else begin
                beat_n[bi] = beat_n[bi] + 1;
            end
            bi = beat_idx(ln);
            if (rid < 0) begin
                $display("FAIL: refill beat for a line with no owner at cycle %0d", cyc_q);
                n_err = n_err + 1;
            end else begin
                ev(cyc_q, rid, "refill", "mem",
                   $sformatf("{\"line\":%0d,\"beat\":%0d,\"of\":%0d}",
                             int'(ln >> 6), beat_n[bi], LINE_WORDS));
            end
            if (beat_n[bi] >= LINE_WORDS) begin
                // entry is released at the last beat; forget the owner so the next
                // request for this line allocates rather than merging
                int i;
                for (i = 0; i < n_owner; i++) begin
                    if (owner_line[i] == ln) begin
                        owner_line[i] = owner_line[n_owner-1];
                        owner_rid[i]  = owner_rid[n_owner-1];
                        n_owner = n_owner - 1;
                        break;
                    end
                end
                beat_line[bi] = -1;
                beat_n[bi]    = 0;
            end
            if (burst_beat + 1 >= LINE_WORDS) begin
                burst_active = 1'b0;
                burst_beat   = 0;
            end else begin
                burst_beat = burst_beat + 1;
            end
        end

        if (complete) begin
            rid = kfifo_pop(cpu_rsp_addr);
            if (rid < 0 || x_done[rid]) begin
                $display("FAIL: response for an unknown or already completed request");
                n_err = n_err + 1;
            end else begin
                x_done[rid] = 1'b1;
                complete_order = complete_order + 1;
                x_complete_cycle[rid] = cyc_q;
                x_complete_order[rid] = complete_order;
                write_txn(rid, cyc_q);
                n_rsp = n_rsp + 1;
                if (x_merged[rid]) st_now = "merged_into";
                else if (x_refused[rid]) st_now = "replayed";
                else st_now = "ok";
                ev(cyc_q, rid, "complete", "s3",
                   $sformatf("{\"status\":\"%s\"}", st_now));
            end
        end

        // ---- advance the shadow pipeline and the clock ----
        if (dut.u_pipe.s3_ready) begin
            s3_v   = s2_v && dut.u_pipe.s2_hit;
            s3_rid = s2_rid;
        end
        if (dut.u_pipe.s2_ready) begin
            s2_v   = s1_v;
            s2_rid = s1_rid;
        end
        if (dut.u_pipe.s1_ready) begin
            if (dut.u_pipe.in_valid) begin
                s1_v   = 1'b1;
                s1_rid = fifo_pop(dut.u_pipe.in_addr);
            end else begin
                s1_v   = 1'b0;
                s1_rid = -1;
            end
        end
        clk = 1'b1;
        #1;
        sim_cyc = sim_cyc + 1;
        clk = 1'b0;
        #1;
    endtask

    task automatic reset_cycle;
        clk = 1'b0;
        #1;
        clk = 1'b1;
        #1;
        sim_cyc = sim_cyc + 1;
        clk = 1'b0;
        #1;
    endtask

    // ---------------- trace reader ----------------
    task automatic read_trace(input string path);
        int fd;
        string line;
        int rid_i, we_i, arr_i;
        logic [31:0] addr_i, wdata_i;
        int n;
        fd = $fopen(path, "r");
        if (fd == 0) begin
            $display("FAIL: cannot open trace %s", path);
            $fatal;
        end
        while (!$feof(fd)) begin
            n = 0;
            rid_i = 0; we_i = 0; arr_i = 0; addr_i = '0; wdata_i = '0;
            if ($fgets(line, fd) == 0) break;
            if ($sscanf(line, "%d", rid_i) != 1) continue;   // comment or blank
            n = $sscanf(line, "%d %h %d %h %d", rid_i, addr_i, we_i, wdata_i, arr_i);
            if (n < 4) begin
                $display("FAIL: malformed trace line: %s", line);
                n_err = n_err + 1;
                continue;
            end
            if (n == 4) arr_i = rid_i;
            t_rid[n_req]   = rid_i;
            t_addr[n_req]  = addr_i;
            t_we[n_req]    = we_i;
            t_wdata[n_req] = wdata_i;
            t_arr[n_req]   = arr_i;
            n_req = n_req + 1;
            if (n_req >= MAXR) begin
                $display("FAIL: trace longer than %0d", MAXR);
                $fatal;
            end
        end
        $fclose(fd);
    endtask

    // ---------------- run ----------------
    string trace_path, events_path, txn_path;
    int guard;

    initial begin
        for (int i = 0; i < MAXR; i++) begin
            x_accept_cycle[i] = -1; x_complete_cycle[i] = -1;
            x_accept_order[i] = -1; x_complete_order[i] = -1;
            x_primary[i] = -1; x_merged[i] = 1'b0; x_refused[i] = 1'b0;
            x_done[i] = 1'b0;
        end
        if (!$value$plusargs("TRACE=%s", trace_path)) begin
            $display("FAIL: +TRACE=<file> is required");
            $fatal;
        end
        if (!$value$plusargs("EVENTS=%s", events_path)) events_path = "events_rtl.jsonl";        if (!$value$plusargs("TXN=%s", txn_path))       txn_path    = "transactions_rtl.jsonl";
        if ($test$plusargs("DEBUG")) dbg_on = 1'b1;
        fe = $fopen(events_path, "w");
        ft = $fopen(txn_path, "w");
        if (fe == 0 || ft == 0) begin
            $display("FAIL: cannot open output files");
            $fatal;
        end

        read_trace(trace_path);
        $display("trace %s: %0d requests", trace_path, n_req);

        cpu_req_valid = 1'b0;
        cpu_rsp_ready = 1'b1;
        mem_req_ready = 1'b1;
        mem_rsp_valid = 1'b0;
        rst_n = 1'b0;
        reset_cycle(); reset_cycle(); reset_cycle();
        rst_n = 1'b1;
        reset_cycle(); reset_cycle();
        base_cyc = sim_cyc;          // the next tick is cycle 0

        guard = 0;
        while (n_rsp < n_req && guard < MAX_CYC) begin
            tick();
            guard = guard + 1;
        end

        if (n_rsp < n_req) begin
            $display("FAIL: %0d of %0d requests never completed within %0d cycles",
                     n_req - n_rsp, n_req, MAX_CYC);
            n_err = n_err + 1;
        end
        for (int i = 0; i < n_req; i++)
            if (!x_done[t_rid[i]]) begin
                $display("FAIL: request %0d has no transaction record", t_rid[i]);
                n_err = n_err + 1;
            end

        $fclose(fe);
        $fclose(ft);
        $display("requests: %0d  responses: %0d  cycles: %0d", n_req, n_rsp, sim_cyc - base_cyc);
        $display("loi: %0d", n_err);
        $finish;
    end

endmodule
