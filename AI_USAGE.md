# Nhật ký hỗ trợ AI cho bản sản phẩm ngày 06/12/2026

- Công cụ: ChatGPT/Codex trong Work Mode, theo yêu cầu của người dùng hoàn thiện code từ repository của nhóm.
- Nền đầu vào: repository `minhlol/cache-pipeline-v2`, commit `640c397dc81ccb725ddf8713e56c21737a780f5b`; nội dung báo cáo và các vấn đề đã rà soát.
- Công việc có hỗ trợ AI: thiết kế lại cache theo giao thức giữ giao dịch; thêm CPU năm tầng, oracle/assembler, testbench, script kiểm chứng/benchmark, giao diện phát lại RTL và tài liệu sử dụng.
- Kiểm chứng thực tế: chạy Icarus Verilog 13.0 và Python 3.12.16 trên Linux; 64 ca kiểm thử, 11 lượt đo; log/JSON/hash đi kèm. Giao diện được kiểm tra bằng Chromium ngoại tuyến. Chi tiết nằm trong `results/verified/` và biên bản bàn giao.
- Giới hạn: không thay việc thành viên đọc hiểu mã; chưa chạy FPGA hay chứng nhận ISA chính thức; chưa chạy native Windows. Không tự điều chỉnh tỷ lệ đóng góp thành viên hoặc nhận việc do AI hỗ trợ thành toàn bộ đóng góp cá nhân của một thành viên.
- Trước khi nộp: nhóm cần chạy lại trên máy bảo vệ, đọc các thay đổi kiến trúc và cập nhật báo cáo/slide theo `docs/DOI_CHIEU_BAO_CAO.md`.
