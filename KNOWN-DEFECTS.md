# Trạng thái lỗi và giới hạn

Bản cũ tại `archive/v1/` vẫn giữ nguyên các lỗi đã rà soát. Bản hiện hành thay kiến trúc cache và bộ kiểm chứng; không tuyên bố rằng từng module cũ được vá trực tiếp.

| Vấn đề đã thấy ở bản cũ | Cách xử lý ở bản hiện hành | Kiểm tra liên quan |
|---|---|---|
| R1: mất response khi CPU chưa ready | Chốt DONE trong queue đến handshake | regression-1, random backpressure |
| R2: mất memory request khi memory chưa ready | Output memory được đăng ký và giữ payload | regression-2, assertions |
| R3: store gộp miss không được áp đúng | Store barrier đợi refill xong, không gộp store vào read miss | regression-3, byte-order |
| R4: replay store thành load | Queue giữ nguyên we/wdata/be/id trong suốt vòng đời | regression-4, saturation + random |
| R5: load sau store nhận dữ liệu cũ | Store theo thứ tự, write-through hoàn tất trước response | regression-5 và -9, CPU byte program |
| R6: store payload sai ở MSHR khác entry 0 | Không còn đường store phụ thuộc entry0; payload chốt tại queue | regression-6 + random; test cũ nay đi qua store barrier |
| R7: dữ liệu ghi mất sau eviction | Write-through, backing memory được đối chiếu toàn bộ | regression-7, random/geometry |
| Phản hồi sớm làm kết thúc phép đo khi line còn refill | Tách response_cycles và drain_cycles; MSHR giữ đến full line | early_restart + geometry-full-line |
| Bộ so khớp bỏ sót mất/lặp giao dịch | Kiểm tra số lượng chính xác, ID duy nhất, thứ tự và dữ liệu | test_oracles.py |
| Nhầm queue wait với service latency | Ghi arrival/accept/complete riêng, kiểm tra quan hệ cộng | test_metric_decomposition |
| Số liệu Python không mô tả RTL hiện tại | Retire cycle model cũ khỏi đường đo; benchmark chạy RTL | benchmark.py + fingerprint |

Các ca R3/R4/R6 là bằng chứng chức năng của kiến trúc thay thế, không chứng minh rằng cơ chế merge/replay store kiểu cũ đã hoạt động đúng. Đây là lý do mã cũ được lưu riêng.

## Giới hạn còn lại

- Lõi dạy học, không đủ hệ thống RISC-V/privilege/ngoại lệ; mã halt là quy ước demo.
- CPU in-order có một data request đang chờ; không tận dụng MLP bằng nhiều load từ CPU.
- Store tuần tự có thể chặn các load độc lập; chưa có LSQ hay forwarding từ store buffer.
- Queue response theo thứ tự có thể bị head-of-line blocking.
- Bộ nhớ có contract write commit ngay handshake; không nối trực tiếp AXI/DRAM thực và chưa có write acknowledgement lỗi.
- Reset phải hủy pending cả hai phía; không hỗ trợ reset cache độc lập rồi nhận refill cũ.
- MSHR/bank là mô hình RTL chức năng, chưa xác nhận mapping SRAM, timing, area hay FPGA.
- Kiểm thử có seed cố định và ca directed; chưa có functional coverage closure/formal/ISA compliance suite. Đạt 64 ca không có nghĩa mọi trạng thái đều được chứng minh.
- Đã chạy Linux (Python 3.12.16, Icarus 13.0) và Windows native (Python 3.14.0, Icarus 14.0); cả hai cho cùng fingerprint nguồn và 64/64 ca. Kết quả sinh ra được chuẩn hóa xuống LF nên một lần chạy trên Windows không làm lệch bản ghi đã commit.

Không có lỗi dữ liệu/giao dịch chưa giải quyết được quan sát trong bộ kiểm chứng đã bàn giao. Nếu đổi nguồn, chạy `python run.py all` trước khi dùng kết quả.
