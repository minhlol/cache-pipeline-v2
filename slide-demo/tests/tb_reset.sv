`timescale 1ns/1ps
module tb_reset;
reg clk=0;always #5 clk=~clk;reg rst_n=0;
reg cv=0,cwe=0,crr=0;reg[31:0]ca=0,cw=0;reg[15:0]cid=0;
wire cr,rv,re,mv,mr,mwe,mrv,mrr;wire[31:0]rd,ma,mw,mra,mrd;wire[15:0]rid;wire[3:0]mb;
cache_top dut(.clk(clk),.rst_n(rst_n),.cpu_req_valid(cv),.cpu_req_ready(cr),.cpu_req_addr(ca),.cpu_req_we(cwe),.cpu_req_be(4'hf),.cpu_req_wdata(cw),.cpu_req_id(cid),
 .cpu_rsp_valid(rv),.cpu_rsp_ready(crr),.cpu_rsp_rdata(rd),.cpu_rsp_id(rid),.cpu_rsp_error(re),
 .mem_req_valid(mv),.mem_req_ready(mr),.mem_req_addr(ma),.mem_req_we(mwe),.mem_req_be(mb),.mem_req_wdata(mw),
 .mem_rsp_valid(mrv),.mem_rsp_ready(mrr),.mem_rsp_addr(mra),.mem_rsp_data(mrd));
memory_model memory(.clk(clk),.rst_n(rst_n),.req_valid(mv),.req_ready(mr),.req_addr(ma),.req_we(mwe),.req_be(mb),.req_wdata(mw),.rsp_valid(mrv),.rsp_ready(mrr),.rsp_addr(mra),.rsp_data(mrd));
task reset_all;
begin @(negedge clk);rst_n=0;cv=0;crr=0;repeat(3)@(negedge clk);#1 rst_n=1;end
endtask
task send(input[15:0]id,input[31:0]address);
begin @(negedge clk);cv=1;cid=id;ca=address;do @(posedge clk);while(!cr);@(negedge clk);cv=0;end
endtask
initial begin
 reset_all();send(1,0);wait(mv&&mr);@(posedge clk);reset_all(); // cancel an issued miss
 send(2,64);wait(rv);repeat(4)@(negedge clk);reset_all(); // cancel a held response
 send(3,128);@(negedge clk);crr=1;
 wait(rv);@(posedge clk);
 if(rid!=3||rd!==(32'd128^32'ha5a5a5e5)||re)$fatal(1,"Stale response survived reset");
 @(negedge clk);wait(dut.mv==0);repeat(40)begin @(posedge clk);if(rv)$fatal(1,"Duplicate after reset");end
 if(dut.stat_accepted!=1||dut.stat_completed!=1)$fatal(1,"Reset accounting");
 $display("PASS reset cancels pending miss and held response");$finish;
end
initial begin #100000;$fatal(1,"Reset test timeout");end
endmodule
