# Cache Pipeline Lab — sản phẩm trình diễn Nhóm 05

> **Trạng thái: đóng băng (06/12/2026).** Tag `v2.0-final`, 64/64 ca đạt, kết quả ghim theo
> fingerprint nguồn trong `results/verified/validation.json`. Báo cáo nộp: `REPORT-VI.md` và bản
> PDF định dạng arXiv `report-final/REPORT-FINAL-VI.pdf` (6 trang); bản APA dựng thêm bằng
> `-Style apa`. Mọi số liệu trong báo cáo sinh từ `python run.py all`.

Bản triển khai phục vụ đề tài **Cache pipeline và phòng ngừa xung đột trong vi xử lý hiện đại**. Sản phẩm gồm lõi RISC-V năm tầng, cache không chặn, bộ kiểm chứng độc lập và giao diện xem lại từng chu kỳ RTL.

**Mở nhanh:** giải nén toàn bộ thư mục, mở `MO_DEMO.bat` trên Windows hoặc `demo/index.html` trên trình duyệt. Giao diện hoạt động ngoại tuyến, không cần cài Python để xem dữ liệu đi kèm. Đây là bản phát lại dữ liệu RTL; muốn đổi mã lệnh hoặc đo lại phải chạy simulator.

## Chạy lại từ mã nguồn

Cần Python 3.10+ và Icarus Verilog (`iverilog`, `vvp`) trên PATH. Không cần thư viện Python bên ngoài. Bộ kiểm chứng đã chạy đủ trên Linux (Python 3.12.16, Icarus 13.0) và trên Windows native (Python 3.14.0, Icarus 14.0), cùng 64/64 ca và cùng fingerprint nguồn. Xem [hướng dẫn Windows và cài đặt](docs/CAI_DAT_VA_CHAY.md).

```console
python run.py doctor
python run.py all
```

Trên Windows có Python Launcher, thay `python` bằng `py -3`, hoặc mở `KIEM_TRA.bat`. Không nhập các dòng thông báo `PASS` vào terminal.

| Lệnh | Công việc |
|---|---|
| `python run.py test` | Biên dịch và chạy 64 ca: 30 cache, 26 CPU, 8 oracle |
| `python run.py bench` | Đo 11 cấu hình trên RTL và đối chiếu dữ liệu |
| `python run.py demo --open` | Tạo/mở giao diện từ kết quả đã khớp hash mã nguồn |
| `python run.py all` | Kiểm chứng → đo → tạo lại giao diện |
| `python run.py program programs/chuoi-hazard.s --forwarding 1` | Chạy một chương trình và đối chiếu từng lệnh |

## Những phần có thể trình diễn

- **CPU IF–ID–EX–MEM–WB:** forwarding EX/MEM và MEM/WB, interlock load-use, stall do bộ nhớ, nhánh ở EX và flush lệnh sai đường. Tắt forwarding để so sánh.
- **Cache:** hàng đợi request, hai tầng chọn/lookup và vùng giữ response; MSHR, gộp load miss cùng line, retry khi hết tài nguyên, khóa victim đang refill, early restart, xử lý xung đột bank với refill.
- **Tính đúng đắn:** backpressure không làm mất giao dịch; write-through/write-allocate và store tuần tự giữ đúng thứ tự bộ nhớ; byte enable được kiểm tra đến bộ nhớ nền.
- **Dữ liệu thật:** mọi chu kỳ trên giao diện lấy từ simulator, đối chiếu bằng Python. CPU kiểm tra từng commit, 32 thanh ghi, bộ nhớ cuối và nguyên nhân dừng. Cache kiểm tra số lượng, ID, thứ tự, giá trị và bộ nhớ nền.

## Đường đọc tài liệu

1. [Kịch bản trình diễn 8–10 phút](docs/KICH_BAN_BAO_VE.md).
2. [Kiến trúc, giao thức và cách đọc RTL](docs/GIAO_THUC_VA_KIEN_TRUC.md).
3. [Báo cáo kỹ thuật của bản sản phẩm này](REPORT-VI.md).
4. [Đối chiếu với báo cáo đã có của nhóm](docs/DOI_CHIEU_BAO_CAO.md).
5. [Các lỗi cũ, cách xử lý và giới hạn còn lại](KNOWN-DEFECTS.md).
6. [Nhật ký hỗ trợ AI](AI_USAGE.md).

## Cấu trúc đang sử dụng

```text
rtl/            cache_top.sv, rv32_pipeline.sv
programs/       Ba chương trình assembly minh họa
model/          Oracle kiến trúc và assembler nhỏ; không mô hình chu kỳ
scripts/        Chạy test, benchmark, kiểm tra hash và dựng giao diện
tests/         Testbench, môi trường bộ nhớ, kiểm tra oracle
trace/directed/ Bảy trace đầu vào kế thừa để kiểm tra hồi quy
results/verified/  Kết quả, transaction, commit và timeline đã chạy
demo/          template.html và index.html tự chứa dữ liệu
docs/          Cài đặt, kiến trúc, đối chiếu báo cáo, kịch bản bảo vệ
archive/v1/     Mã, báo cáo, slide và số liệu của phiên bản trước
```

`build/verified/` được sinh khi chạy: file mô phỏng, log, hex và waveform VCD. Không đưa thư mục này lên Git. Các PDF/slide trong `archive/v1/` là tài liệu lịch sử, chưa phản ánh kiến trúc mới. `member-work/`, `refs/` và `figures/` giữ tài liệu gốc của nhóm.

**Ranh giới:** lõi in-order đơn phát, dừng chờ một giao dịch bộ nhớ tại MEM. Cache nhiều MSHR được đo bằng nguồn request độc lập. Chưa có OoO/LSQ suy đoán, coherence, prefetcher, CSR, ngắt, MMU hay kiểm chứng FPGA/timing. EBREAK được dùng làm kết thúc demo, không phải triển khai trap đầy đủ.
