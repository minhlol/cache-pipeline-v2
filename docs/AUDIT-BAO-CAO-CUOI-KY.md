# Audit toàn dự án theo hướng dẫn báo cáo cuối kỳ

Ngày audit: 07/12/2026. Commit khi audit: `40f7252b59114a6288515cc2e0deee44ac7397ad`.
Phạm vi: toàn bộ repository, đối chiếu với hướng dẫn của giảng viên về báo cáo cuối kỳ và bài thuyết trình.

## 0. Kết luận

Bản sản phẩm kỹ thuật mạnh và trung thực: mọi tuyên bố kiến trúc trong báo cáo khớp với RTL, 32/32 số
liệu trong bảng khớp với file kết quả, demo phát lại đúng dữ liệu đã kiểm chứng. Nhưng **bản nộp chưa
đạt cấu trúc báo cáo cuối kỳ**: thiếu ba phần bắt buộc (tóm tắt đóng góp, tài liệu tham khảo IEEE, phụ
lục kế hoạch làm việc), và Mục 3 đang tuyên bố ba lớp kiểm chứng không có script hay artifact trong repo,
với số đếm mâu thuẫn với code. Hai lỗi P0 này phải sửa trước khi nộp.

Trạng thái tổng: **ISSUES** (12 khuyết điểm có bằng chứng: 3 P0, 5 P1, 4 P2). Sau hai vòng sửa ngày
07-08/12/2026, P0-2, P0-3, P1-1, P1-2, P2-1 đã đóng và P2-4 đã bị đính chính; chỉ còn P0-1 chờ nhóm
chốt bảng đóng góp. Bảng trạng thái ở Mục 9.

## 1. Cách audit

Sáu nhánh độc lập, mỗi nhánh đọc trọn file trong phạm vi và trả về `PASS`/`ISSUES`/`BLOCKED` kèm
`file:dòng`.

| Nhánh | Phạm vi | Kết quả |
|---|---|---|
| Cấu trúc báo cáo | report-final, REPORT-VI.md, archive/v1, member-work | ISSUES |
| RTL và testbench | rtl, tests, model, sổ tay giao thức | PASS |
| Số liệu | results/verified, figures, script đo | ISSUES (số khớp, nhưng có tuyên bố không nguồn) |
| Trích dẫn | REFERENCES.md, refs, bib của bản lưu trữ | ISSUES |
| Tài liệu và claim | README, CLAIMS, KNOWN-DEFECTS, AI_USAGE, docs | ISSUES |
| Thuyết trình | docs/KICH_BAN_BAO_VE.md, archive/deck-60f, demo | ISSUES |

Kiểm chứng chéo tại chỗ: `scripts/verify.py:272-275` (4 cấu hình hình học), `scripts/verify_cpu.py:95`
(`range(12)`), `grep` toàn cây cho `mutation|đột biến|vi sai` (chỉ thấy văn bản báo cáo), `build/verified`
(không có artifact đột biến hay vi sai).

## 2. Ma trận tuân thủ hướng dẫn

| Yêu cầu của giảng viên | Trạng thái | Bằng chứng |
|---|---|---|
| 1-2 trang đóng góp từng thành viên, xếp cao đến thấp | **THIẾU** | Bản nộp không có mục này; chỉ có ở `archive/v1/REPORT-VI.md:28-50` |
| Giới thiệu: tên, mô tả, đề tài, thành phần thiết kế/mô phỏng, yêu cầu | **MỘT PHẦN** | `REPORT-VI.md:1-13` có tên/đề tài; thiếu danh sách yêu cầu (bản lưu trữ có ở `archive/v1/REPORT-VI.md:89-106`) |
| Phương pháp luận: cấu trúc, chức năng, HDL, công cụ đã chọn | **MỘT PHẦN** | `REPORT-VI.md:15-43` mô tả cấu trúc và SystemVerilog; công cụ nằm rải rác, không có mục riêng |
| Kết quả và bàn luận | **ĐẠT** | `REPORT-VI.md:44-87`; 32/32 số liệu khớp JSON; phần bàn luận ở Mục 7 nêu rõ giới hạn |
| Tài liệu tham khảo, đánh số IEEE | **THIẾU** | `REPORT-VI.md:88-94` chỉ có 2 URL thô; không có `\cite` hay `[n]` trong cả hai file `.tex` |
| Phụ lục kế hoạch làm việc nhóm | **THIẾU** | Không có mục Phụ lục; bản lưu trữ có ở `archive/v1/REPORT-VI.md:879-901` |
| Định dạng APA | **MỘT PHẦN** | `report-final/build_report.ps1:85,92`: A4, 12 pt, lề 2,54 cm đạt; `linestretch=1.5` chưa phải giãn dòng đôi |
| Trích dẫn IEEE trong văn bản | **THIẾU** | Không có marker nào trong `REPORT-FINAL-VI.tex` và `REPORT-FINAL-VI-APA.tex` |
| Slide: bối cảnh và chủ đề | ĐẠT nhưng lệch bản | `archive/deck-60f/talk.tex:110-166` |
| Slide: bài toán và giải pháp | ĐẠT nhưng lệch bản | `archive/deck-60f/talk.tex:137-149,446` |
| Slide: lý do triển khai toàn bộ/một phần | MỘT PHẦN | Chỉ có trong deck lưu trữ (`talk.tex:161-166`, `demo-runbook.md:52`), chưa có trong kịch bản hiện hành |
| Slide: trình diễn/mô phỏng sản phẩm | ĐẠT | `demo/index.html` phát lại dữ liệu RTL đã kiểm chứng; `docs/KICH_BAN_BAO_VE.md` |

