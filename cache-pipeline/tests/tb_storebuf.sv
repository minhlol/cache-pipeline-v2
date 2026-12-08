// Store buffer test. Six cases, one PASS line each: byte forwarding from two stores,
// younger-wins on a shared byte, a partial store that cannot cover a word, a drain
// stalled with drain_ready low, a squash of one uncommitted entry, and a push into a
// full buffer that only succeeds because a drain happens in the same cycle.
`timescale 1ns/1ps
`include "cache_config.svh"

module tb_storebuf;
    localparam int ADDR_W = `CACHE_ADDR_W;
    localparam int DATA_W = `CACHE_DATA_W;
    localparam int ID_W   = `CACHE_ID_W;
    localparam int DEPTH  = `CACHE_SB_DEPTH;

    logic clk = 1'b0;
    logic rst_n = 1'b0;

    logic              push    = 1'b0;
    logic [ADDR_W-1:0] p_addr  = '0;
    logic [DATA_W-1:0] p_data  = '0;
    logic [3:0]        p_mask  = '0;
    logic [ID_W-1:0]   p_id    = '0;
    logic              push_ok;
    logic              full;

    logic            squash    = 1'b0;
    logic [ID_W-1:0] squash_id = '0;

    logic              probe      = 1'b0;
    logic [ADDR_W-1:0] probe_addr = '0;
    logic              probe_hit;
    logic              probe_cover;
    logic [DATA_W-1:0] probe_rdata;

    logic              drain_valid;
    logic              drain_ready = 1'b0;
    logic [ADDR_W-1:0] drain_addr;
    logic [DATA_W-1:0] drain_data;
    logic [3:0]        drain_mask;

    logic [7:0] count_o;

    string cur_case = "init";

    logic [ADDR_W-1:0] last_drain_addr;
    logic [DATA_W-1:0] last_drain_data;
    logic [3:0]        last_drain_mask;

    store_buffer dut (
        .clk(clk), .rst_n(rst_n),
        .push(push), .p_addr(p_addr), .p_data(p_data), .p_mask(p_mask), .p_id(p_id),
        .push_ok(push_ok), .full(full),
        .squash(squash), .squash_id(squash_id),
        .probe(probe), .probe_addr(probe_addr),
        .probe_hit(probe_hit), .probe_cover(probe_cover), .probe_rdata(probe_rdata),
        .drain_valid(drain_valid), .drain_ready(drain_ready),
        .drain_addr(drain_addr), .drain_data(drain_data), .drain_mask(drain_mask),
        .count_o(count_o)
    );

    always #5 clk = ~clk;

    initial begin
        #200000;
        $display("FAIL watchdog: simulation exceeded 200000 ns");
        $fatal(1, "tb_storebuf watchdog timeout");
    end

    task automatic check(input logic cond, input string msg);
        if (cond !== 1'b1) begin
            $display("FAIL %0s: %0s", cur_case, msg);
            $fatal(1, "tb_storebuf failed at %0s", cur_case);
        end
    endtask

    task automatic pass_case();
        $display("PASS %0s", cur_case);
    endtask

    task automatic begin_case(input string c);
        cur_case = c;
    endtask

    task automatic do_reset();
        rst_n       = 1'b0;
        push        = 1'b0;
        squash      = 1'b0;
        probe       = 1'b0;
        drain_ready = 1'b0;
        p_addr      = '0;
        p_data      = '0;
        p_mask      = '0;
        p_id        = '0;
        squash_id   = '0;
        probe_addr  = '0;
        repeat (3) @(posedge clk);
        rst_n = 1'b1;
        @(negedge clk);
        #1;
    endtask

    task automatic push_store(input logic [ADDR_W-1:0] a, input logic [DATA_W-1:0] d,
                              input logic [3:0] m, input logic [ID_W-1:0] i);
        @(negedge clk);
        push   = 1'b1;
        p_addr = a;
        p_data = d;
        p_mask = m;
        p_id   = i;
        #1;
        check(push_ok === 1'b1, $sformatf("push of %08h was refused", a));
        @(negedge clk);
        push = 1'b0;
        #1;
    endtask

    task automatic probe_start(input logic [ADDR_W-1:0] a);
        @(negedge clk);
        probe      = 1'b1;
        probe_addr = a;
        #1;
    endtask

    task automatic probe_end();
        @(negedge clk);
        probe = 1'b0;
        #1;
    endtask

    task automatic drain_once();
        @(negedge clk);
        drain_ready     = 1'b1;
        #1;
        check(drain_valid === 1'b1, "drain_once with no pending entry");
        last_drain_addr = drain_addr;
        last_drain_data = drain_data;
        last_drain_mask = drain_mask;
        @(negedge clk);
        drain_ready = 1'b0;
        #1;
    endtask

    task automatic flush();
        @(negedge clk);
        push        = 1'b0;
        squash      = 1'b0;
        probe       = 1'b0;
        drain_ready = 1'b1;
        while (count_o != 8'd0) @(negedge clk);
        drain_ready = 1'b0;
        #1;
        check(count_o === 8'd0, "flush did not empty the buffer");
    endtask

    initial begin
        // ---------------- case 1: two stores, disjoint masks, one word ----
        begin_case("case1");
        do_reset();
        check(count_o === 8'd0, "buffer not empty out of reset");
        push_store(32'h0000_1000, 32'h1122_3344, 4'b0011, 4'h1);
        push_store(32'h0000_1000, 32'hAABB_CCDD, 4'b1100, 4'h2);
        check(int'(count_o) == 2, $sformatf("count=%0d want 2", count_o));
        probe_start(32'h0000_1000);
        check(probe_hit === 1'b1, "probe_hit low for a word held by two stores");
        check(probe_cover === 1'b1, "probe_cover low although every byte is buffered");
        check(probe_rdata === 32'hAABB_3344,
              $sformatf("probe_rdata=%08h want AABB3344", probe_rdata));
        probe_end();
        pass_case();

        // ---------------- case 2: overlapping masks, younger byte wins -----
        begin_case("case2");
        flush();
        push_store(32'h0000_2000, 32'h0055_4433, 4'b0111, 4'h3);
        push_store(32'h0000_2000, 32'hEEDD_CCBB, 4'b1110, 4'h4);
        check(int'(count_o) == 2, $sformatf("count=%0d want 2", count_o));
        probe_start(32'h0000_2000);
        check(probe_hit === 1'b1, "probe_hit low for overlapping stores");
        check(probe_cover === 1'b1, "probe_cover low although the two stores cover the word");
        check(probe_rdata === 32'hEEDD_CC33,
              $sformatf("probe_rdata=%08h want EEDDCC33 (younger wins bytes 1,2)", probe_rdata));
        probe_end();
        pass_case();

        // ---------------- case 3: partial store, hit but no cover ----------
        begin_case("case3");
        flush();
        push_store(32'h0000_3000, 32'hABCD_12EF, 4'b0101, 4'h5);
        probe_start(32'h0000_3000);
        check(probe_hit === 1'b1, "probe_hit low for a partial store");
        check(probe_cover === 1'b0, "probe_cover high although bytes 1 and 3 are missing");
        // 32'hABCD12EF holds EF at byte 0 and CD at byte 2; bytes 1 and 3 are masked off.
        check(probe_rdata === 32'h00CD_00EF,
              $sformatf("probe_rdata=%08h want 00CD00EF", probe_rdata));
        check(probe_rdata[15:8] === 8'h00 && probe_rdata[31:24] === 8'h00,
              $sformatf("uncovered bytes leaked: %08h", probe_rdata));
        probe_end();
        pass_case();

        // ---------------- case 4: drain stalls, payload holds --------------
        begin_case("case4");
        flush();
        push_store(32'h0000_4000, 32'hDEAD_BEEF, 4'b1111, 4'h6);
        for (int i = 0; i < 4; i++) begin
            check(drain_valid === 1'b1, "drain_valid low while an entry is pending");
            check(drain_addr === 32'h4000,
                  $sformatf("drain_addr drifted to %08h", drain_addr));
            check(drain_data === 32'hDEAD_BEEF,
                  $sformatf("drain_data drifted to %08h", drain_data));
            check(drain_mask === 4'b1111,
                  $sformatf("drain_mask drifted to %04b", drain_mask));
            check(count_o === 8'd1, $sformatf("entry left without a handshake, count=%0d", count_o));
            @(negedge clk);
            #1;
        end
        drain_ready = 1'b1;
        @(negedge clk);
        drain_ready = 1'b0;
        #1;
        check(count_o === 8'd0, $sformatf("entry stayed after the handshake, count=%0d", count_o));
        check(drain_valid === 1'b0, "drain_valid stayed high on an empty buffer");
        pass_case();

        // ---------------- case 5: squash one entry, keep the rest ----------
        begin_case("case5");
        flush();
        push_store(32'h0000_5000, 32'h1111_1111, 4'b1111, 4'h1);
        push_store(32'h0000_5100, 32'h2222_2222, 4'b1111, 4'h2);
        push_store(32'h0000_5200, 32'h3333_3333, 4'b1111, 4'h3);
        check(int'(count_o) == 3, $sformatf("count=%0d want 3", count_o));
        @(negedge clk);
        squash    = 1'b1;
        squash_id = 4'h2;
        #1;
        @(negedge clk);
        squash = 1'b0;
        #1;
        check(int'(count_o) == 2, $sformatf("count=%0d want 2 after squash", count_o));
        probe_start(32'h0000_5100);
        check(probe_hit === 1'b0, "squashed store still forwards");
        probe_end();
        probe_start(32'h0000_5000);
        check(probe_hit === 1'b1, "squash removed an unrelated store");
        probe_end();
        probe_start(32'h0000_5200);
        check(probe_hit === 1'b1, "squash removed an unrelated store");
        probe_end();
        drain_once();
        check(last_drain_addr === 32'h0000_5000,
              $sformatf("drain address %08h want 00005000", last_drain_addr));
        check(last_drain_data === 32'h1111_1111, "drained payload belongs to the wrong store");
        check(last_drain_mask === 4'b1111, "drained mask is wrong");
        drain_once();
        check(last_drain_addr === 32'h0000_5200,
              $sformatf("drain address %08h want 00005200", last_drain_addr));
        check(count_o === 8'd0, $sformatf("count=%0d want 0 after both drains", count_o));
        pass_case();

        // ---------------- case 6: full, refuse, then accept with a drain ---
        begin_case("case6");
        flush();
        for (int k = 0; k < DEPTH; k++) begin
            push_store(32'h0000_6000 + 32'(4 * k), 32'hA000_0000 + 32'(k), 4'b1111, ID_W'(k));
        end
        check(int'(count_o) == DEPTH, $sformatf("count=%0d want DEPTH=%0d", count_o, DEPTH));
        check(full === 1'b1, "full low at DEPTH entries");
        @(negedge clk);
        push   = 1'b1;
        p_addr = 32'h0000_7000;
        p_data = 32'h7777_7777;
        p_mask = 4'b1111;
        p_id   = ID_W'(7 % (1 << ID_W));
        #1;
        check(push_ok === 1'b0, "push accepted while the buffer was full");
        check(full === 1'b1, "full low while the buffer was full");
        @(negedge clk);
        push = 1'b0;
        #1;
        check(count_o === 8'(DEPTH), $sformatf("count=%0d want DEPTH after a refused push", count_o));
        probe_start(32'h0000_7000);
        check(probe_hit === 1'b0, "a refused store was written into the buffer");
        probe_end();
        @(negedge clk);
        push        = 1'b1;
        p_addr      = 32'h0000_7000;
        p_data      = 32'h7777_7777;
        p_mask      = 4'b1111;
        p_id        = ID_W'(7 % (1 << ID_W));
        drain_ready = 1'b1;
        #1;
        check(full === 1'b0, "full stayed high although a drain frees a slot");
        check(push_ok === 1'b1, "push refused although a drain frees a slot this cycle");
        @(negedge clk);
        push        = 1'b0;
        drain_ready = 1'b0;
        #1;
        check(count_o === 8'(DEPTH),
              $sformatf("count=%0d want DEPTH across a push plus drain", count_o));
        probe_start(32'h0000_6000);
        check(probe_hit === 1'b0, "the drained store is still buffered");
        probe_end();
        probe_start(32'h0000_7000);
        check(probe_hit === 1'b1, "the accepted store is missing from the buffer");
        probe_end();
        for (int k = 1; k < DEPTH; k++) begin
            drain_once();
            check(last_drain_addr === 32'h0000_6000 + 32'(4 * k),
                  $sformatf("drain order broke at step %0d: %08h", k, last_drain_addr));
        end
        drain_once();
        check(last_drain_addr === 32'h0000_7000,
              $sformatf("drain order broke at the tail: %08h", last_drain_addr));
        check(count_o === 8'd0, $sformatf("count=%0d want 0 at the end", count_o));
        pass_case();

        $display("SUMMARY tb_storebuf complete");
        $finish;
    end
endmodule
