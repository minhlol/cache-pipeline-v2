// End to end test for cache_top with an independent reference memory. The expected
// value of every load comes from this file's own array, never from a value the cache
// returned, so a wrong address and a wrong data path cannot cancel out.
`timescale 1ns/1ps
`include "cache_config.svh"

module tb_top;
    localparam int ADDR_W     = `CACHE_ADDR_W;
    localparam int DATA_W     = `CACHE_DATA_W;
    localparam int ID_W       = `CACHE_ID_W;
    localparam int LINE_WORDS = `CACHE_LINE_WORDS;
    localparam int MSHRS      = `CACHE_MSHRS;
    localparam int LINE_BYTES = LINE_WORDS * 4;
    localparam int MEM_LAT    = 6;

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
    logic              cpu_rsp_ready = 1'b0;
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
    logic [DATA_W-1:0] mem [0:1023];

    task automatic mem_init;
        for (int i = 0; i < 1024; i++) mem[i] = 32'h1000_0000 + i;
    endtask

    // read engine
    logic              rd_pending = 1'b0;
    logic [ADDR_W-1:0] rd_line = '0;
    logic [ID_W-1:0]   rd_id = '0;
    int                rd_wait = 0;
    int                rd_beat = 0;
    int                ref_reads = 0;
    int                ref_writes = 0;

    assign mem_req_ready = 1'b1;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rd_pending <= 1'b0;
            rd_beat    <= 0;
            rd_wait    <= 0;
            mem_rsp_valid <= 1'b0;
            mem_rsp_last  <= 1'b0;
            mem_rsp_beat  <= '0;
            mem_rsp_data  <= '0;
            mem_rsp_id    <= '0;
            ref_reads  <= 0;
            ref_writes <= 0;
        end else begin
            if (mem_rsp_valid && mem_rsp_ready) begin
                if (mem_rsp_last) begin
                    mem_rsp_valid <= 1'b0;
                    mem_rsp_last  <= 1'b0;
                    rd_pending    <= 1'b0;
                    rd_beat       <= 0;
                    rd_wait       <= MEM_LAT;
                end else begin
                    rd_beat       <= rd_beat + 1;
                    mem_rsp_beat  <= rd_beat + 1;
                    mem_rsp_data  <= mem[(rd_line >> 2) + rd_beat + 1];
                    mem_rsp_last  <= (rd_beat + 1 == LINE_WORDS - 1);
                end
            end else if (!mem_rsp_valid && rd_pending) begin
                if (rd_wait == 0) begin
                    mem_rsp_valid <= 1'b1;
                    mem_rsp_beat  <= '0;
                    mem_rsp_data  <= mem[rd_line >> 2];
                    mem_rsp_last  <= (LINE_WORDS == 1);
                    mem_rsp_id    <= rd_id;
                end else begin
                    rd_wait <= rd_wait - 1;
                end
            end

            if (mem_req_valid && mem_req_ready) begin
                if (mem_req_we) begin
                    for (int b = 0; b < 4; b++) begin
                        if (mem_req_wmask[b]) mem[(mem_req_addr >> 2)][b*8 +: 8] <= mem_req_wdata[b*8 +: 8];
                    end
                    ref_writes <= ref_writes + 1;
                end else begin
                    rd_pending <= 1'b1;
                    rd_line    <= mem_req_addr;
                    rd_id      <= mem_req_id;
                    rd_wait    <= MEM_LAT;
                    ref_reads  <= ref_reads + 1;
                end
            end
        end
    end

    // ---------------- stimulus helpers
    int errors = 0;

    task automatic check(input bit cond, input string name);
        if (cond) $display("PASS %s", name);
        else begin
            $display("FAIL %s", name);
            errors = errors + 1;
        end
    endtask

    task automatic send_req(input logic [ADDR_W-1:0] addr, input logic we,
                            input logic [DATA_W-1:0] wdata, input logic [3:0] wmask,
                            input logic [ID_W-1:0] id);
        int cnt;
        @(negedge clk);
        cpu_req_valid = 1'b1;
        cpu_req_addr  = addr;
        cpu_req_we    = we;
        cpu_req_wdata = wdata;
        cpu_req_wmask = wmask;
        cpu_req_id    = id;
        @(posedge clk);
        cnt = 0;
        while (!cpu_req_ready && cnt < 2000) begin
            @(posedge clk);
            cnt = cnt + 1;
        end
        if (cnt >= 2000) begin
            $display("FAIL request never accepted");
            $fatal(1, "timeout");
        end
        @(negedge clk);
        cpu_req_valid = 1'b0;
    endtask

    task automatic get_rsp(output logic [DATA_W-1:0] data, output logic [ID_W-1:0] id);
        int guard;
        guard = 0;
        while (!cpu_rsp_valid && guard < 4000) begin
            @(negedge clk);
            guard = guard + 1;
        end
        if (guard >= 4000) begin
            $display("FAIL response timeout");
            $fatal(1, "timeout");
        end
        data = cpu_rsp_rdata;
        id   = cpu_rsp_id;
        @(negedge clk);
        cpu_rsp_ready = 1'b1;
        @(posedge clk);
        @(negedge clk);
        cpu_rsp_ready = 1'b0;
    endtask

    logic [DATA_W-1:0] got;
    logic [ID_W-1:0]   got_id;
    int reads_before;

    initial begin
        mem_init;
        repeat (3) @(posedge clk);
        rst_n = 1'b1;
        repeat (2) @(posedge clk);

        // case 1: cold miss, refill, correct word
        reads_before = ref_reads;
        send_req(32'h0000_0040, 1'b0, '0, 4'h0, 4'h1);
        get_rsp(got, got_id);
        check(got == mem[16], "cold-miss-data");
        check(got_id == 4'h1, "response-id-echo");
        check(ref_reads == reads_before + 1, "one-memory-read");

        // case 2: hit in the same line
        send_req(32'h0000_0044, 1'b0, '0, 4'h0, 4'h2);
        get_rsp(got, got_id);
        check(got == mem[17], "line-hit-data");

        // case 3: store then load the same address
        send_req(32'h0000_0048, 1'b1, 32'hdead_beef, 4'hf, 4'h3);
        get_rsp(got, got_id);
        check(got_id == 4'h3, "store-ack-id");
        send_req(32'h0000_0048, 1'b0, '0, 4'h0, 4'h4);
        get_rsp(got, got_id);
        check(got == 32'hdead_beef, "store-then-load");

        // case 4: byte store then load
        send_req(32'h0000_0048, 1'b1, 32'h0000_00a5, 4'h1, 4'h5);
        get_rsp(got, got_id);
        send_req(32'h0000_0048, 1'b0, '0, 4'h0, 4'h6);
        get_rsp(got, got_id);
        check(got == 32'hdead_bea5, "byte-store-then-load");

        // case 5: response payload is stable while the receiver is not ready
        cpu_rsp_ready = 1'b0;
        send_req(32'h0000_004c, 1'b0, '0, 4'h0, 4'h7);
        @(negedge clk);
        while (!cpu_rsp_valid) @(negedge clk);
        got = cpu_rsp_rdata;
        repeat (5) @(negedge clk);
        check(cpu_rsp_valid && cpu_rsp_rdata == got, "payload-stable-under-backpressure");
        cpu_rsp_ready = 1'b1;
        @(posedge clk);

        // case 6: accept accounting
        repeat (10) @(posedge clk);
        check(stat_accepted == stat_completed, "all-accepted-requests-answered");
        check(stat_misses >= 1, "miss-counter-moves");

        $display("SUMMARY tb_top complete errors=%0d accepted=%0d completed=%0d reads=%0d writes=%0d",
                 errors, stat_accepted, stat_completed, ref_reads, ref_writes);
        if (errors != 0) $fatal(1, "tb_top failed");
        $finish;
    end

    initial begin
        #400000;
        $display("FAIL global timeout");
        $fatal(1, "timeout");
    end
endmodule