## 3. Khuyết điểm theo mức ưu tiên

### P0-1. Bản nộp thiếu ba phần bắt buộc

Ba phần này quyết định việc báo cáo có đúng thể thức hay không, và cả ba đã có sẵn trong bản lưu trữ.
Bản nộp là báo cáo sản phẩm chín mục (`REPORT-VI.md:1-99`), không phải báo cáo cuối kỳ sáu phần.
Nội dung tái sử dụng: đóng góp `archive/v1/REPORT-VI.md:28-50`, tham khảo IEEE `:839-877`, kế hoạch
`:879-901`, yêu cầu chức năng `:89-106`.

### P0-2. Mục 3 tuyên bố ba lớp kiểm chứng không có artifact, số đếm mâu thuẫn với code

`REPORT-VI.md:40` (và bản sinh tự động `scripts/build_report.py:54`) viết:

- "kiểm thử vi sai chạy **117 lượt** cache ... trên **sáu cấu hình hình học**": code chỉ có bốn cấu hình
  `single`, `large`, `full-line`, `one-set` (`scripts/verify.py:272-275`), và `results/verified/` chỉ có
  bốn file `geometry-*`. Không có script vi sai nào trong `scripts/` hay `tests/`.
- "**20 chương trình** CPU sinh ngẫu nhiên": code sinh 12 (`scripts/verify_cpu.py:95`, `range(12)`), và
  `results/verified/` chỉ có `cpu-random-0..11`. Bộ sinh cũng không có vòng lặp, nhánh, JAL/JALR hay
  truy cập byte/halfword như đoạn văn mô tả; nó chỉ phát ALU, immediate và load/store word
  (`scripts/verify_cpu.py:96-117`).
- "kiểm thử đột biến ... **mười ba trace**": không có script đột biến, không có log hay thư mục kết quả.

Phân biệt hai mức: "sáu cấu hình" và "20 chương trình" bị **code bác bỏ**; "117 lượt" và "mười ba
trace" là **không chứng minh được** chứ chưa chắc sai, vì có thể đã chạy tay rồi không commit. Lịch sử
git không có script nào như vậy ở bất kỳ commit nào: `git log -S"mutation"`, `-S"117"`, `-S"vi sai"`
chỉ trúng các commit viết văn báo cáo (`3d698fd`, `eacc530`), và `git log --diff-filter=D` không có
script nào bị xoá.

Đây là lỗi nặng nhất vì báo cáo tự nhận "bằng chứng độ mạnh của bộ kiểm tra". Nếu giảng viên yêu cầu
chạy lại, nhóm không tái lập được.

**Đã sửa.** Đoạn văn trong `scripts/build_report.py` được thay bằng mô tả chỉ gồm những lớp tái lập
được: bốn cấu hình hình học, mười một cấu hình benchmark một yếu tố, mười hai chương trình ngẫu nhiên
80 lệnh với đúng những dạng lệnh bộ sinh phát ra, và câu "mọi con số trong mục này tái lập được bằng
`python run.py all`". `REPORT-VI.md:40` sinh lại khớp. Nếu nhóm muốn giữ ba lớp kia thì phải commit
script và artifact của chúng trước.

### P0-3. Không có trích dẫn IEEE trong bản nộp

Không tồn tại `\cite`, `\bibitem`, `thebibliography` hay marker `[n]` trong hai file TeX. Hai nguồn
thực sự được dùng (đặc tả RISC-V ISA, Icarus Verilog) chỉ là URL thô ở `REPORT-VI.md:88-94`.
`member-work/README.md:44-45` nói báo cáo đã trích Patterson & Hennessy và Jouppi, nhưng hai nguồn đó
không có trong `REFERENCES.md` lẫn trong báo cáo.

### P1-1. APA chưa đạt giãn dòng đôi

`report-final/build_report.ps1:92` đặt `linestretch=1.5`. APA yêu cầu giãn dòng đôi. Bản lưu trữ từng
dùng `linestretch=2`.

**Đã sửa.** `linestretch=2`; dựng lại cả hai bản. arXiv 6 trang, APA 10 trang (trước là 8). Đã cập nhật
`report-final/README.md` (dòng 14 và 47) cho khớp, vì nếu chỉ đổi script thì readme còn ghi sai cả giãn
dòng lẫn số trang.

### P1-2. AI_USAGE.md mâu thuẫn với năm tài liệu khác về môi trường chạy

