module load_use_interlock (
    input  logic       id_valid,
    input  logic       id_uses_rs1,
    input  logic       id_uses_rs2,
    input  logic [4:0] id_rs1,
    input  logic [4:0] id_rs2,
    input  logic       ex_valid,
    input  logic       ex_is_load,
    input  logic       ex_reg_write,
    input  logic [4:0] ex_rd,
    output logic       stall_if_id,
    output logic       bubble_id_ex
);
    always_comb begin
        stall_if_id = id_valid
                   && ex_valid
                   && ex_is_load
                   && ex_reg_write
                   && (ex_rd != 5'd0)
                   && ((id_uses_rs1 && (id_rs1 == ex_rd))
                    || (id_uses_rs2 && (id_rs2 == ex_rd)));
        bubble_id_ex = stall_if_id;
    end
endmodule
