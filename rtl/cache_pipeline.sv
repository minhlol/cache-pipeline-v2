// cache_pipeline.sv
// Ba tầng thật, mỗi tầng một thanh ghi:
//   S1: chốt request, đọc tag/data theo index
//   S2: chốt kết quả đọc mảng, so sánh tag, chọn way
//   S3: chốt kết quả hit, trả về CPU (giữ tới khi out_ready)
//
// Điểm quan trọng (bản trước sai chỗ này): kết quả so sánh tag phải được chốt
// vào thanh ghi S2. Nếu so sánh trực tiếp trên s1_addr thì khi request mới vào
// S1, kết quả hit của request đang ở S2 bị tính lại theo địa chỉ mới.
//
// Hình học rút gọn để RTL đọc được: 8 set x 2 way x 4 word (16 B/line).
// Mảng khai báo phẳng (một chiều) để công cụ tổng hợp nào cũng đọc được.

module cache_pipeline #(
    parameter ADDR_W     = 32,
    parameter DATA_W     = 32,
    parameter SETS       = 8,
    parameter WAYS       = 2,
    parameter LINE_WORDS = 4
) (
    input  logic                clk,
    input  logic                rst_n,

    input  logic                in_valid,
    output logic                in_ready,
    input  logic [ADDR_W-1:0]   in_addr,
    input  logic                in_we,
    input  logic [3:0]          in_be,          // byte-enable của store
    input  logic [DATA_W-1:0]   in_wdata,

    output logic                out_valid,
    input  logic                out_ready,
    output logic [DATA_W-1:0]   out_rdata,
    output logic                out_hit,
    output logic [ADDR_W-1:0]   out_addr,

    // miss: một xung một chu kỳ, đúng lúc request rời S2
    output logic                miss_valid,
    input  logic                miss_ready,
    output logic [ADDR_W-1:0]   miss_addr,
    // thông tin của CHÍNH request đang miss (không phải request mới vào S1):
    // store đã miss cần địa chỉ, dữ liệu và byte-enable của nó để áp sau fill
    output logic                miss_we,
    output logic [DATA_W-1:0]   miss_wdata,
    output logic [3:0]          miss_be,

    // cổng ghi phụ: áp một store đã miss vào mảng sau khi line đã về đủ
    input  logic                post_valid,
    input  logic [ADDR_W-1:0]   post_addr,
    input  logic [3:0]          post_be,
    input  logic [DATA_W-1:0]   post_data,

    input  logic                refill_valid,
    input  logic                refill_last,     // beat cuối của line
    input  logic [ADDR_W-1:0]   refill_addr,
    input  logic [DATA_W-1:0]   refill_data,
    output logic                refill_ready,

    // cổng đọc cho đường response: sau khi line về, response phải mang ĐÚNG word
    // mà CPU hỏi, không phải word cuối của line.
    input  logic [ADDR_W-1:0]   rd_addr,
    output logic [DATA_W-1:0]   rd_data,
    output logic                rd_hit,

    output logic [3:0]          stages_o,      // {s1_valid, s2_valid, s3_valid, s2_hit}
    output logic [SETS*WAYS-1:0]        tag_valid_o,
    output logic [SETS*WAYS*ADDR_W-1:0] tag_o
);
    localparam SET_BITS  = $clog2(SETS);
    localparam WAY_BITS  = $clog2(WAYS);
    localparam WOFF_BITS = $clog2(LINE_WORDS);
    localparam WOFF_LSB  = 2;

    function automatic [SET_BITS-1:0] f_index(input logic [ADDR_W-1:0] a);
        f_index = a[WOFF_LSB+WOFF_BITS +: SET_BITS];
    endfunction
    function automatic [ADDR_W-1:0] f_tag(input logic [ADDR_W-1:0] a);
        f_tag = {a[ADDR_W-1 : WOFF_LSB+WOFF_BITS+SET_BITS],
                 {(WOFF_LSB+WOFF_BITS+SET_BITS){1'b0}}};
    endfunction
    function automatic [WOFF_BITS-1:0] f_woff(input logic [ADDR_W-1:0] a);
        f_woff = a[WOFF_LSB +: WOFF_BITS];
    endfunction
    function automatic integer f_slot(input logic [ADDR_W-1:0] a, input integer w);
        f_slot = f_index(a) * WAYS + w;
    endfunction

    logic [DATA_W-1:0]    data_arr [0:SETS*WAYS*LINE_WORDS-1];
    logic [ADDR_W-1:0]    tag_arr  [0:SETS*WAYS-1];
    logic [SETS*WAYS-1:0] valid_arr;
    logic [SETS*WAYS-1:0] dirty_arr;
    // valid theo TỪNG WORD: line chỉ phục vụ được word đã về. Đây là cơ sở của
    // early restart -- request sớm hơn beat của nó thì hit, muộn hơn thì chờ.
    logic [LINE_WORDS-1:0] word_v [0:SETS*WAYS-1];
    // Way đích phải được chốt cho CẢ burst. Nếu tính lại mỗi beat thì beat đầu
    // bật valid_arr của way A, beat sau lại thấy way A "đã hợp lệ" và chọn way B
    // -- dữ liệu của line bị xé ra nhiều way. Đo được: data=8 trên same-bank,
    // data=11 trên random ngay lần chạy đầu.
    logic [WAY_BITS-1:0] rf_way_q;
    logic [ADDR_W-1:0]   rf_line_q;
    logic                rf_busy_q;
    logic [WAY_BITS-1:0]  rr_ptr   [0:SETS-1];

    // ---- S1 -----------------------------------------------------------
    logic              s1_valid, s1_we;
    logic [3:0]        s1_be;
    logic [ADDR_W-1:0] s1_addr;
    logic [DATA_W-1:0] s1_wdata;
    logic              s1_ready;

    // ---- S2: thanh ghi chốt kết quả đọc mảng --------------------------
    logic                       s2_valid, s2_we;
    logic [3:0]                 s2_be;
    logic [ADDR_W-1:0]          s2_addr;
    logic [DATA_W-1:0]          s2_wdata;
    // s2_tag/s2_vb/s2_word không còn: S2 so sánh trực tiếp trên mảng.
    logic [WAY_BITS-1:0]        s2_way;
    logic [SET_BITS-1:0]        s2_index;
    logic                       s2_hit, s2_ready;
    logic                       miss_wait;    // S2 đang cần miss (chưa dispatch)

    // ---- S3 -----------------------------------------------------------
    logic              s3_valid, s3_hit, s3_we;
    logic [3:0]        s3_be;
    logic [ADDR_W-1:0] s3_addr;
    logic [DATA_W-1:0] s3_rdata, s3_wdata;
    logic [WAY_BITS-1:0] s3_way;
    logic [SET_BITS-1:0] s3_index;
    logic              s3_ready;

    assign in_ready     = s1_ready;
    assign s1_ready     = !s1_valid || s2_ready;
    // S2 chỉ nhả request khi miss của nó đã có chỗ đi (MSHR hoặc replay queue).
    // Không có điều kiện này thì một miss gặp lúc hết chỗ sẽ rời S2 mà không
    // được ghi nhận ở đâu cả -- request biến mất. Đây là "selective stall":
    // dừng đúng chỗ thiếu tài nguyên thay vì bỏ request.
    // Tách "cần miss" khỏi "được dispatch trong chu kỳ này". Bản trước cho
    // miss_valid ở mức suốt thời gian request nằm chờ ở S2, và MSHR đếm waiter
    // theo mức đó: một request chờ 12 chu kỳ cạnh entry khớp line bị merge 12
    // lần, sinh 12 response cho một request. Đo được: mshr-sat có 245 response
    // thừa. Ở đây miss_valid là xung đúng chu kỳ request rời S2.
    assign miss_wait    = s2_valid && !s2_hit;
    assign s2_ready     = (!s2_valid || s3_ready) && (!miss_wait || miss_ready);
    assign s3_ready     = !s3_valid || out_ready;

    assign out_valid    = s3_valid;
    assign out_rdata    = s3_rdata;
    assign out_hit      = s3_hit;
    assign out_addr     = s3_addr;

    // Một xung cho mỗi request, không phải mức: nếu S2 bị giữ nhiều chu kỳ
    // (S3 chưa nhả) mà miss_valid cứ ở mức 1 thì cùng một miss bị đẩy vào
    // replay nhiều lần, và bản sao thứ hai không còn entry MSHR để khớp khi
    // refill về -- đúng lỗi "5/6" của kịch bản stress.
    assign miss_valid   = miss_wait && s2_ready;
    assign miss_addr    = s2_addr;
    assign miss_we      = s2_we;
    assign miss_wdata   = s2_wdata;
    assign miss_be      = s2_be;
    assign refill_ready = 1'b1;

    // ---- S2: so sánh trên mảng HIỆN TẠI ---------------------------------
    // Bản trước chốt tag/valid/data của S1 vào thanh ghi S2 rồi mới so sánh.
    // Hệ quả: request nằm ở S1 đúng chu kỳ refill ghi mảng sẽ chốt trạng thái
    // TRƯỚC khi ghi, nên vào S2 vẫn thấy line là invalid dù dữ liệu đã có --
    // nó miss lần nữa và cấp phát entry MSHR thứ hai cho cùng một line. Đo
    // được: trace hot-word phát 2 request bộ nhớ cho một line.
    // Đọc thẳng mảng trong S2 (mảng vốn đọc tổ hợp) thì request đó thấy dữ
    // liệu vừa ghi ở cùng sườn.
    always_comb begin
        s2_hit = 1'b0;
        s2_way = '0;
        for (int w = 0; w < WAYS; w++) begin
            if (valid_arr[f_slot(s2_addr, w)] &&
                tag_arr[f_slot(s2_addr, w)] == f_tag(s2_addr) &&
                word_v[f_slot(s2_addr, w)][f_woff(s2_addr)]) begin
                s2_hit = 1'b1;
                s2_way = WAY_BITS'(w);
            end
        end
    end

    // ---- thanh ghi S1 --------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s1_valid <= 1'b0; s1_we <= 1'b0; s1_addr <= '0; s1_wdata <= '0;
            s1_be <= 4'hF;
        end else if (s1_ready) begin
            s1_valid <= in_valid;
            s1_we    <= in_we;
            s1_be    <= in_be;
            s1_addr  <= in_addr;
            s1_wdata <= in_wdata;
        end
    end

    // ---- thanh ghi S2: chốt kết quả đọc mảng ---------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s2_valid <= 1'b0; s2_we <= 1'b0; s2_addr <= '0; s2_wdata <= '0;
            s2_be <= 4'hF;
        end else if (s2_ready) begin
            s2_valid <= s1_valid;
            s2_we    <= s1_we;
            s2_be    <= s1_be;
            s2_addr  <= s1_addr;
            s2_wdata <= s1_wdata;
            s2_index <= f_index(s1_addr);
        end
    end

    // ---- thanh ghi S3: chỉ chốt hit ------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s3_valid <= 1'b0; s3_hit <= 1'b0; s3_we <= 1'b0;
            s3_addr <= '0; s3_rdata <= '0; s3_wdata <= '0; s3_be <= 4'hF;
            s3_way <= '0; s3_index <= '0;
        end else if (s3_ready) begin
            s3_valid <= s2_valid && s2_hit;
            s3_hit   <= s2_hit;
            s3_we    <= s2_we;
            s3_be    <= s2_be;
            s3_addr  <= s2_addr;
            s3_rdata <= data_arr[(s2_index*WAYS + s2_way)*LINE_WORDS + f_woff(s2_addr)];
            s3_wdata <= s2_wdata;
            s3_way   <= s2_way;
            s3_index <= s2_index;
        end
    end

    // ---- ghi mảng: hit-store và refill ---------------------------------
    integer i;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            valid_arr <= '0;
            dirty_arr <= '0;
            rf_busy_q <= 1'b0;
            for (int s = 0; s < SETS*WAYS; s++) word_v[s] <= '0;
            for (i = 0; i < SETS; i++) rr_ptr[i] <= '0;
        end else begin
            // store hit: ghi theo BYTE được phép, rồi bật dirty. Ghi đè cả word
            // là sai với store một byte (sb/stb): byte không được phép phải giữ
            // giá trị cũ, nên cần đọc-sửa-ghi trên mảng.
            if (s3_valid && s3_we) begin
                logic [DATA_W-1:0] mask, cur;
                cur  = data_arr[(s3_index*WAYS + s3_way)*LINE_WORDS + f_woff(s3_addr)];
                for (int b = 0; b < 4; b++)
                    mask[b*8 +: 8] = {8{s3_be[b]}};
                data_arr[(s3_index*WAYS + s3_way)*LINE_WORDS + f_woff(s3_addr)]
                    <= (s3_wdata & mask) | (cur & ~mask);
                dirty_arr[s3_index*WAYS + s3_way] <= 1'b1;
            end
            // store đã miss, line đã về: đọc-sửa-ghi theo byte-enable, dùng
            // đúng đường tra tag như store hit.
            if (post_valid) begin
                logic [WAY_BITS-1:0] wway;
                wway = '0;
                for (int w = 0; w < WAYS; w++)
                    if (valid_arr[f_slot(post_addr, w)] &&
                        tag_arr[f_slot(post_addr, w)] == f_tag(post_addr))
                        wway = WAY_BITS'(w);
                if (valid_arr[f_slot(post_addr, wway)] &&
                    tag_arr[f_slot(post_addr, wway)] == f_tag(post_addr)) begin
                    logic [DATA_W-1:0] pmask, pcur;
                    pcur = data_arr[(f_index(post_addr)*WAYS + wway)*LINE_WORDS
                                    + f_woff(post_addr)];
                    for (int b = 0; b < 4; b++)
                        pmask[b*8 +: 8] = {8{post_be[b]}};
                    data_arr[(f_index(post_addr)*WAYS + wway)*LINE_WORDS
                             + f_woff(post_addr)] <= (post_data & pmask) | (pcur & ~pmask);
                    dirty_arr[f_index(post_addr)*WAYS + wway] <= 1'b1;
                end
            end
            if (refill_valid) begin
                logic [WAY_BITS-1:0] victim;
                logic [ADDR_W-1:0]   rline;
                // địa chỉ line = địa chỉ bỏ hết bit offset
                rline = {refill_addr[ADDR_W-1 : WOFF_LSB+WOFF_BITS],
                         {(WOFF_LSB+WOFF_BITS){1'b0}}};
                if (rf_busy_q && rf_line_q == rline) begin
                    victim = rf_way_q;                  // beat tiếp theo của cùng line
                end else begin
                    victim = rr_ptr[f_index(refill_addr)];
                    for (int w = 0; w < WAYS; w++)
                        if (!valid_arr[f_slot(refill_addr, w)]) victim = WAY_BITS'(w);
                end
                // Một beat = một word, ghi vào đúng offset của nó. Nếu ghi cả
                // line bằng một giá trị thì mọi word trong line giống nhau và
                // không phép kiểm nào phân biệt được "đúng line, sai word".
                data_arr[(f_index(refill_addr)*WAYS + victim)*LINE_WORDS
                         + f_woff(refill_addr)] <= refill_data;
                // Tag và valid chỉ được bật ở beat CUỐI: bật sớm thì một request
                // tới giữa burst sẽ hit và đọc word chưa về.
                // Tag/valid bật ngay từ beat đầu, và mỗi beat bật bit valid của
                // ĐÚNG word của nó. Nhờ vậy request tới sau beat của mình thì hit
                // (early restart) thay vì chờ cả line.
                tag_arr[f_slot(refill_addr, victim)]  <= f_tag(refill_addr);
                valid_arr[f_slot(refill_addr, victim)] <= 1'b1;
                // Line mới chiếm way này thì phải XOÁ bitmap cũ trước: bit của
                // line trước còn sót lại sẽ cho một request tưởng word đã về và
                // đọc dữ liệu của line cũ. Đo được: data=8 trên trace random.
                word_v[f_slot(refill_addr, victim)] <=
                    ((rf_busy_q && rf_line_q == rline) ? word_v[f_slot(refill_addr, victim)] : '0)
                    | ({{(LINE_WORDS-1){1'b0}}, 1'b1} << f_woff(refill_addr));
                rf_way_q  <= victim;
                rf_line_q <= rline;
                rf_busy_q <= !refill_last;
                if (refill_last)
                    rr_ptr[f_index(refill_addr)] <= victim + 1'b1;
            end
        end
    end

    // đọc phục vụ response: tra tag rồi lấy word tại đúng offset
    always_comb begin
        logic [WAY_BITS-1:0] rway;
        logic                rhit;
        rway = '0;
        rhit = 1'b0;
        for (int w = 0; w < WAYS; w++)
            if (valid_arr[f_slot(rd_addr, w)] && tag_arr[f_slot(rd_addr, w)] == f_tag(rd_addr) &&
                word_v[f_slot(rd_addr, w)][f_woff(rd_addr)]) begin
                rway = WAY_BITS'(w);
                rhit = 1'b1;
            end
        rd_hit  = rhit;
        rd_data = rhit ? data_arr[(f_index(rd_addr)*WAYS + rway)*LINE_WORDS + f_woff(rd_addr)]
                       : '0;
    end

    assign stages_o = {s1_valid, s2_valid, s3_valid, s2_hit};

`ifdef OJ_LOG
    integer dbg_cyc = 0;
    always @(posedge clk) dbg_cyc <= dbg_cyc + 1;
    always @(posedge clk) begin
        if (rst_n && (s1_valid || s2_valid || in_valid))
            $display("PL c=%0d in=%0d rdy=%0d | s1=%0d %08h | s2=%0d %08h hit=%0d ms=%0d | s3=%0d",
                     dbg_cyc, in_valid, in_ready, s1_valid, s1_addr,
                     s2_valid, s2_addr, s2_hit, miss_valid, s3_valid);
    end
`endif

    always_comb tag_valid_o = valid_arr;

    always_comb begin
        for (int t = 0; t < SETS*WAYS; t++)
            tag_o[t*ADDR_W +: ADDR_W] = tag_arr[t];
    end
endmodule