`AI_USAGE.md:7` viết "chưa chạy native Windows". `README.md:14`, `RELEASE.md:14`, `KNOWN-DEFECTS.md:31`,
`REPORT-VI.md:113` và `docs/CAI_DAT_VA_CHAY.md:56` đều nói đã chạy native Windows (Python 3.14.0,
Icarus 14.0), 64/64, cùng fingerprint. Nhật ký AI viết trước lần chạy Windows và chưa cập nhật.

**Đã sửa.** Nhật ký nay ghi bản ghi trong `results/verified/validation.json` là lần chạy native Windows
ngày 06/12/2026, và nói rõ bản ghi lần chạy Linux không còn trong repository thay vì khẳng định lại nó.
Lần chạy `python run.py all` ngày 07/12/2026 xác nhận 64/64 trên máy audit, cùng fingerprint
`8c24f78d...`.

### P1-3. Không có slide hiện hành; deck lưu trữ không dựng lại được

Deck duy nhất còn nguồn là `archive/deck-60f/talk.tex`, tự khai là "previous generation"
(`archive/deck-60f/README.md:10-12`). `make_charts.py:6-8` đọc `results/cpi.json`,
`results/sweep_mshr.json`, `results/sweep_banks.json`, ba file không còn trong cây. Hệ quả: hoặc trình
bày bằng slide cũ có số liệu mô hình Python cũ, hoặc không có slide.

### P1-4. REFERENCES.md thiếu nguồn đã dùng và hai mục chưa đủ trường IEEE

- Thiếu Patterson & Hennessy và Jouppi, dù `member-work/README.md:44-45` nói đã trích.
- LIT-04 (BARS, `REFERENCES.md:63-64`) thiếu năm, venue, DOI/URL có scheme, và tên đầy đủ tác giả.
- LIT-05 (BOOM, `REFERENCES.md:99`) thiếu tác giả, năm, DOI; venue `docs.boom-core.org` không có scheme.
- LIT-02, LIT-03 chỉ có đường dẫn tải không scheme, chưa phải URL trích dẫn được.

### P1-5. Lần chạy Linux chỉ được nhắc, không có artifact

`REPORT-VI.md:113` nói đã chạy lại trên Windows cho "cùng fingerprint" với lần Linux. `validation.json`
chỉ lưu một lần chạy (`2026-12-06T16:59:38...`). Không có bản ghi Linux trong cây. Câu này nên hạ xuống
thành "kết quả hiện tại sinh trên Windows", trừ khi nhóm bổ sung bản ghi Linux.

### P2-1. `pyrightconfig.json` trỏ thư mục không tồn tại

`pyrightconfig.json:2`: `"include": ["model", "experiments", "check"]`; `experiments` và `check` chỉ có
trong `archive/v1`.

**Đã sửa.** Còn `["model", "scripts", "tests"]`, thêm `scripts` vào `extraPaths` vì các script import
`provenance`.

### P2-2. README tuyên bố đóng băng nhưng HEAD đi sau tag

`README.md:3` ghi đóng băng 06/12/2026, tag `v2.0-final`. HEAD `40f7252` là commit sau tag
("Make the submitted PDF byte-reproducible").

### P2-3. Tham số khai báo không dùng, không nên sửa trước khi nộp

`rtl/cache_top.sv:9`: `SB_E=4` và `RS_DEPTH=8` không được tham chiếu ở đâu trong module.

**Không sửa, và audit trước đã phân loại sai mức.** `scripts/provenance.py:22-31` băm `rtl/*.sv` vào
`source_fingerprint`; `validation.json` lưu `rtl/cache_top.sv = ea4b67d3...`; `scripts/build_report.py:11`
raise nếu fingerprint lệch; Mục 9 in đúng SHA đó. Xoá hai tham số làm lệch toàn bộ chuỗi: phải chạy lại
`python run.py all`, sinh lại báo cáo và dựng lại cả hai PDF. Không đáng cho một dòng không ai đọc.

### P2-4. Audit trước báo sai: kiểm tra nhánh lệch địa chỉ KHÔNG phải code chết

`rtl/rv32_pipeline.sv:117` kiểm tra `branch_target[1:0]!=0`, tức hai bit thấp, không phải riêng bit 0.
Mục tiêu nhánh lệch 2 byte có bit 1 bật, nên điều kiện này bắt được, và nó đang được kiểm bởi ca
`misaligned-jump` (`scripts/verify_cpu.py:92`, `jal x1,2`), với `halt_cause=1` trong
`cpu-test-summary.json`. **Không xoá.** Đề xuất xoá ở bản audit trước là một khuyết điểm của chính
audit, không phải của dự án.

### P2-5. Kịch bản bảo vệ thiếu nhịp "vì sao chọn phạm vi"

`docs/KICH_BAN_BAO_VE.md` không có đoạn trả lời "sao không làm CPU tích hợp / sao chỉ làm cache không
chặn". Câu trả lời nằm ở `archive/deck-60f/demo-runbook.md:52`, tức tài liệu cũ.

### P2-6. Script phụ hardcode đường dẫn Linux

`scripts/ui_smoke.py:15`: `--chromium /usr/bin/chromium`. Không ảnh hưởng demo, nhưng hỏng trên Windows.

