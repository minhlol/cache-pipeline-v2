`timescale 1ns/1ps
module tb_cpu #(parameter FORWARDING=1,MEM_LAT=20,BACKPRESSURE=1);
    reg clk=0;always #5 clk=~clk;reg rst_n=0;
    wire[31:0]imem_addr;reg[31:0]imem_data;reg[31:0]rom[0:4095];
    wire req_v,req_r,req_we,rsp_v,rsp_r,rsp_error;
    wire[31:0]req_a,req_d,rsp_d;wire[3:0]req_be;wire[15:0]req_id;
    wire mreq_v,mreq_r,mreq_we,mrsp_v,mrsp_r;wire[31:0]mreq_a,mreq_d,mrsp_a,mrsp_d;wire[3:0]mreq_be;
    wire halted;wire[3:0]cause;wire commit_v,commit_we;wire[4:0]commit_rd;wire[31:0]commit_pc,commit_insn,commit_data;
    wire[4:0]stage_valid;wire[4:0][31:0]stage_pc;
    rv32_pipeline #(.FORWARDING(FORWARDING))cpu(
      .clk(clk),.rst_n(rst_n),.imem_addr(imem_addr),.imem_data(imem_data),
      .dreq_valid(req_v),.dreq_ready(req_r),.dreq_addr(req_a),.dreq_data(req_d),.dreq_we(req_we),.dreq_be(req_be),.dreq_id(req_id),
      .drsp_valid(rsp_v),.drsp_ready(rsp_r),.drsp_data(rsp_d),.drsp_error(rsp_error),
      .halted(halted),.halt_cause(cause),.commit_valid(commit_v),.commit_pc(commit_pc),.commit_instruction(commit_insn),.commit_data(commit_data),.commit_we(commit_we),.commit_rd(commit_rd),
      .stage_valid(stage_valid),.stage_pc(stage_pc)
    );
    cache_top cache(.clk(clk),.rst_n(rst_n),
      .cpu_req_valid(req_v),.cpu_req_ready(req_r),.cpu_req_addr(req_a),.cpu_req_wdata(req_d),.cpu_req_we(req_we),.cpu_req_be(req_be),.cpu_req_id(req_id),
      .cpu_rsp_valid(rsp_v),.cpu_rsp_ready(rsp_r),.cpu_rsp_rdata(rsp_d),.cpu_rsp_error(rsp_error),
      .mem_req_valid(mreq_v),.mem_req_ready(mreq_r),.mem_req_addr(mreq_a),.mem_req_wdata(mreq_d),.mem_req_we(mreq_we),.mem_req_be(mreq_be),
      .mem_rsp_valid(mrsp_v),.mem_rsp_ready(mrsp_r),.mem_rsp_addr(mrsp_a),.mem_rsp_data(mrsp_d));
    memory_model #(.LATENCY(MEM_LAT),.BACKPRESSURE(BACKPRESSURE))memory(
      .clk(clk),.rst_n(rst_n),.req_valid(mreq_v),.req_ready(mreq_r),.req_addr(mreq_a),.req_wdata(mreq_d),.req_we(mreq_we),.req_be(mreq_be),
      .rsp_valid(mrsp_v),.rsp_ready(mrsp_r),.rsp_addr(mrsp_a),.rsp_data(mrsp_d));
    always @*imem_data=imem_addr<16384?rom[imem_addr>>2]:32'hffffffff;
    integer commits=0,tfd,sfd,lfd,fd,c,insn;
    string program_path,trace_path,summary_path,timeline_path,waves;
    always @(posedge clk)if(rst_n&&!halted)begin
        if(cpu.cycles>100000)$fatal(1,"CPU timeout");
        if(commit_v)begin
            $fdisplay(tfd,"{\"pc\":%0d,\"instruction\":%0d,\"rd\":%0d,\"write\":%0d,\"data\":%0d,\"cycle\":%0d}",commit_pc,commit_insn,commit_rd,commit_we,commit_data,cpu.cycles);
            commits=commits+1;
        end
        if(lfd)$fdisplay(lfd,"{\"cycle\":%0d,\"valid\":%0d,\"pc\":[%0d,%0d,%0d,%0d,%0d],\"memory_stall\":%0d,\"data_stall\":%0d,\"flush\":%0d,\"mshr\":%0d}",cpu.cycles,stage_valid,stage_pc[0],stage_pc[1],stage_pc[2],stage_pc[3],stage_pc[4],cpu.mem_wait,cpu.dependency_stall,cpu.redirect,cache.active);
    end
    initial begin
        for(integer i=0;i<4096;i=i+1)rom[i]=32'h00100073;
        if(!$value$plusargs("PROGRAM=%s",program_path))$fatal(1,"Need +PROGRAM");
        if(!$value$plusargs("COMMITS=%s",trace_path))trace_path="build/cpu-commits.jsonl";
        if(!$value$plusargs("SUMMARY=%s",summary_path))summary_path="build/cpu-summary.json";
        fd=$fopen(program_path,"r");if(!fd)$fatal(1,"Cannot open program");c=0;
        while(!$feof(fd))begin insn=$fscanf(fd,"%h",rom[c]);if(insn==1)c=c+1;else insn=$fgetc(fd);end
        $fclose(fd);tfd=$fopen(trace_path,"w");if(!tfd)$fatal(1,"Cannot open commit trace");
        lfd=0;if($value$plusargs("TIMELINE=%s",timeline_path))lfd=$fopen(timeline_path,"w");
        if($value$plusargs("WAVES=%s",waves))begin $dumpfile(waves);$dumpvars(1,tb_cpu);$dumpvars(1,cpu);$dumpvars(1,cache);end
        repeat(3)@(negedge clk);#1 rst_n=1;
        wait(halted);wait(cache.mv==0&&!mreq_v);repeat(2)@(negedge clk);
        if(cache.count!=0)$fatal(1,"CPU halt with unresolved request");
        sfd=$fopen(summary_path,"w");
        $fwrite(sfd,"{\"halt_cause\":%0d,\"cycles\":%0d,\"retired\":%0d,\"data_stalls\":%0d,\"memory_stalls\":%0d,\"flushes\":%0d,\"forwarded\":%0d,\"registers\":[",cause,cpu.cycles,cpu.retired,cpu.load_use_stalls,cpu.memory_stalls,cpu.flushes,cpu.forwarded);
        for(integer i=0;i<32;i=i+1)$fwrite(sfd,"%s%0d",i==0?"":",",cpu.regs[i]);
        $fwrite(sfd,"],\"memory\":{");c=0;
        for(integer i=0;i<16384;i=i+1)if(memory.mem[i]!==memory.init_word(i*4))begin
            $fwrite(sfd,"%s\"%0d\":%0d",c==0?"":",",i*4,memory.mem[i]);c=c+1;
        end
        $fdisplay(sfd,"},\"cache_reads\":%0d,\"cache_writes\":%0d}",cache.stat_mem_reads,cache.stat_mem_writes);
        $fclose(tfd);$fclose(sfd);if(lfd)$fclose(lfd);
        $display("CPU finished cause=%0d retired=%0d cycles=%0d",cause,cpu.retired,cpu.cycles);$finish;
    end
endmodule
