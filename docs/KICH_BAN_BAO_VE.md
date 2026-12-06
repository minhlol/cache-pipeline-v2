# Kịch bản trình diễn 8–10 phút

## Chuẩn bị trước buổi bảo vệ

1. Trên đúng máy sẽ trình chiếu, chạy `python run.py all` và kiểm tra dòng `PASS: 64 tests` cùng 11 dòng benchmark.
2. Mở `demo/index.html`, phóng trình duyệt khoảng 90–100%, chọn chương trình **Chuỗi hazard**, bật forwarding.
3. Mở sẵn `programs/chuoi-hazard.s`, `rtl/rv32_pipeline.sv`, `rtl/cache_top.sv` trong VS Code. Để sẵn terminal và JSON kết quả nếu giảng viên muốn kiểm tra.
4. Dùng slide/báo cáo đã cập nhật theo `docs/DOI_CHIEU_BAO_CAO.md`; slide cũ ở `archive/v1/slides/` chưa phản ánh bản sản phẩm mới.

## 0:00–1:00 — Nêu bài toán

“Nhóm phân biệt hai loại pipeline: pipeline lệnh trong CPU và pipeline xử lý yêu cầu của cache. Chúng em xây dựng CPU năm tầng để thấy phụ thuộc dữ liệu và rẽ nhánh, đồng thời dùng nguồn trace độc lập để đo cache khi có nhiều miss đang xử lý.”

Chỉ vào ba mục trên giao diện: CPU, thí nghiệm cache, kiểm chứng. Nói rõ giao diện phát lại trace từ RTL. Khi cần thay input, nhóm chạy lại simulator bằng lệnh chung.

## 1:00–3:30 — Chuỗi load-use và nhánh

Chọn **Chuỗi hazard**, forwarding bật. Đọc bốn lệnh trọng tâm:

```asm
lw   x1, 0(x2)
add  x3, x1, x4
sub  x5, x3, x6
beq  x5, x0, thanh_cong
```

Dữ liệu được chuẩn bị: bộ nhớ tại 0x100 là 7, x4=5, x6=12. Vì vậy x1=7, x3=12, x5=0 và nhánh được lấy.

- Bấm **Phụ thuộc dữ liệu**: chỉ ra ID cần giá trị load chưa có, IF/ID giữ và chèn bubble. Forwarding không xóa được load-use ngay sát nhau.
- Bấm **Chờ cache**: giải thích stall vì giao dịch bộ nhớ chưa trả về là nguyên nhân khác với một bubble load-use.
- Bấm **Rẽ nhánh / jump**: chỉ ra lệnh ở EX quyết định lấy nhánh; IF/ID bị hủy. Lệnh `sw` ở PC 0x24 không được ghi bộ nhớ.
- Bấm **Kết quả cuối**: x11=42; bộ đối chiếu đã xác nhận cả thanh ghi và bộ nhớ, gồm việc không có store sai đường.

Đổi **Tắt forwarding**: số chu kỳ đo tăng từ 64 lên 72, stall dữ liệu từ 1 lên 10. Ghi rõ đây là số đo của chương trình ngắn, gồm startup và cache miss; không suy ra mọi chương trình tăng tốc cùng tỷ lệ.

## 3:30–4:30 — Thử thêm chương trình

Chọn **Tổng mảng**, đến kết quả cuối: x5=36, lưu tại 0x120. Có hai vòng lặp, nhánh quay lui, load-use lặp lại. Bật forwarding đo 296 chu kỳ, tắt đo 336; 79 lệnh retired.

Hoặc chọn **Ghi từng byte** để cho thấy SB/SH không phá các byte còn lại, LB/LH mở rộng dấu và LBU/LHU mở rộng 0. Kết quả word là `0xffee8044`.

## 4:30–6:30 — Thí nghiệm cache

Sang mục **Thí nghiệm cache**. Nêu cấu hình 32 KiB, line 64 B, bộ nhớ trễ 20 chu kỳ, refill tối đa một word/chu kỳ.

