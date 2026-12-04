// replay_queue.sv
// FIFO các request đã nhận nhưng chưa vào được mảng (bank bận hoặc MSHR đầy).
// Có backpressure: full báo cho đường vào biết để giữ request lại, không mất request.

module replay_queue #(
    parameter DEPTH  = 4,
    parameter ADDR_W = 32,
    parameter DATA_W = 32
) (
    input  logic                clk,
    input  logic                rst_n,

    // vào
    input  logic                push,
    output logic                full,
    input  logic [ADDR_W-1:0]   push_addr,
    input  logic                push_we,
    input  logic [DATA_W-1:0]   push_wdata,

    // ra
    output logic                head_valid,
    input  logic                pop,
    output logic [ADDR_W-1:0]   head_addr,
    output logic                head_we,
    output logic [DATA_W-1:0]   head_wdata,
    output logic                empty,
    // quan sát (dùng cho testbench)
    output logic [$clog2(DEPTH):0] count_o,
    output logic                push_o,
    output logic                pop_o
);
    localparam PTR_W = (DEPTH > 1) ? $clog2(DEPTH) : 1;

    logic [ADDR_W-1:0] q_addr [0:DEPTH-1];
    logic [DATA_W-1:0] q_data [0:DEPTH-1];
    logic [DEPTH-1:0]  q_we;
    logic [PTR_W-1:0]  head_q, tail_q;
    logic [PTR_W:0]    count_q;

    assign empty     = (count_q == 0);
    assign full      = (count_q == DEPTH[PTR_W:0]);
    assign head_valid = !empty;
    assign head_addr  = q_addr[head_q];
    assign head_we    = q_we[head_q];
    assign head_wdata = q_data[head_q];
    assign count_o    = count_q;

    // Khai báo trước chỗ dùng: Icarus đòi vậy. Hai tín hiệu này là kết quả của phép
    // so sánh bên dưới, nhưng cổng push_o/pop_o ở trên đã tham chiếu tới chúng.
    logic do_pop, do_push;

    assign push_o     = do_push;
    assign pop_o      = do_pop;

    // pop và push phải được tính vào count trong CÙNG một biểu thức. Bản trước
    // dùng hai if tuần tự: hàng đợi có 1 entry, pop và push cùng chu kỳ thì
    // count-- rồi nhánh push thấy "đã pop" nên không ++, kết quả count = 0 dù
    // entry mới đã ghi vào mảng -- request đó biến mất, và đó chính là lỗi
    // "6 miss, 5 response" ở kịch bản stress.
    assign do_pop  = pop && !empty;
    assign do_push = push && (!full || do_pop);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            head_q  <= '0;
            tail_q  <= '0;
            count_q <= '0;
        end else begin
            if (do_pop) begin
                head_q <= head_q + 1'b1;
            end
            if (do_push) begin
                q_addr[tail_q] <= push_addr;
                q_data[tail_q] <= push_wdata;
                q_we[tail_q]   <= push_we;
                tail_q         <= tail_q + 1'b1;
            end
            count_q <= count_q + (do_push ? 1'b1 : 1'b0) - (do_pop ? 1'b1 : 1'b0);
        end
    end
endmodule
