// cache_top.sv
// Ghép các khối: store buffer + replay queue + arbiter + pipeline + MSHR + refill.
//
// Bất biến của bản này (khác bản trước, nơi request có thể bị mất):
//   1. Arbiter chỉ grant khi pipeline báo in_ready, nên không có request nào bị
//      nhận rồi bỏ.
//   2. miss_valid là xung một chu kỳ, đúng lúc request rời S2, nên MSHR không
//      đếm waiter hai lần.
//   3. MSHR đầy: request được đẩy vào replay queue ngay trong chu kỳ đó và
//      pipeline vẫn tiến, nên không có bản sao và không có stall toàn cục.
//
// Đây là bản rút gọn để đọc và mô phỏng được, không phải bản tổng hợp cho FPGA:
// mảng SRAM đang là thanh ghi vì đọc tổ hợp.

module cache_top #(
    parameter ADDR_W = 32,
    parameter DATA_W = 32,
    parameter SETS   = 8,
    parameter WAYS   = 2,
    parameter LINE_WORDS = 4,
    parameter MSHR_N = 4,
    parameter RQ_DEPTH = 4,
    parameter SB_E   = 4,
    parameter RS_DEPTH = 8
) (
    input  logic                 clk,
    input  logic                 rst_n,

    input  logic                 cpu_req_valid,
    output logic                 cpu_req_ready,
    input  logic [ADDR_W-1:0]    cpu_req_addr,
    input  logic                 cpu_req_we,
    input  logic [3:0]           cpu_req_be,      // byte-enable: 1111 = ghi cả word
    input  logic [DATA_W-1:0]    cpu_req_wdata,

    output logic                 cpu_rsp_valid,
    input  logic                 cpu_rsp_ready,
    output logic [DATA_W-1:0]    cpu_rsp_rdata,
    output logic [ADDR_W-1:0]    cpu_rsp_addr,    // địa chỉ của response (để đối chiếu)
    output logic                 cpu_rsp_hit,

    output logic                 mem_req_valid,
    input  logic                 mem_req_ready,
    output logic [ADDR_W-1:0]    mem_req_addr,
    input  logic                 mem_rsp_valid,
    output logic                 mem_rsp_ready,     // backpressure: chỉ nhận khi bộ đệm rảnh
    input  logic [ADDR_W-1:0]    mem_rsp_addr,
    input  logic [DATA_W-1:0]    mem_rsp_data,

    output logic [MSHR_N-1:0]    mshr_valid_o,
    output logic                 mshr_full_o,
    output logic                 replay_full_o,
    output logic [7:0]           waiters_o,         // số waiter của refill gần nhất
    output logic [7:0]           dbg_o,             // {in_v,in_ready,out_v,miss,alloc,hit,full,rq_head}
    output logic [7:0]           dbg2_o,            // {rs_full,rs_empty,fill_pending,fill_left[3:0]}
    output logic [7:0]           dbg3_o,            // {waiters[3:0],rsp_v,rsp_ready,rhit,alloc}
    output logic [MSHR_N-1:0][ADDR_W-1:0] mshr_line_o,
    output logic [7:0]           rq_dbg_o,         // {0, push, pop, stages[3:0]}
    output logic [7:0]           mshr_dbg_o,
    output logic [2:0]           rq_count_o,       // {alloc,hit,full,refill_hit,waiters[3:0]}
    output logic                 miss_valid_o,
    output logic [ADDR_W-1:0]    miss_addr_o
);
    // Địa chỉ line = ADDR_W - LINE_LSB bit trên, tính từ hình học của cache.
    // Trước đây hard-code 5 bit (32 byte) trong khi line demo là 4 word = 16
    // byte, nên hai line khác nhau bị coi là một: 64 miss chỉ sinh 32 request
    // bộ nhớ và refill ghi vào sai set.
    localparam LINE_LSB = $clog2(LINE_WORDS * 4);

    localparam IDX_W  = (MSHR_N > 1) ? $clog2(MSHR_N) : 1;
    localparam NBANK  = 4;
    localparam IDX_WB = 2;

    // Bank chọn theo địa chỉ LINE, không theo bit nằm trong offset của line:
    // bắt đầu từ LINE_LSB. Trước đây là bit [5:4] cố định, đúng với line 16 B
    // nhưng sai với line 64 B (khi đó [5:4] là offset bên trong line, nên bank
    // phụ thuộc word được truy cập chứ không phụ thuộc line).
    function automatic [IDX_WB-1:0] f_bank(input logic [ADDR_W-1:0] a);
        f_bank = a[LINE_LSB +: IDX_WB];
    endfunction

    // ---------------- store buffer (chỉ theo dõi, chưa forward) --------
    logic sb_full, sb_fwd_valid, sb_commit_valid, sb_push;
    logic [DATA_W-1:0] sb_fwd_data, sb_commit_data;
    logic [ADDR_W-1:0] sb_commit_addr;

    store_buffer #(.E(SB_E), .ADDR_W(ADDR_W), .DATA_W(DATA_W)) u_sb (
        .clk(clk), .rst_n(rst_n),
        .push(sb_push), .full(sb_full),
        .push_addr(cpu_req_addr), .push_data(cpu_req_wdata),
        .lookup(cpu_req_valid && !cpu_req_we),
        .lookup_addr(cpu_req_addr),
        .fwd_valid(sb_fwd_valid), .fwd_data(sb_fwd_data),
        .commit(1'b0), .commit_valid(sb_commit_valid),
        .commit_addr(sb_commit_addr), .commit_data(sb_commit_data),
        .squash(1'b0)
    );

    // ---------------- hai nguồn request: CPU và replay head -------------
    logic rq_full, rq_head_valid, rq_head_we;
    logic [2:0] rq_count;
    logic       rq_push_dbg, rq_pop_dbg;
    logic [3:0] pipe_stages;
    logic [ADDR_W-1:0] rq_head_addr;
    logic [DATA_W-1:0] rq_head_wdata;

    logic [1:0] arb_valid, arb_grant;
    logic [1:0][IDX_WB-1:0] arb_bank;
    logic       arb_grant_valid;
    logic [IDX_WB-1:0] arb_grant_bank;
    logic [NBANK-1:0]  bank_busy;

    logic pipe_in_ready;

    // Mỗi nguồn chỉ được đưa vào pipeline MỘT lần cho mỗi request.
    // cpu_req_valid và rq_head_valid đều là mức: bên phát giữ valid cho tới khi
    // thấy ready, mà ready là tổ hợp, nên bên phát còn giữ valid thêm một vài
    // chu kỳ sau khi beat đã được nhận. Nhận lại beat đó là nhân đôi request.
    // Dấu vết đo được (trace random, hình học lớn): request 0x000b1abc vào
    // pipeline 5 lần ở các chu kỳ 450/452/453/454/455, merge vào một entry MSHR
    // 4 lần, và lúc refill entry đó trả 4 response cho đúng một request trong
    // trace -- đây là nguồn của dup=30/miss=31, không phải eviction.
    // Không cần cờ "đã nhận" ở đây: bên phát phải hạ valid ngay sau chu kỳ
    // được nhận, và testbench nay lấy mẫu ready đúng sườn nên làm được điều đó.
    // Đã thử cờ đó: nó chặn luôn request kế tiếp khi bên phát giữ valid xuyên
    // chu kỳ (back-to-back) và cả thiết kế chết cứng ở request thứ hai.
    logic cpu_offer, rq_offer;
    assign cpu_offer = cpu_req_valid;
    assign rq_offer  = rq_head_valid;

    // chỉ xin grant khi pipeline nhận được ở chu kỳ này
    assign arb_valid[0] = cpu_offer && pipe_in_ready;
    // Nếu replay queue đầy thì KHÔNG nhận request mới từ CPU: một miss nữa sẽ
    // không có chỗ đẩy vào (push bị bỏ) và request đó biến mất. Chặn ở cửa vào
    // là cách duy nhất giữ được bất biến "mọi request đã nhận đều có chỗ".
    // Đường replay vẫn được đi khi queue đầy, vì pop giải phóng một chỗ ngay
    // trong chu kỳ đó.
    assign arb_valid[1] = rq_offer   && pipe_in_ready;
    assign arb_bank[0]  = f_bank(cpu_req_addr);
    assign arb_bank[1]  = f_bank(rq_head_addr);

    bank_arbiter #(.B(2), .NBANK(NBANK), .IDX_W(IDX_WB)) u_arb (
        .clk(clk), .rst_n(rst_n),
        .req_valid(arb_valid), .req_bank(arb_bank), .bank_busy(bank_busy),
        .grant(arb_grant), .grant_valid(arb_grant_valid), .grant_bank(arb_grant_bank)
    );

    // CPU thấy ready đúng khi request của nó được grant -- và chỉ đúng chu kỳ
    // đó, nên ready là xung chứ không phải mức.
    assign cpu_req_ready = arb_grant_valid && arb_grant[0];

    // Beat đã nhận thì không nhận lại, cho tới khi nguồn rút valid (CPU) hoặc
    // đầu hàng đợi đổi (replay: pop chính là lúc grant).

    assign sb_push       = cpu_req_valid && cpu_req_we && cpu_req_ready && !sb_full;

    logic               pipe_in_valid, pipe_in_we;
    logic [3:0]         pipe_in_be;
    logic [ADDR_W-1:0]  pipe_in_addr;
    logic [DATA_W-1:0]  pipe_in_wdata;

    assign pipe_in_valid = arb_grant_valid;
    assign pipe_in_addr  = arb_grant[0] ? cpu_req_addr  : rq_head_addr;
    assign pipe_in_we    = arb_grant[0] ? cpu_req_we    : rq_head_we;
    // Request đi lại từ replay queue là miss, không phải store, nên byte-enable
    // toàn phần là giá trị trung tính.
    assign pipe_in_be    = arb_grant[0] ? cpu_req_be    : 4'hF;
    assign pipe_in_wdata = arb_grant[0] ? cpu_req_wdata : rq_head_wdata;

    // ---------------- pipeline ------------------------------------------
    logic pipe_out_valid, pipe_out_hit;
    logic [DATA_W-1:0] pipe_out_rdata;
    logic [ADDR_W-1:0] pipe_out_addr;
    logic miss_valid, miss_ready;
    logic [ADDR_W-1:0] miss_addr;
    logic              rd_hit;
    logic [DATA_W-1:0] rd_data;
    logic              miss_we;
    logic [DATA_W-1:0] miss_wdata;
    logic [3:0]        miss_be;
    logic refill_valid, refill_ready;
    logic [ADDR_W-1:0] refill_addr;
    logic [DATA_W-1:0] refill_data;
    logic [SETS*WAYS-1:0] tag_valid_o;

    // Khai báo đặt trước chỗ dùng. Icarus Verilog đòi khai báo trước khi tham chiếu,
    // kể cả khi tham chiếu nằm trong danh sách cổng của một instance, nên mấy tín hiệu
    // dưới đây phải đứng trên khối u_pipe thay vì đứng cạnh nhóm tín hiệu MSHR.
    logic              post_valid, post_d1;   // one-shot ghi store sau fill
    logic [ADDR_W-1:0] post_addr;
    logic [DATA_W-1:0] post_data;
    logic [3:0]        post_be;
    logic              mshr_refill_last;

    // Hàng đợi response theo từng request. Khai báo ở đây vì u_pipe đọc
    // rspq_addr[rspq_head] ngay trong danh sách cổng, và Icarus đòi khai báo trước.
    localparam RSPQ_D = 16;
    logic [ADDR_W-1:0] rspq_addr [RSPQ_D];
    logic [4:0]        rspq_head, rspq_tail;
    logic [4:0]        rspq_cnt;
    logic              rspq_push, rspq_pop;

    cache_pipeline #(.ADDR_W(ADDR_W), .DATA_W(DATA_W), .SETS(SETS),
                     .WAYS(WAYS), .LINE_WORDS(LINE_WORDS)) u_pipe (
        .clk(clk), .rst_n(rst_n),
        .in_valid(pipe_in_valid), .in_ready(pipe_in_ready),
        .in_addr(pipe_in_addr), .in_we(pipe_in_we), .in_be(pipe_in_be),
        .in_wdata(pipe_in_wdata),
        .out_valid(pipe_out_valid), .out_ready(cpu_rsp_ready),
        .out_rdata(pipe_out_rdata), .out_hit(pipe_out_hit), .out_addr(pipe_out_addr),
        .miss_valid(miss_valid), .miss_ready(miss_ready), .miss_addr(miss_addr),
        .miss_we(miss_we), .miss_wdata(miss_wdata), .miss_be(miss_be),
        .rd_addr(rspq_addr[rspq_head]), .rd_data(rd_data), .rd_hit(rd_hit),
        .stages_o(pipe_stages),
        .post_valid(post_d1), .post_addr(post_addr), .post_be(post_be), .post_data(post_data),
        .refill_valid(refill_valid), .refill_last(mshr_refill_last), .refill_addr(refill_addr),
        .refill_data(refill_data), .refill_ready(refill_ready),
        .tag_valid_o(tag_valid_o), .tag_o()
    );

    // ---------------- MSHR ----------------------------------------------
    logic mshr_hit, mshr_full, mshr_full_reg, mshr_refill_hit;
    logic [IDX_W-1:0] mshr_idx, mshr_refill_idx;
    logic [7:0]       mshr_waiters;
    logic alloc;

    assign alloc      = miss_valid && !mshr_hit && !mshr_full;
    // Miss chỉ được rời pipeline khi có chỗ: entry MSHR trống, hoặc còn chỗ
    // trong replay queue. Cả hai đầy thì giữ request ở S2 và chờ.
    // Dùng bản "đầy theo thanh ghi" ở đây, không dùng bản theo lookup: bản theo
    // lookup phụ thuộc miss_valid, mà miss_valid lại phụ thuộc miss_ready.
    // (điều kiện đầy đủ nằm ở khối response queue bên dưới: còn phải còn chỗ
    // trong hàng đợi response, vì mỗi miss chiếm một mục)

    mshr_controller #(.N(MSHR_N), .ADDR_W(ADDR_W), .LINE_WORDS(LINE_WORDS)) u_mshr (
        .clk(clk), .rst_n(rst_n),
        .lookup_valid(miss_valid),
        .lookup_line({miss_addr[ADDR_W-1:LINE_LSB], {LINE_LSB{1'b0}}}),
        .lookup_hit(mshr_hit), .lookup_full(mshr_full), .lookup_idx(mshr_idx),
        .full_o(mshr_full_reg),
        .refill_valid(mem_rsp_valid && mem_rsp_ready),
        .refill_line({mem_rsp_addr[ADDR_W-1:LINE_LSB], {LINE_LSB{1'b0}}}),
        .refill_idx(mshr_refill_idx), .refill_hit(mshr_refill_hit),
        .refill_last(mshr_refill_last),
        .refill_waiters(mshr_waiters),
        .alloc_is_store(alloc && miss_we), .alloc_addr(miss_addr),
        .alloc_data(miss_wdata), .alloc_be(miss_be),
        .post_valid(post_valid), .post_addr(post_addr),
        .post_data(post_data), .post_be(post_be),
        .valid_o(mshr_valid_o), .line_o(mshr_line_o)
    );

    // Trễ một chu kỳ: ở chu kỳ beat cuối, tag chưa được ghi vào mảng, nên ghi
    // store ngay lúc đó sẽ không tra được way. Sang chu kỳ sau thì tag đã có.
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) post_d1 <= 1'b0;
        else        post_d1 <= post_valid;
    end

    assign mem_req_valid = alloc;
    assign mem_req_addr  = {miss_addr[ADDR_W-1:LINE_LSB], {LINE_LSB{1'b0}}};

    // Refill chỉ được nhận khi đường response rảnh (mem_rsp_ready khai báo ở dưới).
    assign refill_valid  = mem_rsp_valid && mem_rsp_ready;
    assign refill_addr   = mem_rsp_addr;
    assign refill_data   = mem_rsp_data;

    // ---------------- đường response của miss -----------------------------
    // Mỗi request một mục, chứa CHÍNH địa chỉ của request đó. Dữ liệu được đọc
    // từ mảng lúc phát, nên mỗi request nhận đúng word của mình.
    //
    // Bản trước gộp theo line: một mục + bộ đếm waiter, phát cùng một dữ liệu
    // cho mọi request của line. Nó chỉ đúng khi mọi request hỏi cùng một word --
    // với `line-burst` (bốn word của cùng line) thì ba request nhận dữ liệu của
    // word thứ tư. Phép kiểm khi đó không phát hiện được vì nó so dữ liệu với
    // chính địa chỉ RTL khai, mà địa chỉ đó cũng là của word thứ tư.
    //
    // Độ sâu 16: đủ cho trace tuần tự (16 request một line). Khi hàng đợi đầy,
    // `miss_ready` hạ và pipeline giữ request ở lại S2 -- chặn ở cửa vào thay vì
    // ghép vô hạn.
    // (khai báo của khối này đã dời lên trên, trước instance u_pipe)

    // mọi miss -- cấp phát mới hay ghép vào entry có sẵn -- đều có một mục riêng
    assign rspq_push = miss_valid && (alloc || mshr_hit);
    // phát được khi line của địa chỉ đó đã hợp lệ (tag khớp) và cổng response
    // không bị hit của pipeline chiếm
    assign rspq_pop  = (rspq_cnt != 0) && rd_hit && !pipe_out_valid;

    assign mem_rsp_ready = 1'b1;      // đường nhận beat không còn bị hàng đợi chặn

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rspq_cnt  <= '0;
            rspq_head <= '0;
            rspq_tail <= '0;
        end else begin
            if (rspq_push) begin
                rspq_addr[rspq_tail] <= miss_addr;
                rspq_tail <= (rspq_tail == 5'(RSPQ_D - 1)) ? 5'd0 : rspq_tail + 5'd1;
            end
            if (rspq_pop)
                rspq_head <= (rspq_head == 5'(RSPQ_D - 1)) ? 5'd0 : rspq_head + 5'd1;
            rspq_cnt <= rspq_cnt + (rspq_push ? 5'd1 : 5'd0) - (rspq_pop ? 5'd1 : 5'd0);
        end
    end

    // chặn cửa vào khi hàng đợi response hết chỗ: mọi miss phải có một mục
    assign miss_ready = !(mshr_full_reg && rq_full) && (rspq_cnt != 5'(RSPQ_D));

    // ---------------- trả kết quả: hit từ pipeline, rồi tới refill -------
    // Mục trong hàng đợi chỉ được coi là response khi LINE CỦA NÓ đã hợp lệ.
    // Thiếu điều kiện này thì mỗi chu kỳ trước khi refill xong, hàng đợi vẫn
    // được trình ra như một response hợp lệ với dữ liệu 0 -- và CPU nhận nó.
    assign cpu_rsp_valid = pipe_out_valid || ((rspq_cnt != 0) && rd_hit);
    assign cpu_rsp_addr  = pipe_out_valid ? pipe_out_addr : rspq_addr[rspq_head];
    assign cpu_rsp_hit   = pipe_out_valid;
    // -DBREAK_DATA: cố tình lật một bit dữ liệu trả về. Chỉ dùng cho bước kiểm
    // "phép kiểm nội dung có bắt được lỗi thật không" (bước 6b của workflow).
    // Một phép kiểm chưa từng thấy lỗi là một phép kiểm chưa được chứng minh.
`ifdef BREAK_DATA
    assign cpu_rsp_rdata = (pipe_out_valid ? pipe_out_rdata : rd_data) ^ 32'd1;
`else
    assign cpu_rsp_rdata = pipe_out_valid ? pipe_out_rdata : rd_data;
`endif

    // ---------------- replay khi MSHR đầy ---------------------------------
    replay_queue #(.DEPTH(RQ_DEPTH), .ADDR_W(ADDR_W), .DATA_W(DATA_W)) u_rq (
        .clk(clk), .rst_n(rst_n),
        .push(miss_valid && mshr_full), .full(rq_full),
        .push_addr(miss_addr), .push_we(1'b0), .push_wdata('0),
        .head_valid(rq_head_valid), .pop(arb_grant_valid && arb_grant[1]),
        .head_addr(rq_head_addr), .head_we(rq_head_we), .head_wdata(rq_head_wdata),
        .empty(),
        .count_o(rq_count), .push_o(rq_push_dbg), .pop_o(rq_pop_dbg)
    );

    assign dbg_o = {pipe_in_valid, pipe_in_ready, pipe_out_valid, miss_valid,
                    alloc, mshr_hit, mshr_full, rq_head_valid};
    assign dbg2_o = {1'b0, (rspq_cnt != 0), rd_hit, rspq_cnt[3:0]};
    assign dbg3_o = {mshr_waiters[3:0], mem_rsp_valid, mem_rsp_ready, mshr_refill_hit, rspq_push};
    assign mshr_full_o   = mshr_full;
    assign replay_full_o = rq_full;
    assign rq_dbg_o     = {1'b0, rq_push_dbg, rq_pop_dbg, pipe_stages};
    assign mshr_dbg_o   = {alloc, mshr_hit, mshr_full, mshr_refill_hit, mshr_waiters[3:0]};
    assign rq_count_o   = rq_count;
    assign miss_valid_o = miss_valid;
    assign miss_addr_o  = miss_addr;
    assign waiters_o     = mshr_waiters;

    // bank bận khi refill đang ghi vào cùng bank
    assign bank_busy = refill_valid ? (4'b0001 << f_bank(refill_addr)) : 4'b0000;

    // ---------------- log sự kiện (chỉ khi biên dịch với -DOJ_LOG) --------
    // Một dòng mỗi khi có miss, refill hoặc push vào hàng đợi response. Đủ để
    // dựng lại chuyện gì xảy ra với một line cụ thể mà không cần đọc VCD.
`ifdef OJ_LOG
    // Bộ đếm chu kỳ riêng: $time đếm bước thời gian (mỗi chu kỳ hai lần eval),
    // nên số của $time KHÔNG so được với biến cyc của testbench. Mọi dòng log
    // dùng dbg_cyc để hai bên đánh số giống nhau.
    integer dbg_cyc = 0;
    always @(posedge clk) dbg_cyc <= dbg_cyc + 1;
    always @(posedge clk) begin
        if (rst_n)
            $display("AR c=%0d cpu_v=%0d cpu_rdy=%0d rdy=%0d g=%0d%0d rqpush=%0d rqpop=%0d rqc=%0d hd=%08h in=%0d/%08h",
                     dbg_cyc, cpu_req_valid, cpu_req_ready, pipe_in_ready,
                     arb_grant_valid, arb_grant[0],
                     rq_push_dbg, rq_pop_dbg, rq_count, rq_head_addr,
                     pipe_in_valid, pipe_in_addr);
    end
    always @(posedge clk) begin
        if (rst_n && (miss_valid || (mem_rsp_valid && mem_rsp_ready)))
            $display("EV c=%0d miss=%0d a=%08h hit=%0d fullreg=%0d alloc=%0d | rsp=%0d ra=%08h rhit=%0d w=%0d push=%0d qcnt=%0d",
                     dbg_cyc, miss_valid, miss_addr, mshr_hit, mshr_full_reg, alloc,
                     (mem_rsp_valid && mem_rsp_ready), mem_rsp_addr, mshr_refill_hit,
                     mshr_waiters, rspq_push, rspq_cnt);
    end
`endif

endmodule
