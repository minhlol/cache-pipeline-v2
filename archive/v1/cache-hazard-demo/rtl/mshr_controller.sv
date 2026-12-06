// mshr_controller.sv
// N entry, mỗi entry giữ một line đang miss và số request đang chờ line đó.
// Cấp phát và giải phóng có thể xảy ra cùng chu kỳ: giải phóng trước, cấp phát sau.

module mshr_controller #(
    parameter N      = 4,
    parameter ADDR_W = 32,
    // Số beat của một line. Mỗi beat là một word, nên entry chỉ được giải phóng
    // ở beat cuối; giải phóng sớm thì response phát ra khi line còn đang về dở.
    parameter LINE_WORDS = 4,
    // Số waiter của một entry KHÔNG bị chặn bởi số entry MSHR: một line có thể
    // nhận hàng trăm request merge trong lúc chờ bộ nhớ. Bản trước khai báo bộ
    // đếm rộng IDX_W+1 (3 bit với N=4) nên bão hoà ở 7: trace sequential (16
    // request mỗi line) mất đúng 16 x (16 - 7) = 144 response. 8 bit là đủ cho
    // mọi độ trễ bộ nhớ thực tế ở một request/chu kỳ; bộ đếm bão hoà chứ không
    // tràn, và giới hạn đó được ghi ở mục 7.10 của báo cáo.
    parameter WAIT_W = 8
) (
    input  logic                clk,
    input  logic                rst_n,

    // tra cứu + cấp phát (từ đường miss của pipeline)
    input  logic                lookup_valid,
    input  logic [ADDR_W-1:0]   lookup_line,
    output logic                lookup_hit,      // secondary miss: ghép vào entry có sẵn
    output logic              lookup_full,
    output logic              full_o,        // hết entry trống, tính từ thanh ghi
     // không có entry, không ghép được
    output logic [$clog2(N)-1:0] lookup_idx,

    // refill hoàn tất: giải phóng entry, trả về số waiter
    input  logic                refill_valid,
    input  logic [ADDR_W-1:0]   refill_line,
    output logic [$clog2(N)-1:0] refill_idx,
    output logic                refill_hit,
    output logic                refill_last,
    output logic [WAIT_W-1:0]   refill_waiters,

    // store đã miss: giữ lại để áp vào mảng sau khi line về (write-allocate).
    // Không có đường này thì store vào line chưa có bị mất hoàn toàn -- đo được
    // ở kịch bản G của demo.
    input  logic                alloc_is_store,
    input  logic [ADDR_W-1:0]   alloc_addr,
    input  logic [31:0]         alloc_data,
    input  logic [3:0]          alloc_be,
    output logic                post_valid,
    output logic [ADDR_W-1:0]   post_addr,
    output logic [31:0]         post_data,
    output logic [3:0]          post_be,

    // trạng thái cho testbench
    output logic [N-1:0]        valid_o,
    output logic [N-1:0][ADDR_W-1:0] line_o
);
    localparam IDX_W = (N > 1) ? $clog2(N) : 1;

    // Số waiter của một entry KHÔNG bị chặn bởi số entry MSHR: một line có thể
    // nhận hàng trăm request merge trong lúc chờ bộ nhớ. Bản trước khai báo bộ
    // đếm rộng IDX_W+1 (3 bit với N=4) nên bão hoà ở 7: trace sequential (16
    // request mỗi line) mất đúng 16 x (16 - 7) = 144 response. 8 bit là đủ cho
    // mọi độ trễ bộ nhớ thực tế ở một request/chu kỳ; bộ đếm bão hoà chứ không
    // tràn, và giới hạn đó được ghi ở mục 7.10 của báo cáo.


    logic [N-1:0]            valid_q;
    logic [N-1:0][ADDR_W-1:0] line_q;
    logic [N-1:0][WAIT_W-1:0] waiters_q;
    logic [N-1:0][7:0]       beats_q;    // số beat còn lại của line đang về
    logic [N-1:0]            pst_v;      // entry có store chờ áp
    logic [N-1:0][ADDR_W-1:0] pst_a;
    logic [N-1:0][31:0]      pst_d;
    logic [N-1:0][3:0]       pst_b;

    logic         free_any;
    logic [IDX_W-1:0] free_idx;
    logic         match_any;
    logic         can_alloc;
    logic [IDX_W-1:0] match_idx;

    always_comb begin
        match_any = 1'b0;
        match_idx = '0;
        free_any  = 1'b0;
        free_idx  = '0;
        for (int i = N - 1; i >= 0; i--) begin
            if (valid_q[i] && line_q[i] == lookup_line) begin
                match_any = 1'b1;
                match_idx = IDX_W'(i);
            end
            if (!valid_q[i]) begin
                free_any = 1'b1;
                free_idx = IDX_W'(i);
            end
        end
    end

    // Một entry được cấp phát khi có slot trống, HOẶC khi đúng chu kỳ này một
    // refill giải phóng slot. Cả hai đường đều phải dùng cùng một điều kiện:
    // bản trước cho phép ghi entry theo đường thứ hai nhưng `alloc` (nuôi
    // mem_req_valid) chỉ tính đường thứ nhất, nên có trường hợp entry được tạo
    // mà không có request bộ nhớ nào được phát -- request đó chờ mãi.
    // Chỗ trống chỉ thật sự mở ra ở BEAT CUỐI. Trước đây điều kiện này chỉ cần
    // `refill_valid && refill_hit`, đúng khi một refill là một beat; với burst
    // thì nó cho phép cấp phát đè lên entry đang nhận dở line -- kịch bản E mất
    // 2/6 response ngay khi thử.
    assign can_alloc   = lookup_valid && !match_any &&
                         (free_any || (refill_valid && refill_hit && refill_last));
    // Dùng cho backpressure: KHÔNG được phụ thuộc lookup_valid, nếu không sẽ
    // thành vòng lặp tổ hợp (miss_valid -> lookup_full -> miss_ready ->
    // s2_ready -> miss_valid). Đây là lý do có hai tín hiệu "đầy" khác nhau.
    assign full_o      = !free_any;
    assign lookup_hit  = lookup_valid && match_any;
    assign lookup_full = lookup_valid && !match_any && !can_alloc;
    assign lookup_idx  = match_any ? match_idx : (free_any ? free_idx : refill_idx);

    // refill tra song song mọi entry
    always_comb begin
        refill_hit = 1'b0;
        refill_last = 1'b0;
        refill_idx = '0;
        refill_waiters = '0;
        for (int i = 0; i < N; i++) begin
            if (valid_q[i] && line_q[i] == refill_line) begin
                refill_hit  = refill_valid;
                refill_last = (beats_q[i] <= 8'd1);
                refill_idx  = IDX_W'(i);
                // Cộng cả request merge ĐÚNG chu kỳ refill: entry bị giải
                // phóng ngay sau đó nên nếu không đếm ở đây, request đó không
                // bao giờ nhận response (mất response, không phải chỉ chậm).
                refill_waiters = waiters_q[i]
                               + ((lookup_hit && (match_idx == IDX_W'(i)) && waiters_q[i] != '1) ? 1'b1 : 0);
            end
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            valid_q   <= '0;
            line_q    <= '0;
            waiters_q <= '0;
            beats_q   <= '0;
        end else begin
            // giải phóng trước -- chỉ khi beat cuối của line đã về
            if (refill_valid && refill_hit) begin
                if (beats_q[refill_idx] <= 8'd1)
                    valid_q[refill_idx] <= 1'b0;
                else
                    beats_q[refill_idx] <= beats_q[refill_idx] - 8'd1;
            end

            // cấp phát sau, kể cả khi vừa giải phóng cùng chu kỳ
            if (can_alloc) begin
                logic [IDX_W-1:0] target;
                target = free_any ? free_idx : refill_idx;
                valid_q[target]   <= 1'b1;
                line_q[target]    <= lookup_line;
                waiters_q[target] <= 1'b1;
                beats_q[target]   <= 8'(LINE_WORDS);
                pst_v[target]     <= alloc_is_store;
                pst_a[target]     <= alloc_addr;
                pst_d[target]     <= alloc_data;
                pst_b[target]     <= alloc_is_store ? alloc_be : 4'h0;
            end else if (lookup_valid && match_any) begin
                // Bão hoà ở WAIT_W bit, không phải ở IDX_W+1: đây chính là chỗ
                // chặn số waiter ở 7 và làm mất 144 response của trace sequential.
                if (waiters_q[match_idx] != {WAIT_W{1'b1}})
                    waiters_q[match_idx] <= waiters_q[match_idx] + 1'b1;
            end
        end
    end

    // một xung ở beat cuối để cache_top ghi store vào mảng ở chu kỳ sau, lúc
    // tag đã hợp lệ
    assign post_valid = refill_valid && refill_hit && refill_last && pst_v[refill_idx];
    assign post_addr  = pst_a[refill_idx];
    assign post_data  = pst_d[refill_idx];
    assign post_be    = pst_b[refill_idx];

    assign valid_o = valid_q;
    assign line_o  = line_q;
endmodule
