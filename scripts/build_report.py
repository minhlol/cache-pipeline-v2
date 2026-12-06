"""Regenerate the implementation report from the current measured results."""

from pathlib import Path
import json
from provenance import source_fingerprint

root = Path(__file__).resolve().parents[1]
out = root / "results/verified"
v = json.loads((out / "validation.json").read_text())
cpu = json.loads((out / "cpu-test-summary.json").read_text())
bench = json.loads((out / "benchmarks.json").read_text())
if v["source"] != source_fingerprint() or bench["fingerprint"] != v["source"]:
    raise RuntimeError("Source/result mismatch; run python run.py all")

s = """# Báo cáo kỹ thuật bản sản phẩm trình diễn

**Đề tài:** Cache pipeline và phòng ngừa xung đột trong vi xử lý hiện đại.

**Nhóm:** 05. **Bản cập nhật code:** 06/12/2026.

**Repository nền:** minhlol/cache-pipeline-v2, commit `640c397dc81ccb725ddf8713e56c21737a780f5b`.

Tài liệu này mô tả phần code và kết quả của bản triển khai hiện tại. Báo cáo lý thuyết dài, bảng đóng góp, slide và PDF trước đó được giữ trong `archive/v1/`. Tài liệu này không tự thay bảng đóng góp hoặc các file Word/PDF đã nộp của nhóm; hướng dẫn đồng bộ nằm trong `docs/DOI_CHIEU_BAO_CAO.md`.

## 1. Mục tiêu

Sản phẩm cần làm rõ hai vấn đề: một lệnh trong pipeline CPU bị chậm do phụ thuộc dữ liệu/điều khiển như thế nào, và một giao dịch trong cache bị chậm do miss, bank, MSHR hay backpressure như thế nào. Để kiểm chứng, nhóm phải quan sát được từng chu kỳ và đối chiếu dữ liệu cuối, không chỉ dựa vào log có chữ PASS.

Lõi CPU in-order năm tầng giải quyết bài toán thứ nhất. Nguồn trace độc lập gửi nhiều request vào cache giải quyết bài toán thứ hai. Việc tách hai đường đo là cần thiết vì lõi hiện tại chờ một request tại MEM, chưa có cơ chế CPU phát nhiều load outstanding.

## 2. Thiết kế đã hiện thực

- CPU IF–ID–EX–MEM–WB, forwarding EX/MEM và MEM/WB, WB→ID bypass, interlock load-use, stall bộ nhớ và flush khi đổi hướng tại EX.
- Tập lệnh số nguyên RV32I được mô tả trong tài liệu kiến trúc: ALU, immediate, load/store byte/halfword/word, nhánh và jump. EBREAK là kết thúc demo; chưa có hệ thống đặc quyền/CSR/ngắt.
- Cache có queue giữ đầy đủ request, tầng chọn và lookup, vùng giữ response đến handshake. Response trả đúng thứ tự nhận.
- Nhiều read miss dùng MSHR, gộp cùng line, khóa victim trong khi refill, bitmap word-valid và early restart.
- Arbitration lookup/refill theo bank. Retry khi hết MSHR hoặc victim bị khóa giữ nguyên request.
- Store dùng write-through/write-allocate và barrier theo thứ tự. Đây là phương án đơn giản hóa có chủ ý để bảo đảm dữ liệu, chưa có LSQ suy đoán hoặc store-to-load forwarding.

Cache của demo CPU có 256 B dữ liệu, line 16 B, 2 way, 4 MSHR. Cache benchmark có 32 KiB, line 64 B, 4 way. Bộ nhớ demo trễ 20 chu kỳ trước khi được phép phát refill. Các số đo không phải thời gian ns hoặc Fmax.

![Hai đường đo: đường CPU kiểm tra từng lệnh với oracle tuần tự; đường cache đo nhiều miss đồng thời từ nguồn trace độc lập.](figures/current/fig-arch.pdf){#fig-arch width=86%}

Sơ đồ hai đường đo cho thấy vì sao phải tách hai đường. Đường CPU chỉ có một giao dịch bộ nhớ tại MEM, nên nó kiểm chứng kiến trúc chứ không tạo được nhiều load outstanding. Đường cache dùng nguồn trace phát liên tiếp khi `ready`, nên quan sát được nhiều MSHR, gộp miss và tranh bank. Hai đường dùng chung cache và bộ nhớ mô phỏng.

## 3. Phương pháp kiểm chứng

Cache được đối chiếu với byte-memory tuần tự độc lập: số request/response chính xác, ID duy nhất, thứ tự, địa chỉ, thao tác, byte enable, dữ liệu, error và backing memory cuối. Testbench kiểm tra payload không đổi khi valid đang chờ ready; không được kết thúc trước khi refill và outstanding request đã hết.

CPU được đối chiếu từng commit với bộ thực thi tuần tự Python: PC, encoding, hành vi ghi thanh ghi và giá trị. Sau khi dừng, kiểm tra 32 thanh ghi, mọi word bộ nhớ thay đổi, số lệnh retired và nguyên nhân dừng. Có thêm chữ ký tính bằng tay và hằng mã máy biết trước. Oracle không mô phỏng timing.

Bộ kiểm tra cũng được thử bằng dữ liệu cố ý sai: mất response, lặp response, đổi thứ tự, sai dữ liệu và timing bất khả thi phải bị từ chối. Kết quả PASS được gắn hash các nguồn RTL/test/oracle/script/program/trace.

Ba lớp kiểm chứng bổ sung nằm ngoài 64 ca mặc định. Thứ nhất, kiểm thử đột biến gieo lỗi vào bản sao RTL và xác nhận testbench bắt được: bỏ qua byte enable, hỏng early restart, bỏ backpressure của queue, cấp lại way đang refill, và hai MSHR cùng một line đều bị phát hiện. Hai lỗi cuối trước đây không có assertion nên chỉ một trong mười ba trace bắt được; nay chúng được khẳng định trực tiếp trong RTL. Thứ hai, kiểm thử vi sai chạy 117 lượt cache với dữ liệu ngẫu nhiên (có store, byte enable ngẫu nhiên, địa chỉ cụm và rải) trên sáu cấu hình hình học, tất cả khớp oracle. Thứ ba, 20 chương trình CPU sinh ngẫu nhiên có vòng lặp, đủ sáu điều kiện nhánh, JAL/JALR và truy cập byte/halfword, ở cả hai chế độ forwarding, đều khớp từng commit với oracle. Đây là bằng chứng độ mạnh của bộ kiểm tra, không phải chứng nhận coverage đầy đủ.

| Nhóm | Số ca/lượt | Nội dung |
|---|---:|---|
| Cache | 30 | 10 hồi quy, reset, 7 trace kế thừa, 8 workload mới, 4 geometry |
| CPU | 26 | 6 demo bật/tắt forwarding, 7 directed, 12 random, 1 data-port fault |
| Oracle | 8 | Kiểm tra chính bộ đối chiếu và một số encoding/chữ ký |
| Tổng | 64 | Tất cả đã đạt trong môi trường ghi dưới đây |

Không diễn giải số lượng test thành phần trăm coverage. Chưa có formal proof, coverage closure hoặc chứng nhận ISA chính thức.

## 4. Kết quả CPU

`measurement_cycles = last_commit_cycle + 1`, từ fetch đầu tiên đến commit cuối; `CPI = measurement_cycles / retired`. Cửa sổ bao gồm startup pipeline, không tính EBREAK là lệnh retired. Trường `cycles` thô tính đến khi dừng có thể dài hơn và không dùng trong bảng CPI.

| Chương trình | Forwarding | Lệnh retired | Chu kỳ đo | CPI | Stall dữ liệu | Stall bộ nhớ |
|---|---:|---:|---:|---:|---:|---:|
"""
for r in cpu["tests"]:
    if "-fwd-" in r["name"]:
        name, f = r["name"].rsplit("-fwd-", 1)
        s += f"| {name} | {f} | {r['retired']} | {r['measurement_cycles']} | {r['cpi']:.3f} | {r['data_stalls']} | {r['memory_stalls']} |\n"
