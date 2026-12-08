// Five-stage, single-issue, in-order teaching core. RV32I integer operations,
// no CSR/interrupt/privilege machinery. EBREAK ends the simulator demonstration;
// illegal or misaligned operations halt with a nonzero cause. Instruction ROM
// is combinational and separate from the data-cache port. Static not-taken.
module rv32_pipeline # (parameter FORWARDING=1)(
    input logic clk,rst_n,
    output logic [31:0] imem_addr,input logic [31:0] imem_data,
    output logic dreq_valid,input logic dreq_ready,
    output logic [31:0] dreq_addr,dreq_data,output logic dreq_we,output logic [3:0] dreq_be,
    output logic [15:0] dreq_id,
    input logic drsp_valid,output logic drsp_ready,input logic [31:0] drsp_data,input logic drsp_error,
    output logic halted,output logic [3:0] halt_cause,
    output logic commit_valid,output logic [31:0] commit_pc,commit_instruction,commit_data,
    output logic commit_we,output logic [4:0] commit_rd,
    output logic [4:0] stage_valid,output logic [4:0][31:0] stage_pc,
    output logic [31:0] cycles,retired,load_use_stalls,memory_stalls,flushes,forwarded
);
    logic [31:0] regs[0:31];
    logic [31:0] pc, id_pc,id_insn,ex_pc,ex_insn,mem_pc,mem_insn,wb_pc,wb_insn;
    logic id_v,ex_v,mem_v,wb_v,fetch_stopped;
    logic [4:0] ex_rs1,ex_rs2,ex_rd,mem_rd,wb_rd;
    logic [31:0] ex_a,ex_b,ex_imm,mem_result,mem_store,wb_result;
    logic [3:0] ex_alu;
    logic ex_use1,ex_use2;
    logic ex_regwrite,ex_load,ex_store,ex_imm_sel,ex_lui,ex_auipc,ex_jal,ex_jalr,ex_branch,ex_halt;
    logic [2:0] ex_f3,mem_f3;
    logic [3:0] ex_cause,mem_cause,wb_cause;
    logic mem_regwrite,mem_load,mem_write,mem_halt,mem_sent,wb_regwrite,wb_halt;
    logic [15:0] next_id;
    logic [4:0] id_rs1,id_rs2,id_rd;
    logic [31:0] id_imm,id_a,id_b;
    logic [3:0] id_alu,id_cause;
    logic id_use1,id_use2,id_regwrite,id_load,id_store,id_imm_sel,id_lui,id_auipc,id_jal,id_jalr,id_branch,id_halt;
    logic [31:0] operand_a,operand_b,alu_b,alu_result,branch_target,load_result,shifted_load;
    logic branch_taken,mem_wait,mem_fault,dependency_stall,redirect,ex_fault,forward_a,forward_b;
    logic [3:0] effective_cause;
    localparam ADD=0,SUB=1,SLL=2,SLT=3,SLTU=4,XOR_OP=5,SRL=6,SRA=7,OR_OP=8,AND_OP=9;
    assign imem_addr=pc;
    assign id_rs1=id_insn[19:15];assign id_rs2=id_insn[24:20];assign id_rd=id_insn[11:7];
    always @*begin
        id_use1=0;id_use2=0;id_regwrite=0;id_load=0;id_store=0;id_imm_sel=0;
        id_lui=0;id_auipc=0;id_jal=0;id_jalr=0;id_branch=0;id_halt=0;
        id_cause=0;id_alu=ADD;id_imm={{20{id_insn[31]}},id_insn[31:20]};
        case(id_insn[6:0])
            7'h37:begin id_lui=1;id_regwrite=1;id_imm={id_insn[31:12],12'b0};end
            7'h17:begin id_auipc=1;id_regwrite=1;id_imm={id_insn[31:12],12'b0};end
            7'h6f:begin id_jal=1;id_regwrite=1;id_imm={{11{id_insn[31]}},id_insn[31],id_insn[19:12],id_insn[20],id_insn[30:21],1'b0};end
            7'h67:begin id_jalr=1;id_regwrite=1;id_use1=1;if(id_insn[14:12]!=0)id_cause=2;end
            7'h63:begin
                id_branch=1;id_use1=1;id_use2=1;id_imm={{19{id_insn[31]}},id_insn[31],id_insn[7],id_insn[30:25],id_insn[11:8],1'b0};
                if(id_insn[14:12]==2||id_insn[14:12]==3)id_cause=2;
            end
            7'h03:begin
                id_load=1;id_use1=1;id_regwrite=1;id_imm_sel=1;
                if(id_insn[14:12]==3||id_insn[14:12]>=6)id_cause=2;
            end
            7'h23:begin
                id_store=1;id_use1=1;id_use2=1;id_imm_sel=1;id_imm={{20{id_insn[31]}},id_insn[31:25],id_insn[11:7]};
                if(id_insn[14:12]>2)id_cause=2;
            end
            7'h13,7'h33:begin
                id_use1=1;id_use2=id_insn[6:0]==7'h33;id_regwrite=1;id_imm_sel=!id_use2;
                case(id_insn[14:12])
                    0:id_alu=(id_use2&&id_insn[30])?SUB:ADD;
                    1:id_alu=SLL;2:id_alu=SLT;3:id_alu=SLTU;4:id_alu=XOR_OP;
                    5:id_alu=id_insn[30]?SRA:SRL;6:id_alu=OR_OP;7:id_alu=AND_OP;
                endcase
                if(id_use2)begin
                    if(id_insn[31:25]!=0&&!(id_insn[31:25]==7'h20&&(id_insn[14:12]==0||id_insn[14:12]==5)))id_cause=2;
                end else if(id_insn[14:12]==1&&id_insn[31:25]!=0)id_cause=2;
                else if(id_insn[14:12]==5&&id_insn[31:25]!=0&&id_insn[31:25]!=7'h20)id_cause=2;
            end
            7'h0f:begin if(id_insn[14:12]!=0)id_cause=2;end // FENCE: all data requests already ordered
            7'h73:begin id_halt=1;if(id_insn!=32'h00100073)id_cause=2;end
            default:id_cause=2;
        endcase
        if(id_cause!=0)begin id_halt=1;id_regwrite=0;id_load=0;id_store=0;end
        id_a=id_rs1==0?0:regs[id_rs1];id_b=id_rs2==0?0:regs[id_rs2];
        // Register-file write-first semantics, independent of simulator scheduling.
        if(wb_v&&wb_regwrite&&wb_rd!=0)begin
            if(id_rs1==wb_rd)id_a=wb_result;
            if(id_rs2==wb_rd)id_b=wb_result;
        end
    end
    always @*begin
        operand_a=ex_a;operand_b=ex_b;forward_a=0;forward_b=0;
        if(FORWARDING)begin
            if(wb_v&&wb_regwrite&&wb_rd!=0)begin
                if(ex_use1&&ex_rs1==wb_rd)begin operand_a=wb_result;forward_a=1;end
                if(ex_use2&&ex_rs2==wb_rd)begin operand_b=wb_result;forward_b=1;end
            end
            if(mem_v&&mem_regwrite&&!mem_load&&mem_rd!=0)begin
                if(ex_use1&&ex_rs1==mem_rd)begin operand_a=mem_result;forward_a=1;end
                if(ex_use2&&ex_rs2==mem_rd)begin operand_b=mem_result;forward_b=1;end
            end
        end
        alu_b=ex_imm_sel?ex_imm:operand_b;
        case(ex_alu)
            ADD:alu_result=operand_a+alu_b;SUB:alu_result=operand_a-alu_b;
            SLL:alu_result=operand_a<<alu_b[4:0];SLT:alu_result={31'b0,$signed(operand_a)<$signed(alu_b)};
            SLTU:alu_result={31'b0,operand_a<alu_b};XOR_OP:alu_result=operand_a^alu_b;
            SRL:alu_result=operand_a>>alu_b[4:0];SRA:alu_result=$signed(operand_a)>>>alu_b[4:0];
            OR_OP:alu_result=operand_a|alu_b;AND_OP:alu_result=operand_a&alu_b;default:alu_result=0;
        endcase
        if(ex_lui)alu_result=ex_imm;
        if(ex_auipc)alu_result=ex_pc+ex_imm;
        if(ex_jal||ex_jalr)alu_result=ex_pc+4;
        branch_taken=ex_jal||ex_jalr;
        if(ex_branch)case(ex_f3)
            0:branch_taken=operand_a==operand_b;1:branch_taken=operand_a!=operand_b;
            4:branch_taken=$signed(operand_a)<$signed(operand_b);5:branch_taken=$signed(operand_a)>=$signed(operand_b);
            6:branch_taken=operand_a<operand_b;7:branch_taken=operand_a>=operand_b;default:branch_taken=0;
        endcase
        branch_target=ex_jalr?((operand_a+ex_imm)&32'hfffffffe):(ex_pc+ex_imm);
        effective_cause=ex_cause;
        if((ex_load||ex_store)&&((ex_f3[1:0]==2&&alu_result[1:0]!=0)||(ex_f3[1:0]==1&&alu_result[0])))effective_cause=4;
        if(branch_taken&&branch_target[1:0]!=0)effective_cause=0==ex_cause?1:ex_cause;
        ex_fault=ex_halt||effective_cause!=0;
        dependency_stall=0;
        if(id_v)begin
            if(ex_v&&ex_regwrite&&ex_rd!=0&&(!FORWARDING||ex_load)&&((id_use1&&id_rs1==ex_rd)||(id_use2&&id_rs2==ex_rd)))dependency_stall=1;
            if(!FORWARDING&&mem_v&&mem_regwrite&&mem_rd!=0&&((id_use1&&id_rs1==mem_rd)||(id_use2&&id_rs2==mem_rd)))dependency_stall=1;
        end
        shifted_load=drsp_data>>(mem_result[1:0]*8);
        case(mem_f3)
            0:load_result={{24{shifted_load[7]}},shifted_load[7:0]};
            1:load_result={{16{shifted_load[15]}},shifted_load[15:0]};
            4:load_result={24'b0,shifted_load[7:0]};5:load_result={16'b0,shifted_load[15:0]};
            default:load_result=drsp_data;
        endcase
    end
    assign dreq_valid=mem_v&&(mem_load||mem_write)&&!mem_sent&&!halted;
    assign dreq_addr={mem_result[31:2],2'b0};assign dreq_we=mem_write;
    assign dreq_data=mem_store<<(mem_result[1:0]*8);
    assign dreq_be=(mem_f3==0?4'b0001:mem_f3==1?4'b0011:4'b1111)<<mem_result[1:0];
    assign dreq_id=next_id;
    assign drsp_ready=mem_v&&(mem_load||mem_write)&&mem_sent&&!halted;
    assign mem_wait=mem_v&&(mem_load||mem_write)&&!(mem_sent&&drsp_valid);
    assign mem_fault=mem_v&&(mem_load||mem_write)&&mem_sent&&drsp_valid&&drsp_error;
    assign redirect=ex_v&&branch_taken&&!mem_wait&&!mem_fault&&!ex_fault;
    assign commit_valid=wb_v&&!wb_halt&&!halted;
    assign commit_pc=wb_pc;assign commit_instruction=wb_insn;
    assign commit_we=wb_regwrite&&wb_rd!=0;assign commit_rd=wb_rd;assign commit_data=wb_result;
    assign stage_valid={!halted&&wb_v,!halted&&mem_v,!halted&&ex_v,!halted&&id_v,!halted&&!fetch_stopped};
    assign stage_pc={wb_pc,mem_pc,ex_pc,id_pc,pc};
    always @(posedge clk or negedge rst_n)begin
        if(!rst_n)begin
            pc<=0;id_v<=0;ex_v<=0;mem_v<=0;wb_v<=0;fetch_stopped<=0;halted<=0;halt_cause<=0;
            id_pc<=0;id_insn<=0;ex_pc<=0;ex_insn<=0;mem_pc<=0;mem_insn<=0;wb_pc<=0;wb_insn<=0;
            ex_rs1<=0;ex_rs2<=0;ex_rd<=0;mem_rd<=0;wb_rd<=0;ex_a<=0;ex_b<=0;ex_imm<=0;ex_alu<=0;
            ex_use1<=0;ex_use2<=0;ex_regwrite<=0;ex_load<=0;ex_store<=0;ex_imm_sel<=0;ex_lui<=0;ex_auipc<=0;ex_jal<=0;ex_jalr<=0;ex_branch<=0;ex_halt<=0;ex_cause<=0;ex_f3<=0;
            mem_result<=0;mem_store<=0;mem_f3<=0;mem_regwrite<=0;mem_load<=0;mem_write<=0;mem_halt<=0;mem_cause<=0;mem_sent<=0;
            wb_result<=0;wb_regwrite<=0;wb_halt<=0;wb_cause<=0;next_id<=0;
            cycles<=0;retired<=0;load_use_stalls<=0;memory_stalls<=0;flushes<=0;forwarded<=0;
            for(integer i=0;i<32;i=i+1)regs[i]<=0;
        end else if(!halted)begin
            cycles<=cycles+1;regs[0]<=0;wb_v<=0;
            if(wb_v)begin
                if(wb_halt)begin halted<=1;halt_cause<=wb_cause;end
                else begin
                    retired<=retired+1;
                    if(wb_regwrite&&wb_rd!=0)regs[wb_rd]<=wb_result;
                end
            end
            if(dreq_valid&&dreq_ready)mem_sent<=1;
            if(mem_wait)begin
                memory_stalls<=memory_stalls+1;
                // Preserve a value committed while EX is held by a cache miss.
                if(wb_v&&wb_regwrite&&wb_rd!=0)begin
                    if(ex_use1&&ex_rs1==wb_rd)ex_a<=wb_result;
                    if(ex_use2&&ex_rs2==wb_rd)ex_b<=wb_result;
                end
            end else begin
                wb_v<=mem_v;wb_pc<=mem_pc;wb_insn<=mem_insn;wb_rd<=mem_rd;
                wb_result<=mem_load?load_result:mem_result;wb_regwrite<=mem_regwrite;
                wb_halt<=mem_halt||(mem_v&&(mem_load||mem_write)&&drsp_error);
                wb_cause<=mem_v&&(mem_load||mem_write)&&drsp_error?4:mem_cause;
                if(mem_v&&(mem_load||mem_write))next_id<=next_id+1;
                mem_sent<=0;
                mem_v<=ex_v;mem_pc<=ex_pc;mem_insn<=ex_insn;mem_rd<=ex_rd;mem_result<=alu_result;mem_store<=operand_b;mem_f3<=ex_f3;
                mem_regwrite<=ex_regwrite&&!ex_fault;mem_load<=ex_load&&!ex_fault;mem_write<=ex_store&&!ex_fault;
                mem_halt<=ex_fault;mem_cause<=effective_cause;
                if(ex_v&&(forward_a||forward_b))forwarded<=forwarded+1;
                if(mem_fault)begin
                    mem_v<=0;id_v<=0;ex_v<=0;fetch_stopped<=1;
                end else if(redirect||(ex_v&&ex_fault))begin
                    id_v<=0;ex_v<=0;
                    if(redirect)begin pc<=branch_target;flushes<=flushes+1;end
                    else fetch_stopped<=1;
                end else if(dependency_stall)begin ex_v<=0;load_use_stalls<=load_use_stalls+1;end
                else begin
                    ex_v<=id_v;ex_pc<=id_pc;ex_insn<=id_insn;ex_rs1<=id_rs1;ex_rs2<=id_rs2;ex_rd<=id_rd;
                    ex_a<=id_a;ex_b<=id_b;ex_imm<=id_imm;ex_alu<=id_alu;ex_f3<=id_insn[14:12];
                    ex_use1<=id_use1;ex_use2<=id_use2;ex_regwrite<=id_regwrite;ex_load<=id_load;ex_store<=id_store;ex_imm_sel<=id_imm_sel;
                    ex_lui<=id_lui;ex_auipc<=id_auipc;ex_jal<=id_jal;ex_jalr<=id_jalr;ex_branch<=id_branch;ex_halt<=id_halt;ex_cause<=id_cause;
                    id_v<=!fetch_stopped;id_pc<=pc;id_insn<=imem_data;
                    if(!fetch_stopped)pc<=pc+4;
                end
            end
        end
    end
endmodule
