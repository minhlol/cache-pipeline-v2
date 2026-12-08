// Replay queue: FIFO order, full-depth push with a concurrent pop, pointer wrap,
// and a cycle-accurate model over a randomized run.
`timescale 1ns/1ps
`include "cache_config.svh"

module tb_replay;
    localparam int DEPTH  = `CACHE_REPLAY_DEPTH;
    localparam int ADDR_W = `CACHE_ADDR_W;
    localparam int DATA_W = `CACHE_DATA_W;
    localparam int ID_W   = `CACHE_ID_W;

    logic clk = 1'b0;
    logic rst_n = 1'b0;

    logic              push = 1'b0;
    logic [ADDR_W-1:0] p_addr = '0;
    logic              p_we = 1'b0;
    logic [DATA_W-1:0] p_wdata = '0;
    logic [3:0]        p_wmask = '0;
    logic [ID_W-1:0]   p_id = '0;
    logic              push_ok;
    logic              full;

    logic              pop = 1'b0;
    logic              pop_v;
    logic [ADDR_W-1:0] q_addr;
    logic              q_we;
    logic [DATA_W-1:0] q_wdata;
    logic [3:0]        q_wmask;
    logic [ID_W-1:0]   q_id;

    logic [7:0] count_o;

    replay_queue #(
        .DEPTH(DEPTH), .ADDR_W(ADDR_W), .DATA_W(DATA_W), .ID_W(ID_W)
    ) dut (
        .clk(clk), .rst_n(rst_n),
        .push(push), .p_addr(p_addr), .p_we(p_we), .p_wdata(p_wdata),
        .p_wmask(p_wmask), .p_id(p_id), .push_ok(push_ok), .full(full),
        .pop(pop), .pop_v(pop_v), .q_addr(q_addr), .q_we(q_we),
        .q_wdata(q_wdata), .q_wmask(q_wmask), .q_id(q_id),
        .count_o(count_o)
    );

    always #5 clk = ~clk;

    initial begin
        #200000;
        $display("FAIL watchdog");
        $fatal(1, "tb_replay timeout");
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
        push   = 1'b0;
        pop    = 1'b0;
        repeat (2) @(posedge clk);
        #1 rst_n = 1'b1;
        @(posedge clk);
        #1;
    endtask

    task automatic drive_push(input logic [ADDR_W-1:0] a, input logic [DATA_W-1:0] d,
                              input logic [3:0] m, input logic [ID_W-1:0] i);
        push    = 1'b1;
        p_addr  = a;
        p_wdata = d;
        p_wmask = m;
        p_id    = i;
        p_we    = (m != 4'd0);
    endtask

    // Model state for case 4.
    logic [ADDR_W-1:0] m_addr  [0:DEPTH-1];
    logic [DATA_W-1:0] m_wdata [0:DEPTH-1];
    logic [3:0]        m_wmask [0:DEPTH-1];
    logic [ID_W-1:0]   m_id    [0:DEPTH-1];
    logic              m_we    [0:DEPTH-1];

    integer m_head;
    integer m_tail;
    integer m_count;
    integer seed;
    int unsigned rnd;
    bit exp_ok;
    integer old_count;

    initial begin
        // Case 1: fill to depth, then a full push drops nothing.
        do_reset;
        for (int i = 0; i < DEPTH; i++) begin
            drive_push(32'h1000 + i * 4, 32'hA000_0000 + i, 4'hF, i);
            #1;
            if (push_ok !== 1'b1) fail("case1-fill-push");
            @(posedge clk);
            #1;
        end
        push = 1'b0; #1;
        if (count_o != DEPTH) fail("case1-count-full");
        if (full !== 1'b1) fail("case1-full-flag");

        drive_push(32'hDEAD_0000, 32'hBAD0_0000, 4'h5, 4'hF);
        #1;
        if (push_ok !== 1'b0) fail("case1-full-push-accepted");
        @(posedge clk); #1;
        if (count_o != DEPTH) fail("case1-count-unchanged");
        if (full !== 1'b1) fail("case1-still-full");
        if (pop_v !== 1'b1) fail("case1-head-lost");
        if (q_addr !== 32'h1000) fail("case1-head-overwritten");

        push = 1'b0; pop = 1'b1;
        for (int i = 0; i < DEPTH; i++) begin
            #1;
            if (pop_v !== 1'b1) fail("case1-drain-valid");
            if (q_addr !== 32'h1000 + i * 4) fail("case1-drain-order-addr");
            if (q_id !== i) fail("case1-drain-order-id");
            @(posedge clk);
            #1;
        end
        pop = 1'b0; #1;
        if (count_o != 0) fail("case1-count-empty");
        if (pop_v !== 1'b0) fail("case1-pop-v-empty");
        pass("case1-full-push-drops-nothing");

        // Case 2: at depth, one push with one pop in the same cycle succeeds, FIFO order holds.
        do_reset;
        for (int i = 0; i < DEPTH; i++) begin
            drive_push(32'h2000 + i * 4, 32'hB000_0000 + i, 4'hF, i);
            #1;
            if (push_ok !== 1'b1) fail("case2-fill-push");
            @(posedge clk);
            #1;
        end
        push = 1'b0; #1;
        if (!full) fail("case2-full");
        drive_push(32'h9000, 32'hC000_0000, 4'h3, 4'hA);
        pop = 1'b1;
        #1;
        if (push_ok !== 1'b1) fail("case2-simultaneous-push");
        if (q_addr !== 32'h2000) fail("case2-head-before-edge");
        @(posedge clk); #1;
        if (count_o != DEPTH) fail("case2-count-kept");
        push = 1'b0;
        for (int k = 1; k < DEPTH; k++) begin
            #1;
            if (pop_v !== 1'b1) fail("case2-pop-valid");
            if (q_addr !== 32'h2000 + k * 4) fail("case2-order-addr");
            if (q_id !== k) fail("case2-order-id");
            @(posedge clk);
            #1;
        end
        if (q_addr !== 32'h9000) fail("case2-new-entry-tail-addr");
        if (q_id !== 4'hA) fail("case2-new-entry-tail-id");
        if (q_wmask !== 4'h3) fail("case2-new-entry-tail-mask");
        @(posedge clk); #1 pop = 1'b0; #1;
        if (count_o != 0) fail("case2-count-drained");
        pass("case2-push-with-pop-at-depth");

        // Case 3: pointers wrap twice, pop order matches push order.
        do_reset;
        for (int i = 0; i < 2 * DEPTH; i++) begin
            drive_push(32'h3000 + i * 8, 32'hD000_0000 + i, 4'hC, (i * 3) % 16);
            #1;
            if (push_ok !== 1'b1) fail("case3-push");
            @(posedge clk);
            #1;
            push = 1'b0; pop = 1'b1;
            #1;
            if (pop_v !== 1'b1) fail("case3-pop-valid");
            if (q_addr !== 32'h3000 + i * 8) fail("case3-pop-addr");
            if (q_id !== ((i * 3) % 16)) fail("case3-pop-id");
            if (q_wmask !== 4'hC) fail("case3-pop-mask");
            @(posedge clk);
            #1;
            pop = 1'b0;
        end
        if (count_o != 0) fail("case3-count-empty");
        pass("case3-wrap-around");

        // Case 4: randomized push/pop against a model for 500 cycles.
        do_reset;
        seed = 32'h1234_5678;
        m_head = 0;
        m_tail = 0;
        m_count = 0;
        for (int c = 0; c < 500; c++) begin
            rnd = $random(seed);
            push = rnd[0];
            rnd = $random(seed);
            pop = rnd[0];
            rnd = $random(seed);
            p_addr = rnd;
            rnd = $random(seed);
            p_wdata = rnd;
            rnd = $random(seed);
            p_wmask = rnd[3:0];
            rnd = $random(seed);
            p_id = rnd[ID_W-1:0];
            p_we = p_wmask[0];

            #1;
            old_count = m_count;
            exp_ok = push && ((old_count < DEPTH) || (pop && old_count > 0));
            if (push_ok !== exp_ok) fail("case4-push_ok");
            if (full !== (old_count == DEPTH)) fail("case4-full");
            if (pop_v !== (old_count > 0)) fail("case4-pop_v");
            if (count_o !== old_count) fail("case4-count");

            if (pop && old_count > 0) begin
                if (q_addr !== m_addr[m_head])   fail("case4-fifo-addr");
                if (q_wdata !== m_wdata[m_head]) fail("case4-fifo-wdata");
                if (q_wmask !== m_wmask[m_head]) fail("case4-fifo-wmask");
                if (q_we !== m_we[m_head])       fail("case4-fifo-we");
                if (q_id !== m_id[m_head])       fail("case4-fifo-id");
                m_head = (m_head + 1) % DEPTH;
                m_count = m_count - 1;
            end
            if (push_ok) begin
                m_addr[m_tail]  = p_addr;
                m_wdata[m_tail] = p_wdata;
                m_wmask[m_tail] = p_wmask;
                m_we[m_tail]    = p_we;
                m_id[m_tail]    = p_id;
                m_tail = (m_tail + 1) % DEPTH;
                m_count = m_count + 1;
            end
            @(posedge clk);
            #1;
        end
        push = 1'b0;
        // Drain what remains and confirm the model order still holds.
        while (m_count > 0) begin
            pop = 1'b1;
            #1;
            if (pop_v !== 1'b1) fail("case4-drain-valid");
            if (q_addr !== m_addr[m_head]) fail("case4-drain-addr");
            if (q_id !== m_id[m_head]) fail("case4-drain-id");
            m_head = (m_head + 1) % DEPTH;
            m_count = m_count - 1;
            @(posedge clk);
            #1;
        end
        pop = 1'b0; #1;
        if (count_o != 0) fail("case4-empty");
        pass("case4-randomized-model");

        $display("ALL REPLAY CASES PASS");
        $finish;
    end
endmodule