s += """
Chuỗi hazard cho kết quả x1=7, x3=12, x5=0, nhánh lấy và x11=42. Lệnh ghi ở đường sai không tác động bộ nhớ. Tổng mảng 1..8 cho x5=36; chương trình byte/halfword cho word cuối `0xffee8044`.

Forwarding giảm số stall dữ liệu ở cả ba ví dụ. Chương trình vẫn có cache miss, protocol latency và startup; CPI không gần 1 là điều có thể dự kiến. Cùng seed backpressure nhưng lịch request khác nhau có thể làm số stall bộ nhớ lệch; không suy luận toàn bộ chênh lệch tổng bằng đúng số bubble đã loại bỏ.

## 5. Kết quả cache trên RTL

Mỗi nhóm thay một yếu tố. Cơ sở: 128 set × 4 way × 64 B, 4 MSHR, queue 32, 4 bank, early restart bật, memory latency 20, không backpressure ngẫu nhiên, refill line liên tục, tối đa một word mỗi chu kỳ.

MSHR/bank dùng 128 load tới các line độc lập. Early restart/nguồn tuần tự dùng 128 load lặp lại cùng word. “Nguồn tuần tự” chỉ thay cách phát request của testbench.

| Tham số | Giá trị | Phản hồi cuối (ck) | Drain xong (ck) | MSHR tối đa | Chờ nhận TB | Phục vụ TB | Đáp ứng TB |
|---|---:|---:|---:|---:|---:|---:|---:|
"""
for r in bench["tests"]:
    s += f"| {r['axis']} | {r['value']} | {r['response_cycles']} | {r['drain_cycles']} | {r['max_mshr']} | {r['mean_wait']:.2f} | {r['mean_service']:.2f} | {r['mean_response']:.2f} |\n"
