# Đối chiếu sản phẩm với báo cáo của nhóm

Bản triển khai dựa trên repository tại commit `640c397dc81ccb725ddf8713e56c21737a780f5b`. Báo cáo, slide và mã cũ được giữ nguyên nội dung trong `archive/v1/`. Không tự sửa các PDF/Word đã xuất; khi nộp, nhóm cần dùng phần cập nhật dưới đây để đồng bộ tài liệu.

## 1. Bảng đối chiếu

| Nội dung báo cáo | Hiện trạng bản sản phẩm | Bằng chứng |
|---|---|---|
| Pipeline CPU IF/ID/EX/MEM/WB | Có lõi RTL tích hợp cache | rv32_pipeline.sv, tb_cpu.sv |
| Forwarding, load-use, RAW | Có chế độ bật/tắt và đếm stall | Ba demo × hai chế độ |
| Nhánh và flush | Static not-taken, quyết định EX | Chuỗi hazard, loop, branch/jump tests |
| Cache pipeline | Queue + S1 chọn + S2 lookup + response holding | cache_top.sv, timeline/transaction |
| Non-blocking, MSHR | Có nhiều read miss outstanding | Benchmark MSHR 1/2/4/8 |
| Merge cùng line | Có cho load | Trace merge và regression |
| Replay khi thiếu tài nguyên | Retry giữ đầy đủ request trong queue | Saturation, geometry, full-MSHR regression |
| Bank conflict | Arbitration lookup/refill theo bank | Benchmark bank 1/2/4 |
| Early restart | Có theo word-valid, giữ MSHR đến full line | Benchmark và full-line geometry |
| Store buffer/forwarding bộ nhớ | Thay bằng store barrier tuần tự | Byte-order và CPU store/load tests |
| Write-back/dirty eviction | Không dùng; đổi sang write-through/write-allocate | Final backing-memory comparison |
| Python cycle model | Không dùng để đưa ra số liệu mới | Chỉ giữ oracle kiến trúc; mô hình cũ ở archive |
| CPI | Đo trên CPU RTL cho ba chương trình ngắn | measurement_cycles / retired |
| OoO/LSQ/prefetch/coherence | Chỉ là hướng nghiên cứu, chưa hiện thực | Phạm vi đã nêu trong tài liệu |
| FPGA/Fmax/diện tích/năng lượng | Chưa đo | Không đưa ra số giả định dưới tên “kết quả” |

## 2. Những chỗ phải cập nhật trước khi nộp

1. Thay mô tả “sáu module RTL đang hoạt động” bằng hai module hiện hành và các testbench. Sáu module cũ được lưu lịch sử, không compile vào sản phẩm.
2. Thay “chưa có CPU-cache tích hợp, chưa có CPI đo” bằng phạm vi CPU mới và cách đo CPI. Không giữ bảng CPI ước lượng cũ như số đo mới.
3. Thay tổ chức store buffer/replay cũ bằng queue chốt payload và store barrier. Đây là thay đổi kiến trúc có chủ ý; không nói đã cài đầy đủ LSQ của CPU hiện đại.
4. Sửa chính sách ghi thành write-through/write-allocate; không mô tả dirty writeback của cache hiện hành.
5. Giải thích “pipeline cache” bằng các tầng và queue thực tế; bỏ khẳng định hit latency cố định không được đo.
6. Thay bảng “3 PASS, 4 sai trạng thái” bằng kết quả kiểm chứng mới; bộ đối chiếu mới dùng dữ liệu/thứ tự/số lượng, không yêu cầu status enum giống mô hình Python cũ.
7. Thay các sweep Python bằng 11 thí nghiệm RTL ở `results/verified/benchmarks.json`. Ghi rõ cache benchmark 32 KiB khác cache demo CPU 256 B.
8. Thay phụ lục lỗi “chưa sửa” bằng `KNOWN-DEFECTS.md`: phân biệt lỗi được xử lý, cách thiết kế tránh đường lỗi và các giới hạn chưa hiện thực.
9. Cập nhật hình kiến trúc, slide và kịch bản demo. Các ảnh/PDF cũ chưa được tái xuất tự động trong công việc code này.
10. Không tự gán tỷ lệ đóng góp mới cho thành viên. Giữ việc nhóm xác nhận đóng góp tách khỏi nhật ký hỗ trợ AI.

## 3. Đoạn mô tả sản phẩm có thể đưa vào báo cáo

> Nhóm xây dựng một lõi RISC-V năm tầng ở mức giảng dạy và một bộ điều khiển cache không chặn bằng SystemVerilog. Lõi thực thi in-order, hỗ trợ forwarding, interlock load-use và hủy lệnh sau nhánh được lấy. Cache dùng write-through/write-allocate, theo dõi nhiều read miss bằng MSHR và xử lý store theo thứ tự. Giao diện trình diễn phát lại timeline từ simulator, cho phép xem từng chu kỳ và so sánh chế độ forwarding. Python được dùng làm tham chiếu chức năng, không cung cấp số chu kỳ thay cho RTL.

> Bộ kiểm chứng hiện tại đạt 64 ca/lượt chạy: 30 cache, 26 CPU và 8 kiểm tra oracle. Các thí nghiệm hiệu năng gồm 11 cấu hình thay đổi lần lượt số MSHR, số bank, early restart và cách phát request. Kết quả thuộc các chương trình và trace đã nêu; chưa bao gồm chứng nhận đầy đủ ISA, tổng hợp FPGA, timing hay năng lượng. CPU demo chỉ giữ một giao dịch bộ nhớ tại MEM nên khả năng nhiều miss của cache được đánh giá bằng nguồn trace riêng.

## 4. Đưa code vào repository của nhóm

Gói bàn giao chứa source và một Git bundle/patch riêng nếu được cung cấp. Bản này chưa tự đẩy lên GitHub. Cách ít rủi ro là tạo nhánh mới từ bản nền, nhập commit từ bundle, xem diff rồi chạy lại test trước khi ghép vào main. Không ghi đè trực tiếp mã đồng đội đang sửa.

Khi dùng file bundle đi kèm (đường dẫn ví dụ, điều chỉnh đúng vị trí file):

```console
git fetch ./cache-pipeline-hoan-thien.bundle refs/heads/codex/hoan-thien-san-pham-20261206:refs/heads/san-pham-trinh-dien
git switch san-pham-trinh-dien
python run.py all
```

Bundle đi kèm chứa commit thay đổi và yêu cầu repository đã có commit nền nêu ở đầu tài liệu. Chạy `git fetch origin` trước nếu cần cập nhật lịch sử; không yêu cầu chạy script từ bên ngoài. Nếu main đã có commit mới sau bản nền, xem `git log`, `git diff` và xử lý ghép nhánh trong repository; đừng ép force-push. Sau khi nhóm tự kiểm tra mới push nhánh theo quy trình đang dùng.
