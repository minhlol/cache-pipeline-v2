`timescale 1ns/1ps
module tb_cache_trace #(
    parameter SETS=8,WAYS=2,LINE_WORDS=4,MSHRS=4,QUEUE=32,BANKS=4,EARLY=1,
    parameter MEM_LAT=20, BACKPRESSURE=1, INTERLEAVE=1, SERIAL=0
);
    localparam MAXR=20000, WORDS=262144, MP=64;
    reg clk=0;always #5 clk=~clk;
    reg rst_n=0;
    reg cpu_req_valid=0,cpu_req_we=0,cpu_rsp_ready=1;
    reg [31:0] cpu_req_addr=0,cpu_req_wdata=0;
    reg [3:0] cpu_req_be=15;reg [15:0] cpu_req_id=0;
    wire cpu_req_ready,cpu_rsp_valid,cpu_rsp_hit,cpu_rsp_error;
    wire [31:0] cpu_rsp_addr,cpu_rsp_rdata;wire [15:0] cpu_rsp_id;wire [1:0]cpu_rsp_status;
    wire mem_req_valid,mem_req_we,mem_rsp_ready;
    wire [31:0] mem_req_addr,mem_req_wdata;wire [3:0]mem_req_be;
    reg mem_req_ready=1,mem_rsp_valid=0;reg [31:0]mem_rsp_addr=0,mem_rsp_data=0;
    wire [MSHRS-1:0] mshr_valid_o;
    cache_top #(.SETS(SETS),.WAYS(WAYS),.LINE_WORDS(LINE_WORDS),.MSHR_N(MSHRS),.RQ_DEPTH(QUEUE),.BANKS(BANKS),.EARLY_RESTART(EARLY)) dut(
        .clk(clk),.rst_n(rst_n),.cpu_req_valid(cpu_req_valid),.cpu_req_ready(cpu_req_ready),
        .cpu_req_addr(cpu_req_addr),.cpu_req_we(cpu_req_we),.cpu_req_be(cpu_req_be),.cpu_req_wdata(cpu_req_wdata),.cpu_req_id(cpu_req_id),
        .cpu_rsp_valid(cpu_rsp_valid),.cpu_rsp_ready(cpu_rsp_ready),.cpu_rsp_rdata(cpu_rsp_rdata),.cpu_rsp_addr(cpu_rsp_addr),
        .cpu_rsp_id(cpu_rsp_id),.cpu_rsp_hit(cpu_rsp_hit),.cpu_rsp_error(cpu_rsp_error),.cpu_rsp_status(cpu_rsp_status),
        .mem_req_valid(mem_req_valid),.mem_req_ready(mem_req_ready),.mem_req_addr(mem_req_addr),.mem_req_we(mem_req_we),.mem_req_wdata(mem_req_wdata),.mem_req_be(mem_req_be),
        .mem_rsp_valid(mem_rsp_valid),.mem_rsp_ready(mem_rsp_ready),.mem_rsp_addr(mem_rsp_addr),.mem_rsp_data(mem_rsp_data),.mshr_valid_o(mshr_valid_o)
    );
    reg [31:0] backing[0:WORDS-1],reference[0:WORDS-1];
    reg [31:0] ta[0:MAXR-1],tw[0:MAXR-1],expected[0:MAXR-1];
    integer tid[0:MAXR-1],twe[0:MAXR-1],arrival[0:MAXR-1],tbe[0:MAXR-1],accepted_at[0:MAXR-1];
    reg seen[0:MAXR-1];
    reg mpvalid[0:MP-1];reg[31:0]mpaddr[0:MP-1];integer mpdue[0:MP-1],mpword[0:MP-1];
    integer n=0,sent=0,received=0,cyc=0,mcursor=0,response_slot=-1,max_active=0,last_response=0,drain_at=0;
    integer fd,txfd,summaryfd,rc,act,free_slot;
    reg [31:0] rng=32'h06dec026;
    string trace_path,txn_path,summary_path,line,wave_path;
    reg rsp_held=0,mem_held=0,req_held=0;
    reg [83:0]prev_rsp;reg [68:0]prev_mem;reg [84:0]prev_req;
    function automatic [31:0] init_word(input [31:0]a);init_word=a^32'ha5a5a5e5;endfunction
    always @(posedge clk)if(rst_n)begin
        if(rsp_held&&(!cpu_rsp_valid||{cpu_rsp_addr,cpu_rsp_rdata,cpu_rsp_id,cpu_rsp_hit,cpu_rsp_error,cpu_rsp_status}!==prev_rsp))$fatal(1,"Response changed under backpressure");
        if(mem_held&&(!mem_req_valid||{mem_req_addr,mem_req_wdata,mem_req_we,mem_req_be}!==prev_mem))$fatal(1,"Memory request changed under backpressure");
        if(req_held&&(!cpu_req_valid||{cpu_req_addr,cpu_req_wdata,cpu_req_id,cpu_req_we,cpu_req_be}!==prev_req))$fatal(1,"Driver changed request under backpressure");
        rsp_held=cpu_rsp_valid&&!cpu_rsp_ready;prev_rsp={cpu_rsp_addr,cpu_rsp_rdata,cpu_rsp_id,cpu_rsp_hit,cpu_rsp_error,cpu_rsp_status};
        mem_held=mem_req_valid&&!mem_req_ready;prev_mem={mem_req_addr,mem_req_wdata,mem_req_we,mem_req_be};
        req_held=cpu_req_valid&&!cpu_req_ready;prev_req={cpu_req_addr,cpu_req_wdata,cpu_req_id,cpu_req_we,cpu_req_be};
        if(cpu_req_valid&&cpu_req_ready)begin
            accepted_at[sent]=cyc;
            if(cpu_req_addr[1:0]==0)begin
                if(cpu_req_we)begin
                    for(integer b=0;b<4;b=b+1)if(cpu_req_be[b])reference[cpu_req_addr>>2][8*b+:8]=cpu_req_wdata[8*b+:8];
                    expected[sent]=0;
                end else expected[sent]=reference[cpu_req_addr>>2];
            end else expected[sent]=0;
            sent=sent+1;
        end
        if(cpu_rsp_valid&&cpu_rsp_ready)begin
            if(received>=sent||cpu_rsp_id!==tid[received][15:0])$fatal(1,"Response ID/order mismatch %d expected %d",cpu_rsp_id,tid[received]);
            if(seen[received])$fatal(1,"Duplicate completion");seen[received]=1;
            if(cpu_rsp_addr!==ta[received])$fatal(1,"Response address mismatch");
            if(cpu_rsp_error!==(ta[received][1:0]!=0))$fatal(1,"Alignment error flag mismatch");
            if(cpu_rsp_rdata!==expected[received])$fatal(1,"Data mismatch id=%d addr=%h expected=%h got=%h",cpu_rsp_id,cpu_rsp_addr,expected[received],cpu_rsp_rdata);
            $fdisplay(txfd,"{\"request_id\":%0d,\"address\":%0d,\"write\":%0d,\"write_data\":%0d,\"byte_enable\":%0d,\"response_data\":%0d,\"error\":%0d,\"arrival\":%0d,\"accept_cycle\":%0d,\"complete_cycle\":%0d,\"status\":%0d}",cpu_rsp_id,cpu_rsp_addr,twe[received],tw[received],tbe[received],cpu_rsp_rdata,cpu_rsp_error,arrival[received],accepted_at[received],cyc,cpu_rsp_status);
            received=received+1;last_response=cyc;
        end
        if(mem_req_valid&&mem_req_ready)begin
            if(mem_req_addr>>2>=WORDS)$fatal(1,"Memory address out of test range");
            if(mem_req_we)begin
                for(integer b=0;b<4;b=b+1)if(mem_req_be[b])backing[mem_req_addr>>2][8*b+:8]=mem_req_wdata[8*b+:8];
            end else begin
                free_slot=-1;for(integer i=0;i<MP;i=i+1)if(!mpvalid[i]&&free_slot<0)free_slot=i;
                if(free_slot<0)$fatal(1,"Memory pending overflow");
                mpvalid[free_slot]=1;mpaddr[free_slot]=mem_req_addr;mpword[free_slot]=0;mpdue[free_slot]=cyc+MEM_LAT;
            end
        end
        if(mem_rsp_valid&&mem_rsp_ready)begin
            if(response_slot<0)$fatal(1,"Memory driver lost response ownership");
            mpword[response_slot]=mpword[response_slot]+1;
            if(mpword[response_slot]==LINE_WORDS)mpvalid[response_slot]=0;
            if(INTERLEAVE||!mpvalid[response_slot])mcursor=(response_slot+1)%MP;
            else mcursor=response_slot;
        end
        act=0;for(integer i=0;i<MSHRS;i=i+1)if(mshr_valid_o[i])act=act+1;
        if(act>max_active)max_active=act;
        cyc=cyc+1;
        if(cyc>500000)$fatal(1,"Timeout sent=%d received=%d",sent,received);
    end
    always @(negedge clk)if(rst_n)begin
        rng=rng*32'd1664525+32'd1013904223;
        cpu_rsp_ready=!BACKPRESSURE||rng[2:0]!=0;
        mem_req_ready=!BACKPRESSURE||rng[5:3]>1;
        cpu_req_valid=sent<n&&arrival[sent]<=cyc&&(!SERIAL||sent==received);
        if(sent<n)begin
            cpu_req_addr=ta[sent];cpu_req_wdata=tw[sent];cpu_req_we=twe[sent]!=0;cpu_req_id=tid[sent][15:0];cpu_req_be=tbe[sent][3:0];
        end
        mem_rsp_valid=0;response_slot=-1;
        for(integer off=0;off<MP;off=off+1)
            if(mpvalid[(mcursor+off)%MP]&&mpdue[(mcursor+off)%MP]<=cyc&&response_slot<0)response_slot=(mcursor+off)%MP;
        if(response_slot>=0)begin
            mem_rsp_valid=1;mem_rsp_addr=mpaddr[response_slot]+4*mpword[response_slot];mem_rsp_data=backing[mem_rsp_addr>>2];
        end
    end
    initial begin
        for(integer i=0;i<WORDS;i=i+1)begin backing[i]=init_word(i*4);reference[i]=init_word(i*4);end
        for(integer i=0;i<MP;i=i+1)begin mpvalid[i]=0;mpword[i]=0;mpdue[i]=0;mpaddr[i]=0;end
        for(integer i=0;i<MAXR;i=i+1)seen[i]=0;
        if(!$value$plusargs("TRACE=%s",trace_path))$fatal(1,"Need +TRACE");
        if(!$value$plusargs("TXN=%s",txn_path))txn_path="build/transactions.jsonl";
        if(!$value$plusargs("SUMMARY=%s",summary_path))summary_path="build/summary.json";
        fd=$fopen(trace_path,"r");if(!fd)$fatal(1,"Cannot open trace");
        while(!$feof(fd))begin
            rc=$fgets(line,fd);
            if(rc&&line.len()>0&&line[0]!=35)begin
                tbe[n]=15;
                rc=$sscanf(line,"%d %h %d %h %d %h",tid[n],ta[n],twe[n],tw[n],arrival[n],tbe[n]);
                if(rc>=5)begin
                    if(n>=MAXR-1||ta[n]>>2>=WORDS)$fatal(1,"Trace exceeds testbench capacity");
                    n=n+1;
                end
            end
        end
        $fclose(fd);if(n==0)$fatal(1,"Empty trace");
        txfd=$fopen(txn_path,"w");if(!txfd)$fatal(1,"Cannot open transaction output");
        if($value$plusargs("WAVES=%s",wave_path))begin $dumpfile(wave_path);$dumpvars(1,tb_cache_trace);$dumpvars(1,dut);end
        repeat(3)@(negedge clk);#1 rst_n=1;
        wait(received==n&&dut.mv==0&&!mem_req_valid&&dut.count==0);@(negedge clk);drain_at=cyc;repeat(2)@(negedge clk);
        if(sent!=n||dut.count!=0||dut.stat_accepted!=dut.stat_completed)$fatal(1,"Final accounting mismatch");
        for(integer i=0;i<WORDS;i=i+1)if(backing[i]!==reference[i])$fatal(1,"Backing memory mismatch at %h",i*4);
        summaryfd=$fopen(summary_path,"w");
        $fdisplay(summaryfd,"{\"passed\":true,\"requests\":%0d,\"responses\":%0d,\"response_cycles\":%0d,\"drain_cycles\":%0d,\"memory_reads\":%0d,\"memory_writes\":%0d,\"hits\":%0d,\"merges\":%0d,\"retries\":%0d,\"bank_stalls\":%0d,\"max_mshr\":%0d,\"mshr_occupied_cycles\":%0d}",sent,received,last_response+1,drain_at,dut.stat_mem_reads,dut.stat_mem_writes,dut.stat_hits,dut.stat_merges,dut.stat_retries,dut.stat_bank_stalls,max_active,dut.stat_mshr_cycles);
        $fclose(summaryfd);$fclose(txfd);
        $display("PASS cache requests=%0d cycles=%0d max_mshr=%0d",received,last_response+1,max_active);$finish;
    end
endmodule
