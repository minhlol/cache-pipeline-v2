`timescale 1ns/1ps
// Test environment only: addressed burst read channel + byte-masked write-through.
module memory_model #(parameter LINE_WORDS=4,LATENCY=20,WORDS=16384,BACKPRESSURE=1)(
    input logic clk,rst_n,input logic req_valid,output logic req_ready,
    input logic [31:0] req_addr,req_wdata,input logic req_we,input logic [3:0]req_be,
    output logic rsp_valid,input logic rsp_ready,output logic [31:0]rsp_addr,rsp_data
);
    reg[31:0]mem[0:WORDS-1];reg busy[0:63];reg[31:0]addr[0:63];integer due[0:63],word_index[0:63];
    integer cycle=0,cursor=0,chosen=-1,free_slot;reg[31:0]rng=32'h55aacc77;
    function automatic[31:0]init_word(input[31:0]a);init_word=a^32'ha5a5a5e5;endfunction
    initial begin
        req_ready=0;rsp_valid=0;rsp_addr=0;rsp_data=0;
        for(integer i=0;i<WORDS;i=i+1)mem[i]=init_word(i*4);
        for(integer i=0;i<64;i=i+1)begin busy[i]=0;addr[i]=0;due[i]=0;word_index[i]=0;end
    end
    always @(posedge clk)begin
        if(!rst_n)begin cycle=0;cursor=0;for(integer i=0;i<64;i=i+1)busy[i]=0;end
        else begin
            cycle=cycle+1;
            if(req_valid&&req_ready)begin
                if(req_addr>>2>=WORDS)$fatal(1,"Memory range error %h",req_addr);
                if(req_we)begin
                    for(integer b=0;b<4;b=b+1)if(req_be[b])mem[req_addr>>2][8*b+:8]=req_wdata[8*b+:8];
                end else begin
                    free_slot=-1;for(integer i=0;i<64;i=i+1)if(!busy[i]&&free_slot<0)free_slot=i;
                    if(free_slot<0)$fatal(1,"Memory queue overflow");
                    busy[free_slot]=1;addr[free_slot]=req_addr;due[free_slot]=cycle+LATENCY;word_index[free_slot]=0;
                end
            end
            if(rsp_valid&&rsp_ready)begin
                word_index[chosen]=word_index[chosen]+1;
                if(word_index[chosen]==LINE_WORDS)busy[chosen]=0;
                cursor=(chosen+1)%64;
            end
        end
    end
    always @(negedge clk)begin
        if(!rst_n)begin rsp_valid=0;req_ready=0;end
        else begin
            rng=rng*32'd1664525+32'd1013904223;req_ready=!BACKPRESSURE||rng[3:0]>3;
            if(!rsp_valid||rsp_ready)begin
                chosen=-1;
                for(integer off=0;off<64;off=off+1)if(busy[(cursor+off)%64]&&due[(cursor+off)%64]<=cycle&&chosen<0)chosen=(cursor+off)%64;
                rsp_valid=chosen>=0;
                if(chosen>=0)begin rsp_addr=addr[chosen]+4*word_index[chosen];rsp_data=mem[rsp_addr>>2];end
            end
        end
    end
endmodule