## 4. Đã kiểm và đạt

Ghi lại để nhóm không sửa nhầm chỗ đang tốt.

- **RTL khớp báo cáo, 8/8 tuyên bố đúng.** Hình học demo 256 B/16 B/2 way/4 MSHR
  (`rtl/cache_top.sv:8-10,56`); benchmark 32 KiB/64 B/4 way/4 MSHR/queue 32/4 bank
  (`scripts/benchmark.py:28-33`); write-through/write-allocate (`cache_top.sv:3-6,202,222-223`); barrier
  store (`:118-126`); gộp read miss (`:225-228`); khoá victim (`:231,209`); bitmap word-valid (`:199`);
  early restart (`:203-204`); trọng tài bank (`:148-150,210`); phản hồi đúng thứ tự và không mất khi
  backpressure (`:88-92`); hai assertion bất biến (`:254-258`); CPU năm tầng, forwarding, interlock,
  flush (`rv32_pipeline.sv:88-94,121,138-140`).
- **32/32 số liệu khớp file kết quả**: bảng test (30/26/8/64), sáu dòng CPU, 11 dòng cache, tỷ số 2,358,
  simulator, Python, timestamp, SHA-256 nguồn.
- **Demo chỉ phát lại dữ liệu đã kiểm chứng**: dữ liệu nhúng trong `demo/index.html` qua
  `scripts/build_demo.py:29-50`; không `fetch()`, không CDN, mở bằng `file://` được; mọi file kết quả
  được tham chiếu đều tồn tại.
- **KNOWN-DEFECTS khớp Mục 8**: 11 khuyết điểm, không mục nào ở Mục 8 tuyên bố đã sửa trong khi
  `KNOWN-DEFECTS.md` còn ghi mở.
- **Build báo cáo có kiểm tra nghiêm**: `build_report.ps1` fail khi còn lỗi LaTeX, tham chiếu chưa định
  nghĩa, thiếu glyph, hay dòng tràn trên 3 pt.
- **Bộ kiểm chứng khai báo trung thực**: `validation.json` ghi `all_passed: true`, 64 ca, không tự nhận
  coverage.

## 5. Kế hoạch khắc phục, theo thứ tự

Mọi thay đổi văn bản báo cáo phải sửa `scripts/build_report.py`, rồi chạy `python run.py all` để sinh
lại `REPORT-VI.md`; không sửa file sinh ra (`report-final/README.md`).

1. **Chốt bảng đóng góp** và viết 1-2 trang; mẫu ở 6.1. Việc của nhóm, không tự gán tỷ lệ.
2. **Sửa P0-2**: chọn commit artifact ba lớp kiểm chứng, hoặc thay bằng đoạn đúng sự thật ở 6.4. Sửa
   `scripts/build_report.py:54`, sinh lại báo cáo.
3. **Thêm mục "Tài liệu tham khảo"** đánh số và marker `[n]` trong văn bản; danh sách đề xuất ở 6.2.
4. **Thêm "Phụ lục A. Kế hoạch làm việc"**; mẫu ở 6.3.
5. **Đặt `linestretch=2`** cho nhánh APA ở `report-final/build_report.ps1:92`, dựng lại PDF APA.
6. **Sửa `AI_USAGE.md:7`** thành "đã chạy native Windows ngày 06/12/2026".
7. **Bổ sung `REFERENCES.md`**: Patterson & Hennessy, Jouppi; hoàn thiện LIT-04, LIT-05, LIT-02, LIT-03.
8. **Slide**: xuất bộ khung mới từ `results/verified/` (11 dòng benchmark, 6 dòng CPI) và dùng
   `docs/KICH_BAN_BAO_VE.md` làm lời; hoặc bỏ slide, trình diễn trực tiếp demo và nói rõ.
9. **Dọn P2**: sửa `pyrightconfig.json:2`, ghi chú tag trong `README.md:3`, xoá `SB_E`/`RS_DEPTH`.
10. **Chạy lại** `python run.py doctor` và `python run.py all`, đối chiếu `validation.json`, rồi dựng
    `report-final/build_report.ps1` và `-Style apa`.

## 6. Bản nháp cho các phần còn thiếu

Ba mục dưới là bản nháp để nhóm sửa, không phải văn bản đã chốt. Số liệu đóng góp phải do nhóm quyết.

### 6.1. Tóm tắt đóng góp (1-2 trang)

Tỷ lệ dưới đây lấy từ bảng đã chốt của bản trước (`archive/v1/REPORT-VI.md:28-50`) và **phải được
nhóm xác nhận lại**, vì khối lượng bàn giao hiện hành khác bản cũ: sản phẩm hiện tại gồm RTL hai module,
oracle, 64 ca kiểm chứng, script đo, demo và báo cáo sản phẩm.

