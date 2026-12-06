`timescale 1ns/1ps
// Independent directed probes; DUT is the unmodified reviewed commit.
// Requests/data driven on falling edge; handshakes sampled on rising edge.
module tb_review;
reg clk=0; always #5 clk=~clk;
reg rst_n=0;
reg cpu_req_valid=0,cpu_req_we=0,cpu_rsp_ready=1,mem_req_ready=1,mem_rsp_valid=0;
reg [31:0] cpu_req_addr=0,cpu_req_wdata=0,mem_rsp_addr=0,mem_rsp_data=0;
reg [3:0] cpu_req_be=15;
wire cpu_req_ready,cpu_rsp_valid,cpu_rsp_hit,mem_req_valid,mem_rsp_ready;
wire [31:0] cpu_rsp_rdata,cpu_rsp_addr,mem_req_addr;
wire mem_req_we; wire [31:0] mem_req_wdata; wire [3:0] mem_req_be;
reg [31:0] backing[0:65535];
cache_top dut(.cpu_req_id(16'd0),.mem_req_we(mem_req_we),.mem_req_wdata(mem_req_wdata),.mem_req_be(mem_req_be),.clk(clk),.rst_n(rst_n),.cpu_req_valid(cpu_req_valid),.cpu_req_ready(cpu_req_ready),
.cpu_req_addr(cpu_req_addr),.cpu_req_we(cpu_req_we),.cpu_req_be(cpu_req_be),.cpu_req_wdata(cpu_req_wdata),
.cpu_rsp_valid(cpu_rsp_valid),.cpu_rsp_ready(cpu_rsp_ready),.cpu_rsp_rdata(cpu_rsp_rdata),.cpu_rsp_addr(cpu_rsp_addr),.cpu_rsp_hit(cpu_rsp_hit),
.mem_req_valid(mem_req_valid),.mem_req_ready(mem_req_ready),.mem_req_addr(mem_req_addr),
.mem_rsp_valid(mem_rsp_valid),.mem_rsp_ready(mem_rsp_ready),.mem_rsp_addr(mem_rsp_addr),.mem_rsp_data(mem_rsp_data));
integer cyc=0,accepted=0,responses=0,memaccepted=0,memoffered=0;
integer qhead=0,qtail=0,beat=0;
reg memory_enable=1;
reg [31:0] mq[0:255]; integer due[0:255];
reg [31:0] last_data=0,last_addr=0;
integer case_id=0,replay_pushes=0;
function automatic [31:0] initial_data(input [31:0] addr);
initial_data=32'h10000000+(addr>>2);
endfunction
always @(posedge clk) if(rst_n) begin
 cyc=cyc+1;
 if(cpu_req_valid&&cpu_req_ready) accepted=accepted+1;
 if(cpu_rsp_valid&&cpu_rsp_ready) begin
   responses=responses+1; last_data=cpu_rsp_rdata;last_addr=cpu_rsp_addr;
   $display("RESPONSE cycle=%0d addr=%08h data=%08h hit=%0d",cyc,last_addr,last_data,cpu_rsp_hit);
 end
 replay_pushes=dut.stat_retries;
 if(mem_req_valid) memoffered=memoffered+1;
 if(mem_req_valid&&mem_req_ready) begin
   if(mem_req_we)begin
    for(integer b=0;b<4;b=b+1)if(mem_req_be[b])backing[mem_req_addr>>2][8*b+:8]=mem_req_wdata[8*b+:8];
   end else begin mq[qtail]=mem_req_addr;due[qtail]=cyc+30;qtail=qtail+1;memaccepted=memaccepted+1;end
 end
 if(mem_rsp_valid&&mem_rsp_ready) begin
   if(beat==3) begin beat=0;qhead=qhead+1; end else beat=beat+1;
 end
end
always @(negedge clk) begin
 mem_rsp_valid=0;
 if(rst_n&&memory_enable&&qhead<qtail&&cyc>=due[qhead]) begin
   mem_rsp_valid=1;mem_rsp_addr=mq[qhead]+4*beat;mem_rsp_data=backing[mem_rsp_addr>>2];
 end
end
task send(input bit we,input [31:0] addr,input [31:0] data);
 integer guard;
 begin
 @(negedge clk);cpu_req_valid=1;cpu_req_we=we;cpu_req_addr=addr;cpu_req_wdata=data;
 guard=0;
 do begin @(posedge clk);guard=guard+1;if(guard>200)$fatal(1,"INPUT TIMEOUT");end while(!cpu_req_ready);
 #1;
 end
endtask
task idle(input integer n);
 begin @(negedge clk);cpu_req_valid=0;repeat(n)@(negedge clk);end
endtask
task check_value(input [31:0] expected,input [255:0] name);
 begin
 $display("CHECK %0s expected=%08h observed=%08h accepted=%0d responses=%0d memory_handshakes=%0d replay_pushes=%0d",name,expected,last_data,accepted,responses,memaccepted,replay_pushes);
 if(last_data!==expected||responses!=accepted) $fatal(1,"FAIL case=%0d",case_id);
 end
endtask
initial begin
 for(integer i=0;i<65536;i=i+1)backing[i]=initial_data(i*4);
 if(!$value$plusargs("CASE=%d",case_id))case_id=0;
 repeat(3)@(negedge clk);rst_n=1;
 case(case_id)
 0: begin send(0,0,0);idle(70);check_value(initial_data(0),"control_load");end
 1: begin
   cpu_rsp_ready=0;send(0,0,0);idle(70);cpu_rsp_ready=1;idle(20);
   $display("CHECK response_backpressure expected_responses=1 observed=%0d accepted=%0d rspq=%0d",responses,accepted,dut.count);
   if(responses!=1)$fatal(1,"FAIL response_lost");
 end
 2: begin
   mem_req_ready=0;send(0,0,0);idle(10);mem_req_ready=1;idle(80);
   $display("CHECK memory_backpressure expected_responses=1 observed=%0d offered=%0d handshakes=%0d mshr=%b",responses,memoffered,memaccepted,dut.mshr_valid_o);
   if(responses!=1)$fatal(1,"FAIL memory_request_lost");
 end
 3: begin
   send(0,0,0);send(1,0,32'hdeadbeef);idle(70);send(0,0,0);idle(15);check_value(32'hdeadbeef,"merged_store");
 end
 4: begin
   send(0,0,0);send(0,16,0);send(0,32,0);send(0,48,0);send(1,64,32'hcafebabe);
   idle(140);send(0,64,0);idle(15);check_value(32'hcafebabe,"replayed_store");
 end
 5: begin
   send(0,0,0);idle(70);send(1,0,32'hdeadbeef);send(0,0,0);idle(15);check_value(32'hdeadbeef,"store_load_consecutive");
 end
 6: begin
   send(0,0,0);send(1,16,32'hcafebabe);idle(80);send(0,16,0);idle(15);check_value(32'hcafebabe,"store_mshr_entry_one");
 end
 7: begin
   send(0,0,0);idle(60);send(1,0,32'hdeadbeef);idle(15);
   send(0,128,0);idle(60);send(0,256,0);idle(60);send(0,0,0);idle(60);check_value(32'hdeadbeef,"dirty_eviction");
 end
 8: begin
   send(1,0,32'hdeadbeef);idle(70);send(0,0,0);idle(15);check_value(32'hdeadbeef,"control_primary_store");
 end
 9: begin
   send(0,0,0);idle(70);send(1,0,32'hdeadbeef);idle(15);send(0,0,0);idle(15);check_value(32'hdeadbeef,"control_spaced_store_load");
 end
 endcase
 $display("PASS case=%0d",case_id);$finish;
end
initial begin #100000;$fatal(1,"GLOBAL TIMEOUT");end
endmodule
