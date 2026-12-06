# Cài đặt và chạy

## 1. Xem sản phẩm ngay

Giải nén ZIP, giữ nguyên cấu trúc thư mục. Mở `MO_DEMO.bat` hoặc nhấp đúp `demo/index.html` bằng Edge/Chrome/Firefox. Không mở `demo/template.html`: file đó chưa có dữ liệu nhúng.

Giao diện tự chứa CSS, JavaScript và dữ liệu, không tải CDN, không cần Internet. Nó phát lại các lần mô phỏng đã chạy; nút Phát không chạy phần cứng trong trình duyệt. Có thể chiếu màn hình, chạy từng chu kỳ, đổi chương trình, đổi forwarding, tải CSV và biên bản JSON.

## 2. Chạy lại trên Windows

Cần:

- Python 3.10 trở lên; bản đóng gói đã được chạy với Python 3.12.16.
- Icarus Verilog 13.0 là phiên bản dùng để xác nhận kết quả. Cần cả `iverilog.exe` và `vvp.exe` từ cùng bộ cài.
- GTKWave chỉ cần nếu muốn mở waveform; không bắt buộc để chạy hoặc xem giao diện.

Cài Icarus theo [hướng dẫn chính thức](https://steveicarus.github.io/iverilog/usage/installation.html). Tài liệu chính thức có cả cách biên dịch trên Windows/MSYS2; không tải file thực thi từ nguồn không rõ. Sau khi có bộ cài, thêm thư mục `bin` của nó vào PATH rồi mở PowerShell mới.

Ví dụ nếu đã cài tại `C:\iverilog`:

```powershell
$env:Path = "C:\iverilog\bin;" + $env:Path
py -3 --version
iverilog -V
vvp -V
```

Mở terminal trong thư mục có `run.py`:

```powershell
py -3 run.py doctor
py -3 run.py all
```

Hoặc nhấp đúp `KIEM_TRA.bat`. Script sẽ dừng ở lỗi đầu tiên và trả mã thoát khác 0; không biến lỗi thành PASS. Thời gian chạy phụ thuộc máy, nhất là các test nhiều cấu hình cache. Không tắt cửa sổ khi đang chạy.

Nếu dùng đường dẫn cài khác, có thể chỉ rõ mà không sửa script:

```powershell
$env:IVERILOG = "D:\tools\iverilog\bin\iverilog.exe"
$env:VVP = "D:\tools\iverilog\bin\vvp.exe"
py -3 run.py doctor
```

`IVERILOG_IVL` chỉ dùng cho bộ công cụ giải nén cần chỉ rõ thư mục backend; để trống khi dùng bộ cài bình thường. Không sao chép đường dẫn Linux trong biên bản kiểm chứng sang Windows.

## 3. Linux/macOS

Cài Python và Icarus bằng gói phù hợp hệ điều hành hoặc theo tài liệu chính thức. Kiểm tra `iverilog -V`, `vvp -V`, rồi chạy:

```console
python3 run.py doctor
python3 run.py all
```

Đã kiểm chứng thực tế trên Linux (Python 3.12.16, Icarus 13.0) và trên Windows native (Python 3.14.0, Icarus 14.0): cùng fingerprint nguồn, cùng 64/64 ca. Script dùng đường dẫn tương đối theo vị trí `run.py`, không phụ thuộc thư mục người dùng. macOS chưa được chạy trực tiếp.

## 4. Đọc đầu ra

| Đường dẫn | Ý nghĩa |
|---|---|
| `results/verified/validation.json` | Tổng hợp 64 test, phiên bản công cụ, thời điểm và hash nguồn |
| `results/verified/test-summary.json` | 30 lượt cache |
| `results/verified/cpu-test-summary.json` | 26 lượt CPU |
| `results/verified/benchmarks.json` | 11 cấu hình benchmark, tham số và kết quả |
| `*.transactions.jsonl` | Mỗi dòng một phản hồi cache, gồm arrival/accept/complete |
| `*.commits.jsonl` | Mỗi dòng một lệnh CPU đã hoàn tất |
| `*.timeline.jsonl` | Snapshot từng chu kỳ cho ba chương trình ở hai chế độ forwarding |
| `build/verified/*.log` | Lệnh biên dịch/mô phỏng ghi stdout/stderr |
| `build/verified/*.vcd` | Waveform để mở bằng GTKWave |
| `demo/index.html` | Giao diện được dựng lại sau khi xác minh hash |

`measurement_cycles` đo từ chu kỳ fetch đầu tiên đến cạnh commit cuối cùng, bao gồm khởi động pipeline. `cycles` trong JSON CPU tính đến khi demo dừng bằng EBREAK/lỗi nên có thể lớn hơn. Không tráo hai trường khi tính CPI.

## 5. Thử chương trình khác

Viết assembly dạng `x0`…`x31`, nhãn, comment `#`. Có pseudo-instruction `li`, `j`, `nop`. Xem ba mẫu trong `programs/`. Kết thúc rõ bằng `ebreak`, dùng địa chỉ dữ liệu trong 64 KiB của bộ nhớ test CPU; truy cập halfword/word phải căn chỉnh. Không dùng ABI register names như `a0`, `sp` trong assembler nhỏ này.

```console
python run.py program programs/chuoi-hazard.s --forwarding 0
```

Đầu ra riêng là `results/verified/user-program.*`; không ghi đè bằng chứng của các chương trình chuẩn. Thay chương trình chuẩn rồi muốn tạo giao diện mới thì chạy `python run.py all`.

## 6. Xử lý lỗi thường gặp

- **Không tìm thấy Icarus:** chạy `doctor`, kiểm tra PATH và hai biến `IVERILOG`, `VVP`. `iverilog` dùng để biên dịch, `vvp` để chạy; thiếu một trong hai đều không được.
- **Kết quả không khớp hash:** mã đã đổi sau lần chạy trước. Chạy lại `all`. Không sửa hash hoặc tự đặt `passed=true` trong JSON.
- **Compile báo chưa hỗ trợ SystemVerilog:** dùng Icarus 13.0 đã xác nhận; đừng bỏ `-g2012`.
- **Data mismatch/timeout:** mở log tên ca tương ứng, giữ nguyên trace và nguồn để tái hiện. Đừng dùng số liệu lượt đó trong báo cáo.
- **Không mở được HTML khi xem ZIP:** giải nén trước. File xem là `demo/index.html`.
- **Muốn xem VCD:** chạy test trước vì waveform là sản phẩm sinh lại, không được đưa vào gói nguồn mặc định.

Khi trình diễn, chuẩn bị sẵn HTML đã chạy và một lần `all` thành công trên chính máy bảo vệ. Có thể kiểm tra giao diện trước mà không cần Internet.
