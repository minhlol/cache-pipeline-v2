// tb_cache_top.sv
// Khung kiểm thử viết bằng SystemVerilog, chạy trên Icarus Verilog.
//
// Đây là bản dịch của demo/tb_cache_top.cpp: cùng bảy kịch bản, cùng địa chỉ,
// cùng dữ liệu, cùng định dạng log, để hai bản chạy ra kết quả so sánh được
// từng dòng. Khác biệt duy nhất là cơ chế mô phỏng: Verilator là mô hình theo
// chu kỳ (mỗi eval() là một chu kỳ), Icarus là mô phỏng theo sự kiện, nên
// khung kiểm thử ở đây là một module thật chứ không phải chương trình C++.
//
// Chạy: iverilog -g2012 -o sim.vvp -s tb_cache_top rtl/*.sv demo/tb_cache_top.sv
//       vvp sim.vvp
//
// Mã trả về của vvp không phản ánh số lỗi, nên tổng kết in ra dòng "loi: <n>"
// và demo/run_icarus.sh đọc dòng đó.

`timescale 1ns/1ps

module tb_cache_top;

    localparam ADDR_W     = 32;
    localparam DATA_W     = 32;
    localparam SETS       = 8;
    localparam WAYS       = 2;
    localparam LINE_WORDS = 4;
    localparam MSHR_N     = 4;
    localparam LAT        = 6;
    localparam int LINE_BYTES = LINE_WORDS * 4;

    // ---------------- tín hiệu nối với DUT ----------------
    logic                 clk = 1'b0;
    logic                 rst_n = 1'b0;

    logic                 cpu_req_valid = 1'b0;
    logic [ADDR_W-1:0]    cpu_req_addr  = '0;
    logic                 cpu_req_we    = 1'b0;
    logic [3:0]           cpu_req_be    = 4'hF;
    logic [DATA_W-1:0]    cpu_req_wdata = '0;
    logic                 cpu_rsp_ready = 1'b1;

    logic                 mem_req_ready = 1'b1;
    logic                 mem_rsp_valid = 1'b0;
    logic [ADDR_W-1:0]    mem_rsp_addr  = '0;
    logic [DATA_W-1:0]    mem_rsp_data  = '0;

    logic                 cpu_req_ready;
    logic                 cpu_rsp_valid;
    logic [DATA_W-1:0]    cpu_rsp_rdata;
    logic [ADDR_W-1:0]    cpu_rsp_addr;
    logic                 cpu_rsp_hit;
    logic                 mem_req_valid;
    logic [ADDR_W-1:0]    mem_req_addr;
    logic                 mem_rsp_ready;
    logic [MSHR_N-1:0]    mshr_valid_o;
    logic [MSHR_N-1:0][ADDR_W-1:0] mshr_line_o;
    logic                 mshr_full_o;
    logic                 replay_full_o;
    logic [7:0]           waiters_o;
    logic [7:0]           dbg_o, dbg2_o, dbg3_o, rq_dbg_o, mshr_dbg_o;
    logic [2:0]           rq_count_o;
    logic                 miss_valid_o;
    logic [ADDR_W-1:0]    miss_addr_o;

    cache_top #(
        .ADDR_W(ADDR_W), .DATA_W(DATA_W), .SETS(SETS), .WAYS(WAYS),
        .LINE_WORDS(LINE_WORDS), .MSHR_N(MSHR_N)
    ) dut (
        .clk(clk), .rst_n(rst_n),
        .cpu_req_valid(cpu_req_valid), .cpu_req_ready(cpu_req_ready),
        .cpu_req_addr(cpu_req_addr), .cpu_req_we(cpu_req_we),
        .cpu_req_be(cpu_req_be), .cpu_req_wdata(cpu_req_wdata),
        .cpu_rsp_valid(cpu_rsp_valid), .cpu_rsp_ready(cpu_rsp_ready),
        .cpu_rsp_rdata(cpu_rsp_rdata), .cpu_rsp_addr(cpu_rsp_addr),
        .cpu_rsp_hit(cpu_rsp_hit),
        .mem_req_valid(mem_req_valid), .mem_req_ready(mem_req_ready),
        .mem_req_addr(mem_req_addr),
        .mem_rsp_valid(mem_rsp_valid), .mem_rsp_ready(mem_rsp_ready),
        .mem_rsp_addr(mem_rsp_addr), .mem_rsp_data(mem_rsp_data),
        .mshr_valid_o(mshr_valid_o), .mshr_line_o(mshr_line_o),
        .mshr_full_o(mshr_full_o), .replay_full_o(replay_full_o),
        .waiters_o(waiters_o),
        .dbg_o(dbg_o), .dbg2_o(dbg2_o), .dbg3_o(dbg3_o),
        .rq_dbg_o(rq_dbg_o), .mshr_dbg_o(mshr_dbg_o), .rq_count_o(rq_count_o),
        .miss_valid_o(miss_valid_o), .miss_addr_o(miss_addr_o)
    );

    // ---------------- trạng thái của khung kiểm thử ----------------
    longint cyc = 0;
    longint last_rsp_cyc = 0;
    int     n_rsp = 0, n_mem = 0, n_err = 0, n_burst = 0;
    logic [DATA_W-1:0] last_data = '0;
    logic   ready_at_edge, beat_taken;

    // bộ nhớ giả: mỗi request vào hàng đợi chờ LAT chu kỳ, rồi trả cả line
    // bằng LINE_WORDS beat, mỗi beat một word
    int            pend_addr[$];
    int            pend_left[$];
    int            req_line_q[$];          // line của từng request bộ nhớ, để đếm
    int            stored_addr[$];         // địa chỉ đã store, để bỏ qua phép kiểm dữ liệu
    logic          burst_active = 1'b0;
    int            burst_beat = 0;
    logic [31:0]   burst_line = '0;

    function automatic [31:0] line_of(input [31:0] a);
        line_of = a & ~(LINE_BYTES[31:0] - 32'd1);
    endfunction

    // Dữ liệu theo ĐỊA CHỈ WORD, không theo line: chỉ khi đó phép kiểm nội dung
    // mới phân biệt được "đúng line, sai word" với "sai cả line".
    function automatic [31:0] mem_data(input [31:0] a);
        mem_data = a ^ 32'hA5A5A5E5;
    endfunction

    function automatic int count_line(input [31:0] ln);
        int c;
        c = 0;
        foreach (req_line_q[i])
            if (req_line_q[i] == ln) c++;
        count_line = c;
    endfunction

    function automatic bit was_stored(input [31:0] a);
        was_stored = 1'b0;
        foreach (stored_addr[i])
            if (stored_addr[i] == a) was_stored = 1'b1;
    endfunction

    task automatic check(input bit ok, input string what);
        if (!ok) begin
            $display("  FAIL  %s", what);
            n_err++;
        end
    endtask

    task automatic drive_memory;
        int i;
        if (!burst_active) begin
            for (i = 0; i < pend_left.size(); i++) begin
                if (pend_left[i] > 0) pend_left[i] = pend_left[i] - 1;
                if (pend_left[i] == 0) begin
                    burst_line   = line_of(pend_addr[i]);
                    burst_beat   = 0;
                    burst_active = 1'b1;
                    pend_addr.delete(i);
                    pend_left.delete(i);
                    break;
                end
            end
        end
        if (burst_active) begin
            mem_rsp_addr  = burst_line + 32'(4 * burst_beat);
            mem_rsp_data  = mem_data(mem_rsp_addr);
            mem_rsp_valid = 1'b1;
        end else begin
            mem_rsp_valid = 1'b0;
        end
    endtask

    // Một chu kỳ, theo đúng thứ tự của bản C++: hạ clk, đặt input bộ nhớ, lấy
    // mẫu trước sườn lên, rồi nâng clk và lấy mẫu sau sườn.
    task automatic tick;
        clk = 1'b0;
        #1;
        drive_memory();
        #1;

        // lấy mẫu ready NGAY TRƯỚC sườn lên: đó là giá trị mà sườn này dùng
        ready_at_edge = cpu_req_ready;
        beat_taken    = mem_rsp_valid && mem_rsp_ready;

        if (beat_taken && burst_beat == 0) begin
            // %03x trên một vector 16 bit in đủ bốn chữ số (0040), còn trên một int
            // thì in tối thiểu ba và nới ra khi cần (040, 7c00). Bản C++ in kiểu thứ
            // hai, nên phải ép sang int trước khi in, nếu không hai log lệch nhau.
            // Bốn chữ số hex ở cả hai bên: %03x trên một vector 16 bit in đủ bốn
            // chữ số, còn printf thì in tối thiểu ba, nên chỉ %04x mới khớp nhau.
            $display("  FILL t=%0d line=%04x entries: %0d/%04x %0d/%04x %0d/%04x %0d/%04x  w=%0d",
                     cyc, burst_line[15:0],
                     mshr_valid_o[0], mshr_line_o[0][15:0],
                     mshr_valid_o[1], mshr_line_o[1][15:0],
                     mshr_valid_o[2], mshr_line_o[2][15:0],
                     mshr_valid_o[3], mshr_line_o[3][15:0],
                     waiters_o);
        end

        // request bộ nhớ là xung tổ hợp trong đúng một chu kỳ, nên phải lấy mẫu
        // trước sườn lên; lấy sau thì xung đã tắt và request bị bỏ sót.
        if (mem_req_valid && mem_req_ready) begin
            pend_addr.push_back(mem_req_addr);
            pend_left.push_back(LAT);
            req_line_q.push_back(line_of(mem_req_addr));
            n_mem++;
        end

        clk = 1'b1;
        #1;

        if (beat_taken) begin
            burst_beat = burst_beat + 1;
            if (burst_beat >= LINE_WORDS) begin
                burst_active = 1'b0;
                burst_beat   = 0;
                n_burst++;
            end
        end

        if (cpu_req_valid && cpu_req_ready) begin
            if (cpu_req_we) stored_addr.push_back(cpu_req_addr);
            $display("  ACCEPT t=%0d a=%03x we=%0d", cyc, cpu_req_addr[11:0], cpu_req_we);
        end
        if (cpu_rsp_valid && cpu_rsp_ready) begin
            n_rsp++;
            last_data    = cpu_rsp_rdata;
            last_rsp_cyc = cyc;
            if (!was_stored(cpu_rsp_addr) && cpu_rsp_rdata != mem_data(cpu_rsp_addr)) begin
                $display("  SAI DL t=%0d a=%08x duoc=%08x can=%08x",
                         cyc, cpu_rsp_addr, cpu_rsp_rdata, mem_data(cpu_rsp_addr));
                n_err++;
            end
            $display("  RESP   t=%0d a=%03x d=%08x hit=%0d",
                     cyc, cpu_rsp_addr[11:0], cpu_rsp_rdata, cpu_rsp_hit);
        end

        cyc = cyc + 1;
        clk = 1'b0;
        #1;
    endtask

    task automatic send(input [31:0] addr, input bit we, input [31:0] wdata,
                        input string tag);
        int guard;
        cpu_req_valid = 1'b1;
        cpu_req_addr  = addr;
        cpu_req_we    = we;
        cpu_req_be    = 4'hF;
        cpu_req_wdata = wdata;
        guard = 0;
        do begin
            tick();
            guard = guard + 1;
            if (guard > 400) begin
                $display("  FAIL  %s: timeout o cua vao", tag);
                n_err++;
                break;
            end
        end while (!ready_at_edge);
        cpu_req_valid = 1'b0;
    endtask

    // store một phần: chỉ các byte có bit trong be được ghi
    task automatic send_be(input [31:0] addr, input [31:0] wdata, input [3:0] be,
                           input string tag);
        int guard;
        cpu_req_valid = 1'b1;
        cpu_req_addr  = addr;
        cpu_req_we    = 1'b1;
        cpu_req_be    = be;
        cpu_req_wdata = wdata;
        guard = 0;
        do begin
            tick();
            guard = guard + 1;
            if (guard > 400) begin
                $display("  FAIL  %s: timeout o cua vao", tag);
                n_err++;
                break;
            end
        end while (!ready_at_edge);
        cpu_req_valid = 1'b0;
        cpu_req_be    = 4'hF;
    endtask

    task automatic idle(input int n);
        int i;
        for (i = 0; i < n; i++) tick();
    endtask

    // ---------------- bảy kịch bản ----------------
    // `before` là từ khoá SystemVerilog (dùng trong property/sequence), nên không được
    // dùng làm tên biến. Đây là lỗi thật gặp khi chuyển khung kiểm thử từ C++ sang.
    int n_before, got;
    int have_csv, csv_from, csv_to;

    initial begin
        cpu_req_valid = 1'b0; cpu_req_we = 1'b0; cpu_req_be = 4'hF;
        cpu_rsp_ready = 1'b1; mem_req_ready = 1'b1; mem_rsp_valid = 1'b0;
        idle(3);
        rst_n = 1'b1;
        idle(2);

        $display("=== A. miss, refill, roi hit cung line ===");
        send(32'h00000040, 1'b0, 0, "A1");
        idle(40);
        n_before = n_rsp;
        send(32'h00000044, 1'b0, 0, "A2");
        idle(20);
        check(n_rsp == n_before + 1, "A: request sau khi refill phai duoc tra");
        check(last_data == mem_data(32'h44), "A: du lieu tra ve phai dung");

        $display("=== B. bon miss doc lap ===");
        n_before = n_rsp;
        send(32'h00000100, 1'b0, 0, "B");
        send(32'h00000200, 1'b0, 0, "B");
        send(32'h00000300, 1'b0, 0, "B");
        send(32'h00000400, 1'b0, 0, "B");
        idle(120);
        check(n_rsp == n_before + 4, "B: bon response cho bon miss");

        $display("=== C. cung line, bon word ===");
        req_line_q.delete();
        n_before = n_rsp;
        send(32'h00000700, 1'b0, 0, "C");
        send(32'h00000704, 1'b0, 0, "C");
        send(32'h00000708, 1'b0, 0, "C");
        send(32'h0000070C, 1'b0, 0, "C");
        idle(80);
        check(n_rsp == n_before + 4, "C: moi request phai co mot response");
        $display("  request bo nho cho line 0x700: %0d", count_line(line_of(32'h700)));
        check(count_line(line_of(32'h700)) == 1, "C: bon word cung line chi mot request bo nho");

        $display("=== D. store roi load cung dia chi (line da co trong cache) ===");
        n_before = n_rsp;
        send(32'h00000040, 1'b1, 32'h12345678, "D1");
        idle(20);
        send(32'h00000040, 1'b0, 0, "D2");
        idle(20);
        check(n_rsp == n_before + 2, "D: store va load deu phai duoc tra");
        check(last_data == 32'h12345678, "D: load phai doc lai dung gia tri vua ghi");

        $display("=== E. stress: 6 miss doc lap, MSHR chi co 4 entry ===");
        n_before = n_rsp;
        send(32'h00000900, 1'b0, 0, "E");
        send(32'h00000A00, 1'b0, 0, "E");
        send(32'h00000B00, 1'b0, 0, "E");
        send(32'h00000C00, 1'b0, 0, "E");
        send(32'h00000D00, 1'b0, 0, "E");
        send(32'h00000E00, 1'b0, 0, "E");
        idle(200);
        got = n_rsp - n_before;
        if (got == 6) $display("  STRESS: %0d/6 request duoc tra", got);
        else          $display("  STRESS: %0d/6 request duoc tra  <-- THIEU", got);
        if (got != 6) n_err++;

        $display("=== F. store mot phan (byte-enable) ===");
        n_before = n_rsp;
        send(32'h00000B00, 1'b0, 0, "F0");
        idle(60);
        send(32'h00000B00, 1'b1, 32'hAABBCCDD, "F1");
        idle(20);
        send_be(32'h00000B00, 32'h00001100, 4'b0010, "F2");
        idle(20);
        send(32'h00000B00, 1'b0, 0, "F3");
        idle(20);
        check(n_rsp == n_before + 4, "F: bon request phai duoc tra");
        check(last_data == 32'hAABB11DD, "F: chi byte 1 bi ghi, ba byte kia giu nguyen");
        $display("  F: du lieu doc lai = %08x", last_data);

        $display("=== G. store miss roi doc lai ===");
        n_before = n_rsp;
        send(32'h00007C00, 1'b1, 32'h13572468, "G1");
        idle(80);
        send(32'h00007C00, 1'b0, 0, "G2");
        idle(20);
        check(n_rsp == n_before + 2, "G: hai request phai duoc tra");
        check(last_data == 32'h13572468, "G: load sau store miss phai thay du lieu vua ghi");
        $display("  G: du lieu doc lai = %08x", last_data);

        idle(100);

        $display("");
        $display("--- tong ket ---");
        $display("chu ky: %0d", cyc);
        $display("response: %0d", n_rsp);
        $display("request bo nho: %0d", n_mem);
        $display("loi: %0d", n_err);
        $finish;
    end

endmodule
