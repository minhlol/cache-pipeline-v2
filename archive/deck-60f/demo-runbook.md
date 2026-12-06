# Demo runbook

Chuẩn bị cho buổi thuyết trình: chạy thử, phương án dự phòng và phân vai trả lời.

## 1. Trước buổi, chạy đúng ba bước này

Từ thư mục gốc của repository.

```powershell
$env:PATH = "C:\iverilog\bin;$env:PATH"
powershell -NoProfile -File cache-hazard-demo\run_demo.ps1
```

Phải thấy dòng cuối `All demos passed.`, trong đó testbench cache báo `loi: 0` và testbench
interlock báo `PASS: all load-use interlock cases`.

```powershell
python experiments\exp002_model.py trace\directed\exp002a.trace
powershell -NoProfile -File harness\exp002_rtl.ps1 trace\directed\exp002a.trace
python experiments\exp002_compare.py exp002a
```

Phải thấy `ok: exp002a, 16 transaction records` ở bước hai, và `verdict.json` ghi `PASS` ở bước ba.

```powershell
Start-Process slides\talk.pdf
```

Mở trang 1 và kiểm tra chữ tiếng Việt hiển thị đủ dấu.

## 2. Trong buổi, thứ tự trình bày

| Phút | Người | Nội dung | Frame |
|---:|---|---|---|
| 0–2 | Minh | Title và lộ trình | 1–2 |
| 2–5 | Minh | Ch1: bối cảnh, mục tiêu, phạm vi | 3–5 |
| 5–13 | Đăng | Ch2: pipeline và ba nhóm hazard | 6–13 |
| 13–20 | Vũ Anh | Ch2: chuyển tiếp, lập lịch, cache, MSHR | 14–20 |
| 20–29 | Huy | Ch3 xung đột và Ch4 hướng giải quyết | 21–29 |
| 29–33 | Minh | Ch5 kiến trúc | 30–33 |
| 33–50 | Thái | Ch6 cài đặt và đối chiếu, Ch7 hiệu năng | 34–50 |
| 50–56 | Minh | Ch8 bàn luận, Ch9 kết luận | 51–56 |
| 56–57 | Minh | Tài liệu tham khảo | 57 |
| 57–60 | Minh | Dự phòng và hỏi đáp | 58–60 |

Demo trực tiếp đặt sau frame 41, khi đã nói xong hai khác biệt nguyên nhân. Chạy `run_demo.ps1`
chứ không chạy lại chuỗi `exp002`: demo mất khoảng 10 giây, chuỗi `exp002` cần biên dịch lại.

## 3. Nếu demo hỏng tại chỗ

Không sửa tại chỗ trước lớp. Chuyển sang phương án dự phòng theo thứ tự:

1. Mở `results\compare\exp002a\verdict.json` và đọc phần `functional` — đây là bằng chứng đã lưu,
   không phụ thuộc máy trình bày.
2. Mở ba frame dự phòng ở cuối deck: bảy khiếm khuyết, bảy checkpoint, độ lệch theo checkpoint.
3. Nói rõ phần nào chưa chạy được và vì sao. Không đọc một con số không hiện trên màn hình.

Đã có sẵn kết quả trong `results\`, nên không cần mạng và không cần cài lại công cụ.

## 4. Phân vai trả lời

Mỗi câu hỏi thuộc phần nào thì người phụ trách phần đó trả lời; người khác chỉ bổ sung số liệu.

| Thành viên | Nhận câu hỏi về | Câu hỏi mẫu |
|---|---|---|
| Đăng | Pipeline, ba nhóm hazard, thanh ghi pipeline | Vì sao WAR và WAW không xảy ra trong pipeline năm tầng theo thứ tự? |
| Vũ Anh | Stall, chuyển tiếp, dự đoán nhánh, lập lịch động | Vì sao load-use vẫn tốn một chu kỳ dù có chuyển tiếp? |
| Huy | Tổ chức cache, AMAT, chia bank | Vì sao thêm bank không xóa được xung đột? |
| Thái | Cache không chặn, MSHR, load/store, nạp trước | Khi bảng MSHR đầy thì yêu cầu đi đâu? |
| Minh | Tích hợp, CPI, giới hạn của kết quả | CPI 2,63 có phải là CPI đo được không? |

Câu trả lời cho câu cuối, để cả nhóm nói giống nhau: không. Đó là ước lượng từ chi phí cache đo được
cộng với giả định về thành phần lệnh và phạt nhánh. Báo cáo ghi rõ ba giả định đó ở Mục 7.6.

## 5. Ba câu dễ bị hỏi và câu trả lời đã thống nhất

- **Sao không làm CPU tích hợp?** Vì phạm vi môn học không đủ để kiểm chứng cả lõi và cache. Một phép
  đo đúng trên bộ phận nhỏ có giá trị hơn một hệ chưa kiểm chứng. Slide 3 nói đúng điều này.
- **Vì sao bốn chuỗi sai?** Vì khác biệt băng thông nạp lại và thời điểm tra cứu. Đây là giả thuyết
  đọc từ mã, chưa có can thiệp xác nhận. Báo cáo ghi rõ ở Mục 6.7.
- **Mô hình có chính xác theo chu kỳ không?** Không. RTL chậm đúng một chu kỳ ở mọi checkpoint và
  khoảng cách nới ra khi refill bị tuần tự hóa, nên không dùng số chu kỳ của mô hình để dự đoán phần cứng.

