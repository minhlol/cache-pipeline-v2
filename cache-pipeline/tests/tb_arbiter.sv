// Bank arbitration: one grant per bank per cycle, refill wins a tie, the loser is
// served next, and no bank ever shows two grants in a cycle.
`timescale 1ns/1ps
`include "cache_config.svh"

module tb_arbiter;
    localparam int BANKS = `CACHE_BANKS;
    localparam int DEPTH = `CACHE_REPLAY_DEPTH;

    logic clk = 1'b0;
    logic rst_n = 1'b0;

    logic       lk_req = 1'b0;
    logic [7:0] lk_bank = '0;
    logic       rf_req = 1'b0;
    logic [7:0] rf_bank = '0;

    logic lk_gnt;
    logic rf_gnt;
    logic [BANKS-1:0] busy;
    logic [31:0] stat_conflicts;

    bank_arbiter #(.BANKS(BANKS)) dut (
        .clk(clk), .rst_n(rst_n),
        .lk_req(lk_req), .lk_bank(lk_bank),
        .rf_req(rf_req), .rf_bank(rf_bank),
        .lk_gnt(lk_gnt), .rf_gnt(rf_gnt),
        .busy(busy), .stat_conflicts(stat_conflicts)
    );

    always #5 clk = ~clk;

    initial begin
        #200000;
        $display("FAIL watchdog");
        $fatal(1, "tb_arbiter timeout");
    end

    task automatic fail(input string name);
        $display("FAIL %s", name);
        $fatal(1, "case failed: %s", name);
    endtask

    task automatic pass(input string name);
        $display("PASS %s", name);
    endtask

    task automatic do_reset;
        rst_n  = 1'b0;
        lk_req = 1'b0;
        rf_req = 1'b0;
        repeat (2) @(posedge clk);
        #1 rst_n = 1'b1;
        @(posedge clk);
        #1;
    endtask

    task automatic idle;
        lk_req = 1'b0;
        rf_req = 1'b0;
        @(posedge clk);
        #1;
    endtask

    integer ties;
    integer served;
    integer beaten;
    integer seed;
    int unsigned rnd;
    logic [BANKS-1:0] exp_busy;

    initial begin
        // Case 1: different banks, both granted in the same cycle.
        do_reset;
        lk_req = 1'b1; lk_bank = 8'd0;
        rf_req = 1'b1; rf_bank = 8'(BANKS - 1);
        #1;
        if (!(lk_gnt && rf_gnt)) fail("case1-different-banks-grant");
        if (!busy[0] || !busy[BANKS-1]) fail("case1-busy-bits");
        if ($countones(busy) != 2) fail("case1-busy-count");
        if (stat_conflicts != 32'd0) fail("case1-no-conflict-count");
        idle;
        pass("case1-different-banks");

        // Case 2: same bank, refill wins, exactly one busy bit.
        do_reset;
        lk_req = 1'b1; lk_bank = 8'd1;
        rf_req = 1'b1; rf_bank = 8'd1;
        #1;
        if (!rf_gnt) fail("case2-refill-grant");
        if (lk_gnt)  fail("case2-lookup-held");
        if ($countones(busy) != 1) fail("case2-one-busy-bit");
        if (!busy[1]) fail("case2-busy-bank");
        @(posedge clk); #1;
        if (stat_conflicts != 32'd1) fail("case2-conflict-count");
        idle;
        pass("case2-same-bank-refill-wins");

        // Case 3: a lookup beaten repeatedly still gets served within DEPTH cycles.
        do_reset;
        lk_req = 1'b1; lk_bank = 8'd2;
        rf_req = 1'b1; rf_bank = 8'd2;
        served = -1;
        beaten = 0;
        for (int i = 0; i < DEPTH; i++) begin
            #1;
            if (lk_gnt) begin
                served = i;
                i = DEPTH;
            end else begin
                if (!rf_gnt) fail("case3-nobody-granted");
                beaten = beaten + 1;
                @(posedge clk);
            end
        end
        if (served < 0) fail("case3-lookup-starved");
        if (beaten < 1) fail("case3-lookup-never-beaten");
        idle;
        pass("case3-lookup-not-starved");

        // Case 4: randomized run, never two grants on one bank in a cycle.
        do_reset;
        seed = 32'h5EED_BA5E;
        ties = 0;
        for (int c = 0; c < 500; c++) begin
            rnd = $random(seed);
            lk_req  = rnd[0];
            rnd = $random(seed);
            lk_bank = rnd % BANKS;
            rnd = $random(seed);
            rf_req  = rnd[0];
            rnd = $random(seed);
            rf_bank = rnd % BANKS;
            #1;

            exp_busy = '0;
            if (lk_gnt) exp_busy[lk_bank] = 1'b1;
            if (rf_gnt) exp_busy[rf_bank] = 1'b1;
            if (busy !== exp_busy) fail("case4-busy-mismatch");
            if ($countones(busy) != (int'(lk_gnt) + int'(rf_gnt))) fail("case4-double-grant");

            if (lk_req && rf_req && lk_bank == rf_bank) begin
                if ((int'(lk_gnt) + int'(rf_gnt)) != 1) fail("case4-tie-one-grant");
            end
            if (lk_req && rf_req && lk_bank != rf_bank) begin
                if (!(lk_gnt && rf_gnt)) fail("case4-distinct-both-granted");
            end
            if (!lk_req && lk_gnt) fail("case4-grant-without-request");
            if (!rf_req && rf_gnt) fail("case4-grant-without-request-rf");

            @(posedge clk); #1;
            if (lk_req && rf_req && lk_bank == rf_bank) ties = ties + 1;
            if (stat_conflicts != ties) fail("case4-conflict-count");
        end
        idle;
        pass("case4-randomized-busy");

        $display("ALL ARBITER CASES PASS");
        $finish;
    end
endmodule
