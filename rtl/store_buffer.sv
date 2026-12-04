// store_buffer.sv
// Giữ các store chưa ghi xuống mảng. Load khớp địa chỉ được forward ngay.
// RTL mức từ, chưa có byte-enable; bản đầy đủ phải so khớp và ghép theo byte
// (xem Phần 3.2.3) và có đường squash khi exception.

module store_buffer #(
    parameter E      = 4,
    parameter ADDR_W = 32,
    parameter DATA_W = 32
) (
    input  logic                clk,
    input  logic                rst_n,

    // store vào buffer
    input  logic                push,
    output logic                full,
    input  logic [ADDR_W-1:0]   push_addr,
    input  logic [DATA_W-1:0]   push_data,

    // load tra buffer
    input  logic                lookup,
    input  logic [ADDR_W-1:0]   lookup_addr,
    output logic                fwd_valid,
    output logic [DATA_W-1:0]   fwd_data,

    // commit: entry già nhất được ghi xuống mảng
    input  logic                commit,
    output logic                commit_valid,
    output logic [ADDR_W-1:0]   commit_addr,
    output logic [DATA_W-1:0]   commit_data,

    // hủy toàn bộ khi exception
    input  logic                squash
);
    localparam PTR_W = (E > 1) ? $clog2(E) : 1;

    logic [ADDR_W-1:0] addr_q [0:E-1];
    logic [DATA_W-1:0] data_q [0:E-1];
    logic [E-1:0]      valid_q;
    logic [PTR_W-1:0]  head_q, tail_q;

    assign full         = &valid_q;
    assign commit_valid = valid_q[head_q];
    assign commit_addr  = addr_q[head_q];
    assign commit_data  = data_q[head_q];

    // forward: chọn entry trẻ nhất khớp địa chỉ
    always_comb begin
        fwd_valid = 1'b0;
        fwd_data  = '0;
        for (int i = 0; i < E; i++) begin
            if (valid_q[i] && addr_q[i] == lookup_addr) begin
                fwd_valid = lookup;
                fwd_data  = data_q[i];
            end
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            valid_q <= '0;
            head_q  <= '0;
            tail_q  <= '0;
        end else if (squash) begin
            valid_q <= '0;
            head_q  <= '0;
            tail_q  <= '0;
        end else begin
            if (commit && commit_valid) begin
                valid_q[head_q] <= 1'b0;
                head_q <= head_q + 1'b1;
            end
            if (push && (!full || (commit && commit_valid))) begin
                addr_q[tail_q]  <= push_addr;
                data_q[tail_q]  <= push_data;
                valid_q[tail_q] <= 1'b1;
                tail_q <= tail_q + 1'b1;
            end
        end
    end
endmodule