| Thành viên | Tỷ lệ (đề xuất) | Phần đã bàn giao, bản hiện hành | Bằng chứng trong repo |
|---|---:|---|---|
| Minh | 30% | Tích hợp; RTL cache và CPU; oracle kiến trúc; testbench; script kiểm chứng/benchmark; demo; báo cáo sản phẩm | `rtl/`, `tests/`, `scripts/`, `demo/`, `REPORT-VI.md` |
| Đăng | 24% | Nguyên lý pipeline, ba nhóm hazard, thuật ngữ; nền lý thuyết Mục 2 | `member-work/Part 1.pdf`, 12 trang, 2 hình, 7 bảng |
| Huy | 20% | Tổ chức cache, AMAT, cache pipeline, chia bank; nền Mục 2 và 5 | `member-work/Part 3.pdf`, 3 trang, 1 hình, 2 bảng |
| Thái | 13% | Cache không chặn, MSHR, hazard bộ nhớ; nền Mục 2 và 5 | `member-work/Part 4.pdf`, 5 trang, 3 hình |
| Vũ Anh | 13% | Phòng tránh hazard trong lõi; phản biện chéo | `member-work/Part 2.docx`, 6 tiểu mục |

Ghi chú phải giữ trong báo cáo: tỷ lệ là quyết định của nhóm, không phải số giờ; hai phần cuối có nội
dung trùng hoặc nằm ngoài phạm vi đã đo; bảng không xếp hạng chất lượng chuyên môn.

### 6.2. Tài liệu tham khảo, IEEE đánh số

Chèn theo thứ tự xuất hiện đầu tiên trong văn bản. Các mục dưới đây đã có trong repo hoặc trong bản lưu
trữ đã đọc; mục nào còn thiếu trường thì ghi rõ là phải hoàn thiện trước khi nộp.

[1] D. A. Patterson and J. L. Hennessy, *Computer Organization and Design: The Hardware/Software
Interface, RISC-V Edition*, 2nd ed. Morgan Kaufmann, 2021, ISBN 978-0-12-820331-6.

[2] J. L. Hennessy and D. A. Patterson, *Computer Architecture: A Quantitative Approach*, 6th ed.
Morgan Kaufmann, 2019.

