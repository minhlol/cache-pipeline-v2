// Cache controller for the teaching demonstrator.
// Contract: word-aligned CPU addresses, byte write masks, unique request IDs while
// outstanding. Reads can overlap/merge; stores are ordered barriers. Write-through
// + write-allocate keeps all evictable lines clean. Memory writes commit on request
// handshake; reads return one addressed word per beat, in any line order.
// Queue -> S1 selection -> S2 lookup -> captured response. One lookup/cycle.
module cache_top #(
    parameter ADDR_W=32, DATA_W=32, SETS=8, WAYS=2, LINE_WORDS=4,
    parameter MSHR_N=4, RQ_DEPTH=32, SB_E=4, RS_DEPTH=8,
    parameter ID_W=16, BANKS=4, EARLY_RESTART=1
)(
    input logic clk, rst_n,
    input logic cpu_req_valid, output logic cpu_req_ready,
    input logic [ADDR_W-1:0] cpu_req_addr,
    input logic cpu_req_we, input logic [3:0] cpu_req_be,
    input logic [DATA_W-1:0] cpu_req_wdata,
    input logic [ID_W-1:0] cpu_req_id,
    output logic cpu_rsp_valid, input logic cpu_rsp_ready,
    output logic [DATA_W-1:0] cpu_rsp_rdata,
    output logic [ADDR_W-1:0] cpu_rsp_addr,
    output logic [ID_W-1:0] cpu_rsp_id,
    output logic cpu_rsp_hit, cpu_rsp_error,
    output logic [1:0] cpu_rsp_status,
    output logic mem_req_valid, input logic mem_req_ready,
    output logic [ADDR_W-1:0] mem_req_addr,
    output logic mem_req_we,
    output logic [DATA_W-1:0] mem_req_wdata,
    output logic [3:0] mem_req_be,
    input logic mem_rsp_valid, output logic mem_rsp_ready,
    input logic [ADDR_W-1:0] mem_rsp_addr,
    input logic [DATA_W-1:0] mem_rsp_data,
    output logic [MSHR_N-1:0] mshr_valid_o,
    output logic [MSHR_N-1:0][ADDR_W-1:0] mshr_line_o,
    output logic mshr_full_o, replay_full_o,
    output logic [7:0] waiters_o,dbg_o,dbg2_o,dbg3_o,rq_dbg_o,mshr_dbg_o,
    output logic [2:0] rq_count_o,
    output logic miss_valid_o, output logic [ADDR_W-1:0] miss_addr_o,
    output logic [31:0] stat_accepted,stat_completed,stat_hits,stat_misses,
    output logic [31:0] stat_merges,stat_retries,stat_bank_stalls,
    output logic [31:0] stat_mem_reads,stat_mem_writes,stat_mshr_cycles,
    output logic [31:0] stat_cycles
);
    localparam Q=RQ_DEPTH;
    localparam LINE_BYTES=4*LINE_WORDS;
    localparam FREE=0, NEW=1, PIPE=2, WAIT_FILL=3, WRITE=4, DONE=5;
    logic [31:0] data [0:SETS*WAYS*LINE_WORDS-1];
    logic [ADDR_W-1:0] tags [0:SETS*WAYS-1];
    logic [LINE_WORDS-1:0] word_valid [0:SETS*WAYS-1];
    integer victim_next [0:SETS-1];
    logic locked [0:SETS*WAYS-1];
    integer qs [0:Q-1];
    logic [ADDR_W-1:0] qa [0:Q-1];
    logic [31:0] qw [0:Q-1],qd [0:Q-1];
    logic [3:0] qb [0:Q-1];
    logic qwe [0:Q-1],qh [0:Q-1],qe [0:Q-1],retried [0:Q-1];
    logic [1:0] qstatus [0:Q-1];
    logic [ID_W-1:0] qid [0:Q-1];
    integer qm [0:Q-1];
    integer head,tail,count,scan;
    logic [MSHR_N-1:0] mv,msent;
    logic [ADDR_W-1:0] ml [0:MSHR_N-1];
    integer mslot [0:MSHR_N-1];
    logic [LINE_WORDS-1:0] mbeats [0:MSHR_N-1];
    logic s1_valid,s2_valid;
    integer s1_index,s2_index;
    integer mem_owner; // MSHR index on reads, transaction slot on writes
    integer selected, first_store, active, free_m, match_m, hit_slot, free_slot;
    integer refill_m, refill_word, refill_slot, qword, qset;
    logic s2_blocked, last_beat;
    logic [LINE_WORDS-1:0] next_beats;
    logic accept,pop,refill;

    function automatic integer set_of(input logic [ADDR_W-1:0] a);
        set_of=(a/LINE_BYTES)%SETS;
    endfunction
    function automatic integer word_of(input logic [ADDR_W-1:0] a);
        word_of=(a/4)%LINE_WORDS;
    endfunction
    function automatic [ADDR_W-1:0] line_of(input logic [ADDR_W-1:0] a);
        line_of=(a/LINE_BYTES)*LINE_BYTES;
    endfunction
    function automatic [31:0] mask_of(input logic [3:0] be);
        for(integer b=0;b<4;b=b+1)mask_of[b*8+:8]={8{be[b]}};
    endfunction

    assign cpu_req_ready=rst_n&&(count<Q);
    assign accept=cpu_req_valid&&cpu_req_ready;
    assign cpu_rsp_valid=rst_n&&(count!=0)&&(qs[head]==DONE);
    assign cpu_rsp_addr=qa[head]; assign cpu_rsp_id=qid[head];
    assign cpu_rsp_rdata=qd[head]; assign cpu_rsp_hit=qh[head];
    assign cpu_rsp_error=qe[head]; assign cpu_rsp_status=qstatus[head];
    assign pop=cpu_rsp_valid&&cpu_rsp_ready;
    assign mem_rsp_ready=rst_n;
    assign refill=mem_rsp_valid&&mem_rsp_ready;
    assign mshr_valid_o=mv;
    assign mshr_full_o=&mv;
    assign replay_full_o=count==Q;
    assign rq_count_o=count>7?3'd7:count[2:0];
    assign dbg_o={s1_valid,s2_valid,mem_req_valid,cpu_rsp_valid,accept,pop,refill,mshr_full_o};
    assign dbg2_o=count[7:0]; assign dbg3_o=active[7:0];
    assign rq_dbg_o=selected<0?8'hff:selected[7:0];
    assign mshr_dbg_o=refill_m<0?8'hff:refill_m[7:0];
    assign waiters_o=count[7:0];
    genvar g;
    generate for(g=0;g<MSHR_N;g=g+1)begin: expose
        assign mshr_line_o[g]=ml[g];
    end endgenerate

    // Combinational selection never consumes a transaction. Round-robin retry
    // prevents a full-MSHR miss from permanently blocking a younger cache hit.
    always @* begin
        active=0;free_m=-1;match_m=-1;
        for(integer i=0;i<MSHR_N;i=i+1)begin
            if(mv[i])active=active+1;
            if(!mv[i]&&free_m<0)free_m=i;
            if(mv[i]&&ml[i]==line_of(qa[s2_index]))match_m=i;
        end
        first_store=-1;
        for(integer age=0;age<Q;age=age+1)
            if(age<count&&qwe[(head+age)%Q]&&first_store<0)first_store=age;
        selected=-1;
        for(integer off=0;off<Q;off=off+1)begin
            if(qs[(scan+off)%Q]==NEW&&selected<0&&
               (first_store<0||(((scan+off)%Q-head+Q)%Q)<first_store||
                (((scan+off)%Q==head)&&active==0&&!mem_req_valid)))
                selected=(scan+off)%Q;
        end
        qset=set_of(qa[s2_index]);qword=word_of(qa[s2_index]);
        hit_slot=-1;free_slot=-1;
        for(integer w=0;w<WAYS;w=w+1)begin
            if(tags[qset*WAYS+w]==line_of(qa[s2_index])&&word_valid[qset*WAYS+w][qword]&&(EARLY_RESTART||!locked[qset*WAYS+w]))hit_slot=qset*WAYS+w;
        end
        // Prefer an unused way, then a round-robin unlocked victim.
        for(integer w=0;w<WAYS;w=w+1)
            if(!locked[qset*WAYS+w]&&word_valid[qset*WAYS+w]=='0&&free_slot<0)free_slot=qset*WAYS+w;
        for(integer w=0;w<WAYS;w=w+1)
            if(!locked[qset*WAYS+(victim_next[qset]+w)%WAYS]&&free_slot<0)
                free_slot=qset*WAYS+(victim_next[qset]+w)%WAYS;
        refill_m=-1;
        for(integer i=0;i<MSHR_N;i=i+1)
            if(mv[i]&&msent[i]&&ml[i]==line_of(mem_rsp_addr))refill_m=i;
        refill_word=word_of(mem_rsp_addr);refill_slot=0;next_beats='0;
        if(refill_m>=0)begin
            refill_slot=mslot[refill_m];
            next_beats=mbeats[refill_m]|( {{(LINE_WORDS-1){1'b0}},1'b1} <<refill_word);
        end
        last_beat=&next_beats;
        s2_blocked=s2_valid&&refill&&
            ((qa[s2_index]/LINE_BYTES)%BANKS==(mem_rsp_addr/LINE_BYTES)%BANKS);
    end

    always @(posedge clk or negedge rst_n)begin
        if(!rst_n)begin
            head<=0;tail<=0;count<=0;scan<=0;s1_valid<=0;s2_valid<=0;s1_index<=0;s2_index<=0;
            mv<='0;msent<='0;mem_req_valid<=0;mem_req_addr<=0;mem_req_we<=0;mem_req_wdata<=0;mem_req_be<=0;mem_owner<=0;
            miss_valid_o<=0;miss_addr_o<=0;
            stat_accepted<=0;stat_completed<=0;stat_hits<=0;stat_misses<=0;stat_merges<=0;stat_retries<=0;
            stat_bank_stalls<=0;stat_mem_reads<=0;stat_mem_writes<=0;stat_mshr_cycles<=0;stat_cycles<=0;
            for(integer i=0;i<Q;i=i+1)begin
                qs[i]<=FREE;qa[i]<=0;qw[i]<=0;qd[i]<=0;qb[i]<=0;qwe[i]<=0;qh[i]<=0;qe[i]<=0;
                qid[i]<=0;qm[i]<=0;qstatus[i]<=0;retried[i]<=0;
            end
            for(integer i=0;i<SETS*WAYS;i=i+1)begin word_valid[i]<='0;locked[i]<=0;tags[i]<=0;end
            for(integer i=0;i<SETS;i=i+1)victim_next[i]<=0;
            for(integer i=0;i<MSHR_N;i=i+1)begin ml[i]<=0;mslot[i]<=0;mbeats[i]<='0;end
        end else begin
            stat_cycles<=stat_cycles+1;stat_mshr_cycles<=stat_mshr_cycles+active;
            miss_valid_o<=0;
            count<=count+(accept?1:0)-(pop?1:0);
            if(pop)begin qs[head]<=FREE;head<=(head+1)%Q;stat_completed<=stat_completed+1;end
            if(accept)begin
                qs[tail]<=NEW;qa[tail]<=cpu_req_addr;qw[tail]<=cpu_req_wdata;qb[tail]<=cpu_req_be;
                qwe[tail]<=cpu_req_we;qid[tail]<=cpu_req_id;qe[tail]<=0;qh[tail]<=0;qd[tail]<=0;
                qstatus[tail]<=0;retried[tail]<=0;tail<=(tail+1)%Q;stat_accepted<=stat_accepted+1;
            end
            // Registered memory output: neither valid nor payload changes under backpressure.
            if(mem_req_valid)begin
                if(mem_req_ready)begin
                    mem_req_valid<=0;
                    if(mem_req_we)begin qs[mem_owner]<=DONE;stat_mem_writes<=stat_mem_writes+1;end
                    else begin msent[mem_owner]<=1;stat_mem_reads<=stat_mem_reads+1;end
                end
            end else begin: issue_memory
                integer chosen;
                chosen=-1;
                if(count!=0&&qs[head]==WRITE)begin
                    mem_req_valid<=1;mem_req_we<=1;mem_req_addr<=qa[head];
                    mem_req_wdata<=qw[head];mem_req_be<=qb[head];mem_owner<=head;
                end else begin
                    for(integer i=0;i<MSHR_N;i=i+1)if(mv[i]&&!msent[i]&&chosen<0)chosen=i;
                    if(chosen>=0)begin
                        mem_req_valid<=1;mem_req_we<=0;mem_req_addr<=ml[chosen];
                        mem_req_wdata<=0;mem_req_be<=0;mem_owner<=chosen;
                    end
                end
            end
            if(refill&&refill_m>=0)begin
                data[refill_slot*LINE_WORDS+refill_word]<=mem_rsp_data;
                word_valid[refill_slot]<=next_beats;mbeats[refill_m]<=next_beats;
                for(integer i=0;i<Q;i=i+1)begin
                    if(qs[i]==WAIT_FILL&&qm[i]==refill_m)begin
                        if(qwe[i])begin if(last_beat)qs[i]<=NEW;end
                        else if((EARLY_RESTART&&word_of(qa[i])==refill_word)||(!EARLY_RESTART&&last_beat))begin
                            qd[i]<=word_of(qa[i])==refill_word?mem_rsp_data:data[refill_slot*LINE_WORDS+word_of(qa[i])];
                            qs[i]<=DONE;
                        end
                    end
                end
                if(last_beat)begin mv[refill_m]<=0;msent[refill_m]<=0;locked[refill_slot]<=0;end
            end
            if(s2_blocked)stat_bank_stalls<=stat_bank_stalls+1;
            else begin
                s2_valid<=s1_valid;s2_index<=s1_index;s1_valid<=0;
                if(selected>=0)begin s1_valid<=1;s1_index<=selected;qs[selected]<=PIPE;scan<=(selected+1)%Q;end
                if(s2_valid)begin
                    if(qa[s2_index][1:0]!=0)begin qe[s2_index]<=1;qs[s2_index]<=DONE;end
                    else if(hit_slot>=0)begin
                        qh[s2_index]<=qstatus[s2_index]==0;
                        if(qstatus[s2_index]==0)stat_hits<=stat_hits+1;
                        if(qwe[s2_index])begin
                            data[hit_slot*LINE_WORDS+qword]<=
                                (data[hit_slot*LINE_WORDS+qword]&~mask_of(qb[s2_index]))|(qw[s2_index]&mask_of(qb[s2_index]));
                            qd[s2_index]<=0;qs[s2_index]<=WRITE;
                        end else begin qd[s2_index]<=data[hit_slot*LINE_WORDS+qword];qs[s2_index]<=DONE;end
                    end else if(match_m>=0)begin
                        qs[s2_index]<=WAIT_FILL;qm[s2_index]<=match_m;
                        qstatus[s2_index]<=retried[s2_index]?3:2;
                        stat_merges<=stat_merges+1;
                    end else if(free_m>=0&&free_slot>=0)begin
                        mv[free_m]<=1;msent[free_m]<=0;ml[free_m]<=line_of(qa[s2_index]);mslot[free_m]<=free_slot;mbeats[free_m]<='0;
                        locked[free_slot]<=1;tags[free_slot]<=line_of(qa[s2_index]);word_valid[free_slot]<='0;
                        victim_next[qset]<=((free_slot%WAYS)+1)%WAYS;
                        qs[s2_index]<=WAIT_FILL;qm[s2_index]<=free_m;qstatus[s2_index]<=retried[s2_index]?3:1;
                        stat_misses<=stat_misses+1;miss_valid_o<=1;miss_addr_o<=qa[s2_index];
                    end else begin qs[s2_index]<=NEW;retried[s2_index]<=1;qstatus[s2_index]<=3;stat_retries<=stat_retries+1;end
                end
            end
        end
    end
`ifndef SYNTHESIS
    initial begin
        if(DATA_W!=32||SETS<1||WAYS<1||LINE_WORDS<1||MSHR_N<1||Q<2||BANKS<1)
            $fatal(1,"Unsupported cache geometry");
        if((SETS&(SETS-1))!=0||(LINE_WORDS&(LINE_WORDS-1))!=0)
            $fatal(1,"SETS and LINE_WORDS must be powers of two");
    end
    always @(posedge clk)if(rst_n)begin
        if(count<0||count>Q)$fatal(1,"Transaction queue overflow");
        if(stat_accepted-stat_completed!=count)$fatal(1,"Outstanding accounting mismatch");
        if(refill&&refill_m<0)$fatal(1,"Unsolicited refill address %h",mem_rsp_addr);
        if(refill&&refill_m>=0&&mbeats[refill_m][refill_word])$fatal(1,"Duplicate refill word");
        // Two invariants the design relies on: a way being filled is never re-allocated,
        // and two MSHR entries never track the same line.
        if(s2_valid&&match_m<0&&hit_slot<0&&free_m>=0&&free_slot>=0&&locked[free_slot])
            $fatal(1,"Allocating a locked way %0d",free_slot);
        for(integer i=0;i<MSHR_N;i=i+1)
            for(integer j=i+1;j<MSHR_N;j=j+1)
                if(mv[i]&&mv[j]&&ml[i]==ml[j])$fatal(1,"Two MSHRs on one line %h",ml[i]);
    end
`endif
endmodule
