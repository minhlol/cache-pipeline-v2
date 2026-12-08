`timescale 1ns/1ps
// Inject a data-port fault while a younger store is waiting in EX.
// The faulting load and the younger store must never retire or modify memory.
module tb_cpu_error;
reg clk=0;always #5 clk=~clk;reg rst_n=0;
wire[31:0]ia;reg[31:0]ins;
wire qv,qw,rr,halted,cv,cwe;wire[31:0]qa,qd,cp,ci,cd;wire[3:0]be,cause;wire[15:0]qid;wire[4:0]rd;
reg rv=0;integer delay_count=0,accepted=0,retired_count=0;
rv32_pipeline cpu(.clk(clk),.rst_n(rst_n),.imem_addr(ia),.imem_data(ins),
 .dreq_valid(qv),.dreq_ready(1'b1),.dreq_addr(qa),.dreq_data(qd),.dreq_we(qw),.dreq_be(be),.dreq_id(qid),
 .drsp_valid(rv),.drsp_ready(rr),.drsp_data(32'hdeadbeef),.drsp_error(1'b1),
 .halted(halted),.halt_cause(cause),.commit_valid(cv),.commit_pc(cp),.commit_instruction(ci),.commit_we(cwe),.commit_rd(rd),.commit_data(cd));
always @*case(ia)
 0:ins=32'h00900313; // addi x6,x0,9: older instruction must commit
 4:ins=32'h00002083; // lw x1,0(x0): injected fault
 8:ins=32'h00002223; // sw x0,4(x0): must be cancelled
 default:ins=32'h00100073;
endcase
always @(posedge clk)if(rst_n)begin
 if(qv)begin
  if(qw||accepted!=0)$fatal(1,"Younger memory request escaped fault");
  accepted=accepted+1;delay_count=5;
 end
 if(cv)begin
  if(cp!=0||!cwe||rd!=6||cd!=9)$fatal(1,"Wrong commit around memory fault");
  retired_count=retired_count+1;
 end
end
always @(negedge clk)if(rst_n)begin
 if(delay_count>0)delay_count=delay_count-1;
 rv=accepted==1&&delay_count==0&&!halted;
end
initial begin
 repeat(3)@(negedge clk);#1 rst_n=1;
 wait(halted);@(negedge clk);
 if(cause!=4||accepted!=1||retired_count!=1||cpu.regs[1]!=0)$fatal(1,"Fault precision failed");
 $display("PASS CPU memory fault cancels younger store");$finish;
end
initial begin #10000;$fatal(1,"CPU fault timeout");end
endmodule
