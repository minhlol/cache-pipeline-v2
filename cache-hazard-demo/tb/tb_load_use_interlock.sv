`timescale 1ns/1ps

module tb_load_use_interlock;
    logic       id_valid;
    logic       id_uses_rs1;
    logic       id_uses_rs2;
    logic [4:0] id_rs1;
    logic [4:0] id_rs2;
    logic       ex_valid;
    logic       ex_is_load;
    logic       ex_reg_write;
    logic [4:0] ex_rd;
    logic       stall_if_id;
    logic       bubble_id_ex;

    load_use_interlock dut (
        .id_valid(id_valid),
        .id_uses_rs1(id_uses_rs1),
        .id_uses_rs2(id_uses_rs2),
        .id_rs1(id_rs1),
        .id_rs2(id_rs2),
        .ex_valid(ex_valid),
        .ex_is_load(ex_is_load),
        .ex_reg_write(ex_reg_write),
        .ex_rd(ex_rd),
        .stall_if_id(stall_if_id),
        .bubble_id_ex(bubble_id_ex)
    );

    task automatic expect_hazard(input string name, input logic expected);
        #1;
        if (stall_if_id !== expected || bubble_id_ex !== expected)
            $fatal(1, "%s: stall=%b bubble=%b expected=%b",
                   name, stall_if_id, bubble_id_ex, expected);
        $display("PASS: %s", name);
    endtask

    initial begin
        id_valid = 1'b1;
        id_uses_rs1 = 1'b1;
        id_uses_rs2 = 1'b1;
        id_rs1 = 5'd1;
        id_rs2 = 5'd2;
        ex_valid = 1'b1;
        ex_is_load = 1'b1;
        ex_reg_write = 1'b1;
        ex_rd = 5'd3;
        expect_hazard("independent instruction", 1'b0);

        id_rs1 = 5'd3;
        expect_hazard("load dependency on rs1 stalls and inserts bubble", 1'b1);

        id_rs1 = 5'd1;
        id_rs2 = 5'd3;
        expect_hazard("load dependency on rs2 stalls and inserts bubble", 1'b1);

        ex_rd = 5'd0;
        expect_hazard("writes to x0 do not create a dependency", 1'b0);

        ex_rd = 5'd3;
        ex_is_load = 1'b0;
        expect_hazard("non-load producer does not trigger load-use interlock", 1'b0);

        ex_is_load = 1'b1;
        id_uses_rs2 = 1'b0;
        expect_hazard("unused rs2 field does not create a false dependency", 1'b0);

        id_uses_rs1 = 1'b0;
        id_uses_rs2 = 1'b1;
        id_rs2 = 5'd1;
        expect_hazard("unused rs1 field does not create a false dependency", 1'b0);

        id_uses_rs1 = 1'b1;
        id_uses_rs2 = 1'b1;
        id_valid = 1'b0;
        expect_hazard("invalid ID slot does not stall", 1'b0);

        id_valid = 1'b1;
        id_uses_rs2 = 1'b0;
        id_rs1 = 5'd3;
        ex_reg_write = 1'b0;
        expect_hazard("producer without register write does not stall", 1'b0);

        ex_reg_write = 1'b1;
        ex_valid = 1'b0;
        expect_hazard("invalid EX slot does not stall", 1'b0);

        $display("PASS: all load-use interlock cases");
        $finish;
    end
endmodule
