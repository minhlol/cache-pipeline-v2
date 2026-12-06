# Bản đóng băng — v2.0-final (06/12/2026)

Sản phẩm và báo cáo được đóng băng tại commit tạo tag `v2.0-final`. Mọi số liệu trong
`REPORT-VI.md` và trong giao diện `demo/` sinh ra từ `python run.py all`, không chép tay.

| Hạng mục | Giá trị |
|---|---|
| Commit | tag `v2.0-final` (lấy hash bằng `git rev-parse v2.0-final^{}`) |
| Fingerprint nguồn | `8c24f78d48a4ba6db5114ac019cdb4595c7bcfaf8126ed2cdeee6263bddf97bb` |
| Thời điểm kiểm chứng (UTC) | `2026-12-06T16:59:38.213186+00:00` |
| Kết quả kiểm thử | 64/64 ca (30 cache, 26 CPU, 8 oracle) |
| Báo cáo nộp | `REPORT-VI.md`, PDF định dạng arXiv `report-final/REPORT-FINAL-VI.pdf` (6 trang) |
| Bản APA (thay thế) | `report-final/REPORT-FINAL-VI-APA.pdf` (8 trang, sinh bằng `-Style apa`) |
| Môi trường đã chạy | Linux: Python 3.12.16, Icarus 13.0 · Windows: Python 3.14.0, Icarus 14.0 |

## Xác minh lại bản đóng băng

```console
python run.py doctor
python run.py all
python figures\make_current_figures.py
powershell -NoProfile -File report-final\build_report.ps1
```

`run.py all` phải in `PASS: 64 tests`. `validation.json` phải ghi đúng fingerprint trên; nếu
nguồn đổi mà fingerprint giữ nguyên, đó là lỗi và phải điều tra, không phải kết quả mới.
Build PDF trả mã thoát 0 và phải qua các cổng: không lỗi LaTeX, không tham chiếu thiếu,
không thiếu glyph, không dòng tràn quá 3 pt.

## Điều đã biết ở bản đóng băng

- PDF tái lập từng byte: `build_report.ps1` đặt `SOURCE_DATE_EPOCH` theo đúng
  `verified_at` trong báo cáo, nên dựng lại cùng nguồn cho cùng một tệp.

- `verified_at` là thời điểm thực, nên một lần chạy lại làm đổi đúng ba tệp (`results/verified/validation.json`,
  `REPORT-VI.md`, `demo/index.html`) ở dòng thời gian. Không có số liệu nào khác thay đổi,
  và điều này đã được kiểm bằng cách so từng dòng sau khi chạy lại.
- `scripts/ui_smoke.py` cần Playwright và một bản Chromium; môi trường đóng băng không cài.
  Giao diện đã được kiểm trực tiếp trên trình duyệt (ba tab, 64 ca, đổi chương trình, đổi
  forwarding, xem thanh ghi và bảng thí nghiệm).
- Chưa tổng hợp FPGA, chưa đo Fmax/diện tích/năng lượng. Không có số liệu nào được suy ra
  cho các hạng mục đó.
- Bản lý thuyết dài, slide và số liệu cũ nằm trong `archive/v1/`; deck 60 khung của bản cũ
  nằm trong `archive/deck-60f/`. Không trộn số liệu hai bản.

## Bàn giao

`git bundle` của tag nằm ngoài repository, tên gợi ý `cache-pipeline-v2-final.bundle`.
Trong repository đích:

```console
git fetch <duong-dan-bundle> refs/tags/v2.0-final:refs/tags/v2.0-final
git bundle verify <duong-dan-bundle>
```

Không force-push lên nhánh chung. Nếu nhóm cần nhánh làm việc, tạo nhánh mới từ tag.