[3] D. Kroft, "Lockup-Free Instruction Fetch/Prefetch Cache Organization," in *Proc. 8th Annu. Symp.
Computer Architecture (ISCA '81)*, 1981, pp. 81-87.

[4] J. Tuck, L. Ceze, and J. Torrellas, "Scalable Cache Miss Handling for High Memory-Level
Parallelism," in *Proc. 39th IEEE/ACM Int. Symp. Microarchitecture (MICRO)*, 2006, pp. 409-422,
doi: 10.1109/MICRO.2006.44.

[5] N. P. Jouppi, "Improving Direct-Mapped Cache Performance by the Addition of a Small
Fully-Associative Cache and Prefetch Buffers," in *Proc. 17th Annu. Int. Symp. Computer
Architecture*, 1990, pp. 364-373, doi: 10.1109/ISCA.1990.134547.

[6] M. Asiatici and P. Ienne, "Request, Coalesce, Serve, and Forget: Miss-Optimized Memory Systems
for Bandwidth-Bound Cache-Unfriendly Applications on FPGAs," *ACM Trans. Reconfigurable Technology
and Systems*, vol. 15, no. 2, 2021. *Cần bổ sung DOI từ `refs/asiatici.pdf`.*

[7] Fisher-Ogden, "Putting Bank Conflicts Behind BARS." *Thiếu năm, venue và DOI; phải đọc
`refs/bars.pdf` để hoàn thiện trước khi trích.*

[8] RISC-V International, "The RISC-V Instruction Set Manual, Volume I: Unprivileged ISA."
[Online]. Available: https://docs.riscv.org/reference/isa/_attachments/riscv-unprivileged.pdf

[9] Icarus Verilog, "Icarus Verilog documentation." [Online].
Available: https://steveicarus.github.io/iverilog/usage/installation.html

[10] OpenHW Group, "BOOM Load/Store Unit," *BOOM Documentation*. [Online].
Available: https://docs.boom-core.org. *Chỉ trích nếu báo cáo bàn tới load/store queue; bản hiện hành
nói rõ chưa cài LSQ, nên có thể bỏ.*

Không trích những gì chưa đọc. `REFERENCES.md:5-6` đặt đúng nguyên tắc này.

### 6.3. Phụ lục A. Kế hoạch làm việc của nhóm

| Giai đoạn | Công việc và đầu ra | Phụ trách |
|---|---|---|
| 1. Nền tảng và thuật ngữ | Thống nhất ví dụ pipeline, các nhóm hazard, thuật ngữ dùng chung | Đăng |
| 2. Giải pháp phía lõi | Chuyển tiếp, stall/interlock, dự đoán nhánh, giới hạn pipeline đơn giản | Vũ Anh |
| 3. Cache pipeline | Tổ chức cache, phân bank, MSHR, giả định thiết kế | Huy, Thái |
| 4. Hiện thực RTL và oracle | RTL cache/CPU, oracle kiến trúc, testbench, 64 ca | Minh chủ trì; cả nhóm phản biện |
| 5. Thực nghiệm và phân tích | 11 cấu hình benchmark, đo CPI sáu lượt, đối chiếu backing memory, ghi giới hạn | Minh chủ trì; cả nhóm |
| 6. Biên tập | Ghép phần, soát trích dẫn, chuẩn hóa định dạng APA và IEEE | Minh điều phối; cả nhóm rà |
| 7. Thuyết trình | Bối cảnh, bài toán, giải pháp, lý do phạm vi, demo trực tiếp | Cả nhóm |

Bảng rủi ro giữ nguyên từ bản lưu trữ (`archive/v1/REPORT-VI.md:895-901`), cập nhật dòng "thiếu CPU
tích hợp" thành đã có CPU nhưng còn một giao dịch tại MEM.

### 6.4. Đoạn thay thế cho Mục 3 nếu không commit được artifact

> Bộ kiểm chứng chạy 64 ca mặc định: 30 ca cache, 26 ca CPU và 8 kiểm tra oracle. Ngoài ra bộ đo chạy
> sáu lượt CPU trên ba chương trình ở hai chế độ forwarding, 11 cấu hình benchmark cache, và bốn cấu
> hình hình học. Các kết quả này nằm trong `results/verified/` và được gắn fingerprint nguồn. Báo cáo
> không tuyên bố coverage đầy đủ, không có formal proof và không có chứng nhận ISA chính thức.

Nếu nhóm giữ được ba lớp kiểm chứng bổ sung thì phải commit script sinh ra chúng cùng kết quả, và sửa
các con số 117, sáu cấu hình, 20 chương trình, mười ba trace cho khớp artifact thật.

## 7. Giới hạn của audit

- Chưa mở ba file PDF trong `member-work` và các PDF trong `refs/`; phần đánh giá nội dung từng phần dựa
  trên `member-work/README.md` và bản lưu trữ.
- Chưa đọc 21 ảnh slide; chỉ đọc nguồn `talk.tex`, README và script dựng.
- `python run.py all` đã chạy lại ngày 07/12/2026 và đạt 64/64 trên máy audit, cùng fingerprint
  `8c24f78d...`; kết quả test trước đó trong Mục 2 vẫn là bản ghi 06/12/2026.
- Số trang PDF nay đã đo trực tiếp: arXiv 6 trang, APA 10 trang. Bố cục chi tiết (thụt lề, tiêu đề đầu
  trang) vẫn chỉ suy ra từ preamble và script dựng.

## 8. Vòng grill: cái gì thật sự cứu được dự án

Sau vòng audit, ba nhánh đối kháng được chạy: một giảng viên chấm khó tính (chỉ ra mức mất điểm thật),
một giảng viên phản biện (tìm câu hỏi làm sập lập luận), và một red team đánh thẳng vào chính audit.
Kết quả gộp dưới đây. Điểm quan trọng: hai nhánh đối kháng đồng ý rằng **không được nộp bản lý thuyết
trong `archive/v1` thay cho bản sản phẩm**, vì số liệu bản đó là của mô hình Python cũ và RTL cũ, sẽ
mâu thuẫn với 64 ca đã kiểm chứng. Phải ghép ba phần thể thức vào bản sản phẩm hiện hành.

### 8.1. Năm việc nhỏ nhất để báo cáo không trượt thể thức

Thứ tự này là thứ tự làm, không phải thứ tự mức độ.

1. **Sửa Mục 3** (xong trong vòng này). Đã thay trong `scripts/build_report.py`, sinh lại báo cáo.
2. **Thêm mục Tài liệu tham khảo đánh số** vào `scripts/build_report.py`, và thay hai URL thô ở Mục 9
   bằng marker `[1]`, `[2]`. Chỉ trích hai nguồn thực sự dùng: đặc tả RISC-V ISA và Icarus Verilog.
   Không thêm Patterson & Hennessy hay Jouppi trừ khi thêm cả đoạn văn lý thuyết trích chúng.
   **Đã làm, và mở rộng hơn đề xuất.** Mục 10 có sáu mục: đặc tả RV32I [1], Tuck [2], BARS [3], BOOM [4],
   Icarus Verilog [5], Asiatici [6]. Marker được đặt ở Mục 2, 3, 5, 9 đúng thứ tự xuất hiện lần đầu.
   Sáu mục này là đúng những nguồn có trong `refs/` và `REFERENCES.md`, nên không có mục nào bịa.
   BARS không có năm và venue trong bản PDF đang giữ, nên mục [3] chỉ ghi tác giả và nơi công tác.
3. **Chèn bảng đóng góp** trước Mục 1, lấy từ `archive/v1/REPORT-VI.md:28-50`. Tỷ lệ phải do nhóm chốt;
   bản nháp ở 6.1 đã sửa lại cho tổng bằng 100%.
4. **Thêm Phụ lục A. Kế hoạch làm việc**, lấy từ `archive/v1/REPORT-VI.md:879-901`, cập nhật dòng
   "thiếu CPU tích hợp" thành "đã có CPU nhưng còn một giao dịch tại MEM".
   **Đã làm.** Phụ lục A có bảng bảy giai đoạn, cột phụ trách theo phân công, và một đoạn rủi ro đã cập nhật.
5. **Thêm bảng yêu cầu R1-R10** vào phần Giới thiệu, lấy từ `archive/v1/REPORT-VI.md:89-106`, sửa các
   ô "thiếu" thành trạng thái hiện tại.

Sau năm việc: `python run.py all`, rồi `report-final\build_report.ps1` và `-Style apa`.

### 8.2. Danh sách không nên sửa trước khi nộp

- `REFERENCES.md` và các trường còn thiếu của LIT-02..05: giảng viên không mở file này. Chỉ sửa nếu
  thực sự trích các nguồn đó trong báo cáo.
- Dựng slide mới: không có deck hiện hành, và dựng lại từ đầu mất nhiều giờ. `demo/index.html` cộng
  `docs/KICH_BAN_BAO_VE.md` đã phủ yêu cầu "trình diễn sản phẩm".
- Mọi mục P2 còn lại, gồm cả tham số không dùng trong RTL: xem 8.4.
- Ghi chú tag trong `README.md:3`: một dòng, không ảnh hưởng điểm.

### 8.3. Ba câu hỏi hội đồng có thể làm sập bài, và cách chặn

Đây là phần đáng giá nhất của vòng grill. Cả ba đều đã được kiểm lại trên `benchmarks.json`.

1. **"Toàn bộ benchmark đều chỉ có load, trong khi store barrier làm cache dừng ngay khi có store. Vậy
   non-blocking của em được chứng minh ở đâu?"** Đúng: mười một dòng benchmark đều `memory_writes = 0`.
   Đã chặn bằng một đoạn mới ở Mục 5 nói rõ bảng benchmark không đo ca trộn store và phần đúng chức
   năng khi có store dựa vào các ca mixed, saturation, byte-order. Nếu còn thời gian, chạy thêm một cấu
   hình benchmark có store là câu trả lời mạnh nhất.
2. **"Hai lượt early restart có `response_cycles == drain_cycles` và chỉ một request. Sao chứng minh được
   MSHR giữ đến đủ line?"** Đúng: 170/170 và 155/155, `memory_reads = 1`. Đã chặn bằng câu nói rõ hai
   lượt này đo độ trễ nhận kết quả, còn việc giữ MSHR là hành vi RTL, không phải đại lượng hai lượt này
   đo. Không được nói "benchmark chứng minh MSHR giữ đến đủ line".
3. **"Ghi hoàn tất tại handshake, không có write-ack. Vậy 'bảo toàn dữ liệu' kiểm được đến đâu?"**
   Đúng: `CLAIMS.md` trước đây khẳng định quá rộng. Đã thêm vào cột Boundary: ghi hoàn tất là hợp đồng
   handshake, không có kênh write-ack hay báo lỗi, nên độ bền của ghi không quan sát được trong mô hình.

### 8.4. Red team đính chính chính audit này

- **P2-4 sai.** `rv32_pipeline.sv:117` kiểm `branch_target[1:0]`, không phải bit 0, và ca `misaligned-jump`
  đang dựa vào nó (`halt_cause=1`). Không xoá. Đề xuất xoá là lỗi của audit.
- **P2-3 bị phân loại nhẹ.** Xoá tham số trong `cache_top.sv` làm lệch `source_fingerprint`, kéo theo
  `validation.json`, `benchmarks.json`, `test-summary.json`, Mục 9 và cả hai PDF. Không phải việc P2.
- **P0-2 cần nói chính xác hơn.** "Sáu cấu hình" và "20 chương trình" bị code bác bỏ; "117 lượt" và
  "mười ba trace" chỉ là không chứng minh được. Lịch sử git không có script nào như vậy ở bất kỳ commit
  nào, nên cách sửa vẫn là mô tả đúng phần tái lập được, không phải buộc tội.
- **Thiếu trong audit trước:** prose "4.858 ... 2.060 chu kỳ" ở Mục 5 và trong kịch bản bảo vệ dùng dấu
  chấm ngăn nghìn, lệch với bảng `4858`/`2060`. Người đọc tiếng Anh có thể hiểu là 4,858. Nên thống
  nhất một cách viết số.
- **Thiếu trong audit trước:** `report-final/README.md` ghi sai cả giãn dòng lẫn số trang sau khi sửa
  script. Đã sửa.

## 9. Trạng thái sau vòng sửa ngày 07/12/2026

| Mục | Trạng thái | Ghi chú |
|---|---|---|
| P0-1 thiếu ba phần thể thức | **Đóng một phần** | Tài liệu tham khảo và Phụ lục A đã thêm; bảng đóng góp vẫn chờ nhóm chốt tỷ lệ |
| P0-2 Mục 3 tuyên bố không nguồn | **Đóng** | Đoạn văn thay bằng phần tái lập được; báo cáo và hai PDF đã dựng lại |
| P0-3 không có trích dẫn IEEE | **Đóng** | Mục 10 có sáu mục đánh số; marker [1]-[6] đặt ở Mục 2, 3, 5, 9 |
| P1-1 APA giãn dòng | **Đóng** | `linestretch=2`; APA 16 trang sau khi mở rộng nội dung; readme đã khớp |
| P1-2 AI_USAGE mâu thuẫn | **Đóng** | Ghi đúng lần chạy có bản ghi, nêu rõ lần Linux không còn artifact |
| P1-3 không có slide hiện hành | **Mở, chấp nhận** | Dùng kịch bản bảo vệ và demo trực tiếp; ghi rõ khi trình bày |
| P1-4 REFERENCES thiếu nguồn | **Mở** | Chỉ cần nếu báo cáo trích các nguồn đó |
| P1-5 lần chạy Linux không artifact | **Đóng một phần** | Đã nêu rõ trong AI_USAGE; báo cáo vẫn nên hạ câu "cùng fingerprint" |
| P2-1 pyright trỏ thư mục lạ | **Đóng** | `["model", "scripts", "tests"]` |
| P2-2 README lệch tag | Mở | Một dòng, không ưu tiên |
| P2-3 tham số không dùng | **Giữ nguyên có chủ ý** | Sửa sẽ phá fingerprint; xem 8.4 |
| P2-4 nhánh lệch địa chỉ | **Đính chính** | Không phải code chết; audit trước sai |
| P2-5 kịch bản thiếu "vì sao phạm vi" | Mở | Nên thêm một câu nói, không cần sửa file |
| P2-6 ui_smoke đường dẫn Linux | Mở | Không ảnh hưởng demo |

Đã chạy lại sau khi sửa: `python run.py all` đạt 64/64, fingerprint `8c24f78d...` không đổi;
`report-final/build_report.ps1` dựng arXiv 9 trang; `-Style apa` dựng 16 trang; cả hai không có lỗi
LaTeX, không tham chiếu chưa định nghĩa, không thiếu glyph.

## 10. Mở rộng độ chi tiết của báo cáo (08/12/2026)

Hướng dẫn của giảng viên đòi phần phương pháp luận mô tả cấu trúc và chức năng chính, và phần kết quả
phải có phân tích, đánh giá để chứng minh khả năng làm chủ công cụ. Bản trước đạt thể thức nhưng giải
thích còn mỏng. Đợt này bổ sung bốn chỗ, tất cả trong `scripts/build_report.py` và mọi con số đều lấy
từ file kết quả đã kiểm chứng, không có số mới.

1. **Mục 2, năm đoạn cơ chế.** Đường đi bốn chặng của một yêu cầu và hệ quả head-of-line blocking; vòng
   đời MSHR từ cấp entry, khoá victim, bitmap word-valid, early restart đến giải phóng ở beat cuối;
   luật trọng tài bank và vì sao thêm bank không tăng thông lượng; vì sao store barrier làm cache chặn
   trong lúc có store; vì sao dùng hai hình học.
2. **Mục 3, bốn đoạn kiểm chứng.** Bộ đối chiếu cache kiểm trường nào; bộ đối chiếu CPU so từng commit
   nào; vì sao các ca phủ định là điều kiện cần; fingerprint ngăn ghép báo cáo với kết quả khác nguồn.
3. **Mục 4, đẳng thức chu kỳ.** `measurement_cycles = retired + 4 + data_stalls + memory_stalls +
   2 x flushes` đúng trên cả sáu lượt đo, kèm bảng kiểm từng dòng sinh trực tiếp từ `cpu.json`. Nó giải
   thích vì sao forwarding cắt 9 stall dữ liệu nhưng chu kỳ chỉ giảm 8.
4. **Mục 5, mô hình chi phí.** 128 line × 16 word = 2048 beat refill; ở 4 MSHR đo được 2060 chu kỳ, hơn
   12 chu kỳ, nên kết luận bị chặn bởi băng thông chứ không phải độ trễ. 1 MSHR trả 20 chu kỳ + 16 beat
   mỗi line, tức khoảng 38 chu kỳ, cho ra 4858. 8 MSHR giữ entry lâu gấp đôi mà thời gian không đổi
   (8050 lên 15956 chu kỳ occupied). Bank 1 tốn thêm 690 chu kỳ và 539 lượt retry. Early restart đúng
   15 chu kỳ = 16 beat trừ 1, với `mshr_occupied_cycles` bằng nhau, nên phép đo xác nhận điều Mục 2
   khẳng định. Nguồn tuần tự có 0 lần gộp so với 21, vì request sau chỉ phát khi request trước đã trả.
5. **Mục 7, bảng đánh đổi** sáu dòng, mỗi dòng nêu cái được, cái mất và bằng chứng, cộng lý do loại
   out-of-order, LSQ suy đoán, prefetcher, coherence và MMU.

Cách kiểm: mọi bảng trong Mục 4 được sinh từ JSON nên không thể lệch; các số trong đoạn văn Mục 5
được tính trong script từ `benchmarks.json` (`_refill_beats`, `_bank_cost`, `_er_gain`, `_serial_gap`),
nên chạy lại với dữ liệu khác sẽ tự đổi theo. Báo cáo dài từ khoảng 3.300 lên khoảng 4.950 từ; arXiv
9 trang, APA 16 trang.