s += """
![Chu kỳ tới phản hồi cuối theo số MSHR và số bank, đọc từ kết quả RTL đã kiểm chứng.](figures/current/fig-results.pdf){#fig-results width=92%}

Trong trace độc lập, 1→4 MSHR giảm thời gian từ 4.858 xuống 2.060 chu kỳ, tỷ số 2,358 lần. 8 MSHR không giảm thêm trong trường hợp này, dù quan sát được 8 MSHR đồng thời. Kết quả phù hợp với việc lợi ích bị giới hạn bởi tài nguyên khác như refill; bộ thí nghiệm này chưa cô lập từng nguyên nhân để kết luận tỷ trọng nút thắt.

Tăng từ 1 lên 2 bank giảm chu kỳ trong cùng trace; tăng lên 4 không giảm thêm. Early restart giúp workload cùng word nhận kết quả sớm, nhưng không giải phóng MSHR trước khi nhận đủ line. Nguồn chồng lấp hoàn tất nhanh hơn nguồn chỉ có một request đang chờ. Không gọi lượt nguồn tuần tự là một kiến trúc cache không pipeline riêng.

Định nghĩa: chờ nhận = accept − arrival; phục vụ = complete − accept; đáp ứng = complete − arrival. Các trường timestamp được kiểm tra và luôn thỏa đáp ứng = chờ nhận + phục vụ. Không trộn tổng service của các request chồng lấp với thời gian toàn thí nghiệm.

## 6. Cách trình diễn và tái hiện

```console
python run.py doctor
python run.py all
```

Mở `demo/index.html`. Mục Pipeline CPU cho chọn chương trình, bật/tắt forwarding, bước từng chu kỳ, nhảy tới stall/flush và xem thanh ghi. Mục Thí nghiệm cache có bảng/biểu đồ từ JSON RTL, tải CSV. Mục Kiểm chứng có danh sách test, công cụ và fingerprint nguồn.

Giao diện là bản phát lại trace đã kiểm chứng, không giả lập HDL bên trong JavaScript. Đổi nguồn phải chạy lại; builder từ chối dùng kết quả có hash khác. Log, VCD và hex được sinh trong `build/verified/`; dữ liệu lưu trong `results/verified/`.

## 7. Đánh giá và giới hạn

Sản phẩm hiện đủ thành phần cho một buổi minh họa môn học: mã chạy, chương trình có kết quả tính tay, phản hồi trực quan từng chu kỳ, phép đo có điều kiện cố định và bộ kiểm chứng có khả năng phát hiện sai dữ liệu. Các đường mất request/response, sai store và eviction của bản cũ đã được xử lý bằng kiến trúc mới trong những ca kiểm tra đã nêu.

Giới hạn cần trình bày: CPU đơn phát in-order; store tuần tự; cache response in-order có thể bị head-of-line blocking; không có OoO, LSQ suy đoán, prefetcher, coherence, MMU hoặc trap đầy đủ. Memory write commit tại handshake là contract môi trường demo, muốn nối bus thực cần adapter. Reset phải hủy pending ở cả hai phía.

Chưa chạy FPGA, synthesis/place-and-route, đo Fmax/diện tích/năng lượng. Bộ kiểm chứng đã chạy lại trên Windows native (Python 3.14.0, Icarus Verilog 14.0) và cho cùng fingerprint nguồn cùng 64/64 ca đạt như lần chạy Linux; kết quả sinh ra giống từng byte sau khi chuẩn hóa xuống dòng. Kết quả mô phỏng đạt không thay thế các bước xác minh phần cứng.

## 8. Khác biệt so với bản lưu trữ và xử lý khuyết điểm cũ

Bản hiện hành thay kiến trúc cache và bộ kiểm chứng, không vá từng module cũ. Bảng dưới nối mỗi khuyết điểm đã nêu ở bản lưu trữ với cơ chế thay thế và phép kiểm chứng tương ứng. Danh sách đầy đủ nằm trong `KNOWN-DEFECTS.md`.

| Khuyết điểm bản cũ | Cách xử lý hiện hành | Phép kiểm |
|---|---|---|
| R1 mất response khi CPU chưa ready | Chốt DONE trong queue đến handshake | regression-1, backpressure ngẫu nhiên |
| R2 mất memory request khi memory chưa ready | Output memory đăng ký, giữ payload | regression-2, assertion |
| R3 store gộp miss không được áp đúng | Store barrier đợi refill, không gộp store vào read miss | regression-3, byte-order |
| R4 replay store thành load | Queue giữ nguyên we/wdata/be/id suốt vòng đời | regression-4, saturation |
| R5 load sau store nhận dữ liệu cũ | Store tuần tự, write-through xong trước response | regression-5 và -9, chương trình CPU byte |
| R6 store payload sai ở entry khác 0 | Không còn đường store phụ thuộc entry 0; payload chốt tại queue | regression-6 |
| R7 mất dữ liệu sau eviction | Write-through, đối chiếu toàn bộ backing memory | regression-7, random/geometry |
| Kết thúc đo ở phản hồi đầu khi line còn refill | Tách `response_cycles` và `drain_cycles`; MSHR giữ đến đủ line | early_restart, geometry-full-line |
| Bộ so khớp bỏ sót mất/lặp giao dịch | Kiểm số lượng chính xác, ID duy nhất, thứ tự, dữ liệu | `tests/test_oracles.py` |
| Nhầm queue wait với service latency | Ghi arrival/accept/complete riêng, kiểm tra quan hệ cộng | `test_metric_decomposition` |
| Số liệu mô hình Python không mô tả RTL | Bỏ mô hình chu kỳ khỏi đường đo; benchmark chạy RTL | `benchmark.py` và fingerprint |

Bốn lỗi riêng của quá trình kiểm chứng cũng đã sửa và ghi lại. Một, kết quả sinh ra trên Windows khác bản đã commit vì C stdio và Python ghi xuống dòng CRLF; nay mọi đầu ra văn bản được ghi LF, hash giao dịch tính trên byte đã chuẩn hóa, nên một lần chạy lại không còn làm lệch bản ghi. Hai, oracle CPU báo `halt_cause=1` khi chương trình không có EBREAK trong khi RTL báo 0 vì ROM được đổ đầy EBREAK; oracle nay mô hình đúng ROM đó. Ba và bốn, hai bất biến thiết kế (không cấp lại way đang refill, không có hai MSHR cùng line) trước đây không được khẳng định; nay chúng là assertion trong `rtl/cache_top.sv`.

## 9. Bằng chứng và tài liệu

"""
s += f"- Simulator: `{v['simulator']}`. Python `{v['python']}`.\n- Thời điểm kiểm chứng (UTC): `{v['verified_at']}`.\n- SHA-256 tập nguồn: `{v['source']['sha256']}`.\n"
s += """- Bằng chứng máy đọc: `results/verified/validation.json`, `test-summary.json`, `cpu-test-summary.json`, `benchmarks.json` và các transaction/commit/timeline đi kèm.
- Kiến trúc và giao thức: `docs/GIAO_THUC_VA_KIEN_TRUC.md`.
- Đối chiếu báo cáo cũ: `docs/DOI_CHIEU_BAO_CAO.md`.
- Kịch bản bảo vệ: `docs/KICH_BAN_BAO_VE.md`.
- RISC-V ISA: https://docs.riscv.org/reference/isa/_attachments/riscv-unprivileged.pdf
- Icarus Verilog: https://steveicarus.github.io/iverilog/usage/installation.html

Nhóm cần xác nhận đóng góp, hiểu các thay đổi và đồng bộ báo cáo/slide trước khi nộp. Nhật ký hỗ trợ AI được ghi riêng trong `AI_USAGE.md`.
"""
(root / "REPORT-VI.md").write_text(s, encoding="utf-8", newline="\n")
(root / "REPORT.md").write_text(
    "# Current implementation report\n\nSee [REPORT-VI.md](REPORT-VI.md) for the measured, verified implementation. Previous reports are preserved in `archive/v1/`.\n",
    encoding="utf-8",
    newline="\n",
)
(root / "results.md").write_text(
    "# Kết quả hiện hành\n\nXem bảng kết quả CPU/cache trong [REPORT-VI.md](REPORT-VI.md), dữ liệu gốc trong `results/verified/`, và giao diện `demo/index.html`. Chạy lại bằng `python run.py all`.\n\nSố liệu Python và EXP-002 cũ đã chuyển sang `archive/v1/results/`.\n",
    encoding="utf-8",
    newline="\n",
)