- MSHR 1/2/4/8: 4.858 / 2.504 / 2.060 / 2.060 chu kỳ. MSHR tăng giúp nhiều miss cùng tồn tại; không bảo đảm cứ tăng là nhanh thêm. Cần xem giới hạn refill và workload.
- Bank 1/2/4: 2.750 / 2.060 / 2.060. Chỉ có một lookup CPU/chu kỳ; lợi ích ở đây là giảm tranh chấp lookup với refill, không phải tạo bốn cổng CPU.
- Early restart tắt/bật: 170 / 155 trên 128 load cùng word. Chỉ trả critical word sớm, MSHR vẫn đợi đủ line mới được giải phóng.
- Nguồn chồng lấp/tuần tự: 155 / 674. Nhấn mạnh đây là thay đổi cách phát request, không phải hai thiết kế cache khác nhau.

Mở bảng số liệu gốc, chỉ một dòng và giải thích: đáp ứng = chờ nhận + phục vụ. Drain khác phản hồi cuối vì có thể vẫn còn refill.

## 6:30–8:00 — Bằng chứng đúng

Sang **Kiểm chứng**. Mở danh sách ca và mã nguồn gắn kết quả.

“30 ca cache kiểm tra backpressure, ghi/đọc, eviction, MSHR, reset, dữ liệu ngẫu nhiên và cấu hình khác nhau. 26 lượt CPU so từng lệnh commit với bộ thực thi tuần tự độc lập, cùng toàn bộ thanh ghi và bộ nhớ cuối. 8 ca còn lại kiểm tra bộ đối chiếu có phát hiện dữ liệu cố ý sai hay không.”

Nếu được hỏi chạy lại, dùng `python run.py test` trong terminal. Có thể mất vài phút tùy máy; mở log và JSON trong khi chờ. Không sửa nguồn/JSON ngay trước buổi bảo vệ để giữ hash khớp.

## 8:00–10:00 — Trả lời câu hỏi

| Câu hỏi | Trả lời ngắn, đúng với mã |
|---|---|
| Cache non-blocking nhưng CPU vẫn dừng? | Non-blocking là khả năng của cache. Lõi demo chỉ có một giao dịch ở MEM, nên dùng trace driver để đo nhiều miss. |
| Tại sao chọn write-through? | Giữ backing memory luôn nhận write trước response, tránh dirty eviction và đơn giản hóa chứng minh thứ tự. Chi phí là lưu lượng store và ít chồng lấp. |
| Có store buffer/LSQ không? | Bản hiện tại dùng store barrier trong queue. Chưa có LSQ suy đoán hoặc store-to-load forwarding. |
| Hit mất đúng ba chu kỳ không? | Không. Có queue, S1, S2, response holding và handshake; độ trễ phụ thuộc thời điểm vào và stall. |
| Có cần chờ đầy line khi early restart bật? | CPU có thể nhận word sớm; MSHR/victim vẫn bị giữ đến khi refill đủ line. |
| Có đúng toàn bộ RV32I không? | Đây là tập con giảng dạy đã liệt kê. Không có ECALL/CSR/interrupt; EBREAK dừng demo. Chưa chạy chứng nhận ISA chính thức. |
| 64 test là coverage bao nhiêu? | Là 64 ca/lượt chạy đã đạt; chưa có số coverage, formal proof hay bảo đảm mọi trạng thái. |
| CPI đã là CPI đo thật chưa? | Là CPI trên RTL của chương trình demo, tính từ fetch đầu đến commit cuối. Không phải ước lượng Python như phiên bản cũ; không đại diện CPU thương mại. |
| Đã chạy FPGA/tần số bao nhiêu? | Chưa tổng hợp/place-and-route hoặc đo FPGA. Không công bố Fmax/diện tích/năng lượng. |
| Số liệu cũ còn dùng không? | Giữ để truy vết trong archive/v1. Bản hiện tại chỉ dùng results/verified có hash nguồn. |

Kết thúc bằng kết quả cụ thể: pipeline xử lý đúng phụ thuộc/nhánh trong các chương trình đã kiểm tra; cache giữ đúng dữ liệu và giao dịch trong bộ test; các thí nghiệm chỉ ra điều kiện MSHR, bank và early restart có tác dụng. Nhóm nên tự chạy và đọc luồng mã trước khi thuyết trình, nhất là phần store barrier và giao thức memory write.
