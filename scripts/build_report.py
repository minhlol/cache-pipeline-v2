"""Regenerate the implementation report from the current measured results."""

from pathlib import Path
import json
from provenance import source_fingerprint

root = Path(__file__).resolve().parents[1]
out = root / "results/verified"
v = json.loads((out / "validation.json").read_text())
cpu = json.loads((out / "cpu-test-summary.json").read_text())
bench = json.loads((out / "benchmarks.json").read_text())
bt = {t["name"]: t for t in bench["tests"]}
_m1, _m4, _m8 = bt["bench-mshr-1"], bt["bench-mshr-4"], bt["bench-mshr-8"]
_b1, _b4 = bt["bench-banks-1"], bt["bench-banks-4"]
_er0, _er1 = bt["bench-early_restart-0"], bt["bench-early_restart-1"]
_ss0, _ss1 = bt["bench-source_serial-0"], bt["bench-source_serial-1"]
_refill_words = _m4["requests"] * _m4["parameters"]["LINE_WORDS"]
_refill_beats = _refill_words
_bw_slack = _m4["response_cycles"] - _refill_beats
_per_line_1mshr = _m1["response_cycles"] / _m1["requests"]
_bank_cost = _b1["response_cycles"] - _b4["response_cycles"]
_bank_pct = 100.0 * _bank_cost / _b4["response_cycles"]
_er_gain = _er0["response_cycles"] - _er1["response_cycles"]
_serial_gap = (_ss1["response_cycles"] - _ss0["response_cycles"]) / (_ss1["requests"] - 1)


def fmt(x, nd=2):
    """Vietnamese decimal comma."""
    return f"{x:.{nd}f}".replace(".", ",")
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
- Tập lệnh số nguyên RV32I được mô tả trong tài liệu kiến trúc: ALU, immediate, load/store byte/halfword/word, nhánh và jump. Tập con này theo đặc tả RV32I [1]. EBREAK là kết thúc demo; chưa có hệ thống đặc quyền/CSR/ngắt.
- Cache có queue giữ đầy đủ request, tầng chọn và lookup, vùng giữ response đến handshake. Response trả đúng thứ tự nhận.
- Nhiều read miss dùng MSHR, gộp cùng line, khóa victim trong khi refill, bitmap word-valid và early restart.
- Arbitration lookup/refill theo bank. Retry khi hết MSHR hoặc victim bị khóa giữ nguyên request.
- Store dùng write-through/write-allocate và barrier theo thứ tự. Đây là phương án đơn giản hóa có chủ ý để bảo đảm dữ liệu, chưa có LSQ suy đoán hoặc store-to-load forwarding.

Các cơ chế trên là biến thể đơn giản của những hướng đã đọc: MSHR và lock-up [2], tranh chấp bank và chi phí đa cổng [3]. Queue load/store của một lõi out-of-order [4] chỉ dùng để đặt ranh giới phạm vi, vì sản phẩm chưa có LSQ.

Đường đi của một yêu cầu có bốn chặng. Yêu cầu vào queue và giữ nguyên we, wdata, byte enable, địa chỉ và id trong suốt vòng đời, nên một lần retry không phải dựng lại trường nào. Tầng S1 chọn yêu cầu ở đầu queue khi tài nguyên cho phép. Tầng S2 so tag và quyết định hit, miss hay gộp. Khi có kết quả, yêu cầu được đánh dấu DONE và nằm trong vùng giữ phản hồi cho tới khi phía nhận nhận. Chỉ đầu queue được trả, nên thứ tự phản hồi trùng thứ tự nhận. Cái giá của tính chất đó là head-of-line blocking: một yêu cầu chậm ở đầu queue chặn các yêu cầu sau, và đây là giới hạn đã nêu ở Mục 7.

Một miss đi qua MSHR. S2 cấp một entry, ghi line và địa chỉ, rồi khoá way đích để yêu cầu khác không cấp lại way đó trong lúc refill. Yêu cầu tới sau cùng line được gộp vào entry và chờ chung một lần refill. Dữ liệu về theo từng word, mỗi word bật một bit trong bitmap word-valid. Khi early restart bật, yêu cầu cần đúng word vừa về được trả ngay. MSHR chỉ được giải phóng ở beat cuối, khi line đủ. Nếu hết MSHR hoặc way đích còn bị khoá, yêu cầu quay lại trạng thái chờ với payload nguyên vẹn và bộ đếm retry tăng.

Trọng tài bank quyết định mỗi chu kỳ ai được dùng mảng. Thiết kế cho phép đồng thời một lookup của S2 và một beat refill, với điều kiện hai bên nằm ở bank khác nhau. Nếu trùng bank, lookup bị chặn và bộ đếm bank stall tăng. Vì mỗi chu kỳ chỉ có một lookup, tăng số bank chỉ giúp khi lookup và refill tranh nhau; nó không làm tăng số yêu cầu phục vụ mỗi chu kỳ.

Nhánh store bị xử lý tuần tự có chủ ý. Yêu cầu store chỉ được chọn khi nó đứng đầu queue, và yêu cầu trẻ hơn không được vượt qua nó. Chế độ write-through bảo đảm mọi line có thể bị đuổi đều sạch, nên không cần đường write-back và không có dirty eviction. Cái giá là store chặn các load phía sau cho tới khi xong, nên trong khoảng thời gian có store, cache hành xử như cache chặn. Báo cáo nêu rõ điều này thay vì gọi sản phẩm là non-blocking cho mọi đường.

Hai hình học phục vụ hai mục đích khác nhau. Cache trong demo CPU nhỏ, 256 B dữ liệu với line 16 B và 2 way, để timeline từng chu kỳ còn đọc được bằng mắt và để chương trình ngắn vẫn tạo được cả hit, miss và gộp. Cache của benchmark lớn hơn, 32 KiB với line 64 B, 4 way, 4 MSHR, queue 32 và 4 bank, để 128 load độc lập thật sự tạo ra nhiều miss đồng thời, đúng điều kiện mà MSHR và bank cần để bộc lộ khác biệt.

Cache của demo CPU có 256 B dữ liệu, line 16 B, 2 way, 4 MSHR. Cache benchmark có 32 KiB, line 64 B, 4 way. Bộ nhớ demo trễ 20 chu kỳ trước khi được phép phát refill. Các số đo không phải thời gian ns hoặc Fmax.

![Hai đường đo: đường CPU kiểm tra từng lệnh với oracle tuần tự; đường cache đo nhiều miss đồng thời từ nguồn trace độc lập.](figures/current/fig-arch.pdf){#fig-arch width=86%}

Sơ đồ hai đường đo cho thấy vì sao phải tách hai đường. Đường CPU chỉ có một giao dịch bộ nhớ tại MEM, nên nó kiểm chứng kiến trúc chứ không tạo được nhiều load outstanding. Đường cache dùng nguồn trace phát liên tiếp khi `ready`, nên quan sát được nhiều MSHR, gộp miss và tranh bank. Hai đường dùng chung cache và bộ nhớ mô phỏng.

## 3. Phương pháp kiểm chứng

Cache được đối chiếu với byte-memory tuần tự độc lập: số request/response chính xác, ID duy nhất, thứ tự, địa chỉ, thao tác, byte enable, dữ liệu, error và backing memory cuối. Testbench kiểm tra payload không đổi khi valid đang chờ ready; không được kết thúc trước khi refill và outstanding request đã hết.

CPU được đối chiếu từng commit với bộ thực thi tuần tự Python: PC, encoding, hành vi ghi thanh ghi và giá trị. Sau khi dừng, kiểm tra 32 thanh ghi, mọi word bộ nhớ thay đổi, số lệnh retired và nguyên nhân dừng. Có thêm chữ ký tính bằng tay và hằng mã máy biết trước. Oracle không mô phỏng timing.

Bộ kiểm tra cũng được thử bằng dữ liệu cố ý sai: mất response, lặp response, đổi thứ tự, sai dữ liệu và timing bất khả thi phải bị từ chối. Kết quả PASS được gắn hash các nguồn RTL/test/oracle/script/program/trace. Toàn bộ mô phỏng chạy trên Icarus Verilog [5].

Bộ kiểm chứng mở rộng nằm ngoài 64 ca mặc định. Các trace kế thừa, workload sinh mới và bốn cấu hình hình học của cache chạy cùng một bộ đối chiếu byte-memory. Mười một cấu hình benchmark một yếu tố thay lần lượt số MSHR, số bank, early restart và cách phát request, cố định mọi tham số còn lại. Mười hai chương trình CPU sinh ngẫu nhiên gồm phép số học, immediate và load/store word, mỗi chương trình 80 lệnh, ở cả hai chế độ forwarding, đều khớp từng commit với oracle. Mọi con số trong mục này tái lập được bằng `python run.py all` và được gắn fingerprint nguồn. Đây là bằng chứng độ mạnh của bộ kiểm tra, không phải chứng nhận coverage đầy đủ.

Bộ đối chiếu cache là một byte-memory tuần tự viết độc lập, không dùng lại mã RTL. Với mỗi giao dịch nó kiểm số request và số response, tính duy nhất của id, thứ tự trả, địa chỉ, thao tác, byte enable, dữ liệu, cờ lỗi và nội dung backing memory sau khi chạy xong. Testbench còn kiểm hai tính chất chỉ đúng khi giao thức đúng: payload không đổi trong lúc valid đang chờ ready, và mô phỏng không được kết thúc khi còn refill hoặc còn request chưa trả.

Bộ đối chiếu CPU chạy song song với RTL và so từng commit. Với mỗi lệnh retired nó so PC, mã máy, thanh ghi đích và giá trị. Sau khi dừng nó so toàn bộ 32 thanh ghi, mọi word bộ nhớ bị thay đổi, số lệnh retired và nguyên nhân dừng. Oracle không mô phỏng thời gian, nên nó kiểm kiến trúc chứ không kiểm pipeline; phần thời gian do CPU RTL tự đo bằng bộ đếm trong testbench.

Giá trị của bộ kiểm chứng nằm ở chỗ nó từ chối được dữ liệu sai. Các ca phủ định gieo mất response, lặp response, đảo thứ tự, sửa dữ liệu và dựng timing bất khả thi, và tất cả phải bị bắt. Một bộ kiểm tra không bao giờ báo sai thì không chứng minh được gì, nên đây là điều kiện cần cho mọi kết luận ở Mục 4 và Mục 5.

Mỗi lần chạy còn sinh fingerprint SHA-256 trên rtl, tests, model, programs, trace và bốn script đo. Builder từ chối ghép báo cáo hoặc demo với kết quả có hash khác, nên không thể trình bày số của một bản nguồn khác với bản đã kiểm.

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
Bốn trường trong file kết quả giải thích được toàn bộ số chu kỳ đo, không cần giả định thêm. Pipeline cần bốn chu kỳ để lấp đầy và thoát. Mỗi stall dữ liệu và mỗi chu kỳ chờ bộ nhớ chiếm đúng một chu kỳ. Mỗi lần flush do nhánh được lấy chặn hai chu kỳ. Với cả sáu lượt đo, đẳng thức sau đúng chính xác, không có phần dư:

`measurement_cycles = retired + 4 + data_stalls + memory_stalls + 2 x flushes`

Bảng dưới kiểm đẳng thức đó trên từng chương trình. Cột "Tổng" là vế phải, cột cuối là số đo được.

| Chương trình | Retired | Lấp đầy | Stall dữ liệu | Stall bộ nhớ | 2 x flush | Tổng | Chu kỳ đo |
|---|---:|---:|---:|---:|---:|---:|---:|
"""
for r in cpu["tests"]:
    if "-fwd-" in r["name"]:
        name, f = r["name"].rsplit("-fwd-", 1)
        total = 4 + r["data_stalls"] + r["memory_stalls"] + 2 * r["flushes"]
        s += f"| {name} (fwd={f}) | {r['retired']} | 4 | {r['data_stalls']} | {r['memory_stalls']} | {2 * r['flushes']} | {r['retired'] + total} | {r['measurement_cycles']} |\n"
s += """
Đẳng thức này dùng để đọc bảng CPI. CPI cao ở đây không đến từ pipeline mà từ hai nguồn chờ: stall dữ liệu do nguy hiểm dữ liệu, và stall bộ nhớ do mỗi truy cập phải chờ mô hình bộ nhớ 20 chu kỳ cộng thời gian phục vụ của cache. Nó cũng giải thích vì sao bật forwarding không cắt đúng số bubble. Ở chuỗi hazard, forwarding chạy 5 lần, stall dữ liệu giảm từ 10 xuống 1, nhưng stall bộ nhớ tăng từ 45 lên 46 vì lịch phát request dịch đi, nên chu kỳ giảm 8 chứ không giảm 9. Ở tổng mảng, 25 lần chuyển tiếp cắt stall dữ liệu từ 50 xuống 8 và chu kỳ giảm 40. Đó là lý do báo cáo không suy toàn bộ chênh lệch tổng bằng số bubble đã bỏ.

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

Trong trace độc lập, 1→4 MSHR giảm thời gian từ 4.858 xuống 2.060 chu kỳ, tỷ số 2,358 lần. 8 MSHR không giảm thêm trong trường hợp này, dù quan sát được 8 MSHR đồng thời. Kết quả phù hợp với việc lợi ích bị giới hạn bởi tài nguyên khác như refill; bộ thí nghiệm này chưa cô lập từng nguyên nhân để kết luận tỷ trọng nút thắt. Một hướng khác là giảm chi phí tra cứu miss thay vì tăng số miss [6], nhưng hướng đó thuộc FPGA và nằm ngoài phạm vi ở đây.

Tăng từ 1 lên 2 bank giảm chu kỳ trong cùng trace; tăng lên 4 không giảm thêm. Early restart giúp workload cùng word nhận kết quả sớm, nhưng không giải phóng MSHR trước khi nhận đủ line. Nguồn chồng lấp hoàn tất nhanh hơn nguồn chỉ có một request đang chờ. Không gọi lượt nguồn tuần tự là một kiến trúc cache không pipeline riêng.

Cả mười một cấu hình benchmark đều chỉ phát load; bảng này không đo ca trộn store, nên phần đúng chức năng khi có store dựa vào các ca mixed, saturation và byte-order chứ không dựa vào bảng. Hai lượt early restart và source_serial chỉ có một request, nên chúng đo độ trễ nhận kết quả của một lần truy cập; việc giữ MSHR đến khi đủ line là hành vi của `rtl/cache_top.sv`, không phải đại lượng mà hai lượt này đo.
"""
s += f"""
Mô hình chi phí đọc trực tiếp từ hình học. Mỗi line có {_m4['parameters']['LINE_WORDS']} word, nên {_m4['requests']} line cần {_refill_beats} beat refill, và bộ nhớ trả tối đa một word mỗi chu kỳ. Ở 4 MSHR, thời gian đo là {_m4['response_cycles']} chu kỳ, chỉ hơn {_refill_beats} beat đúng {_bw_slack} chu kỳ. Nghĩa là lúc này cache bị chặn bởi băng thông refill chứ không bởi độ trễ của từng miss, và thêm MSHR không thể rút ngắn tổng thời gian.

Ở 1 MSHR, mỗi line phải xong trước khi line sau bắt đầu, nên mỗi line trả giá đầy đủ {_m4['parameters']['MEM_LAT']} chu kỳ độ trễ cộng {_m4['parameters']['LINE_WORDS']} beat, tức khoảng {fmt(_per_line_1mshr, 1)} chu kỳ, và {_m1['requests']} line cho {_m1['response_cycles']} chu kỳ. Tỷ số từ 1 lên 4 MSHR là {fmt(_m1['response_cycles'] / _m4['response_cycles'], 3)} lần, và nó đo đúng việc trả độ trễ {_m1['requests']} lần so với gần một lần. Ở 8 MSHR thời gian vẫn là {_m8['response_cycles']} chu kỳ nhưng mshr_occupied_cycles tăng từ {_m4['mshr_occupied_cycles']} lên {_m8['mshr_occupied_cycles']}: entry bị giữ lâu gấp đôi mà thời gian không đổi, đúng dấu hiệu các miss đang xếp hàng trên cùng một dòng refill.

Với bank, 1 bank buộc lookup và refill tranh nhau, thêm {_bank_cost} chu kỳ so với 4 bank, tức {_bank_pct:.0f} phần trăm. Hai bank đã đủ tách hai đường, và 4 bank không thêm gì. Số retry đi cùng chiều, {_b1['retries']} lượt ở 1 bank so với {_b4['retries']} ở 4 bank, vì yêu cầu không được chọn khi bank còn bận thì quay lại queue và thử lại.

Early restart cho chênh lệch đúng {_er_gain} chu kỳ, bằng {_m4['parameters']['LINE_WORDS']} beat trừ 1: word cần dùng là word đầu của line, nên bật early restart trả nó ở beat đầu thay vì beat cuối. mshr_occupied_cycles bằng nhau ở cả hai lượt, {_er0['mshr_occupied_cycles']} chu kỳ, nên phép đo xác nhận luôn điều Mục 2 khẳng định, early restart rút ngắn thời gian tới word đầu và không giải phóng MSHR sớm.

Nguồn tuần tự khác nguồn chồng lấp ở đúng chỗ này. Cùng một trace, nguồn chồng lấp có {_ss0['merges']} lần gộp và {_ss0['hits']} lần hit; nguồn tuần tự có {_ss1['merges']} lần gộp và {_ss1['hits']} lần hit, vì request sau chỉ được phát khi request trước đã trả, lúc đó line đã nằm trong cache. Thời gian tăng từ {_ss0['response_cycles']} lên {_ss1['response_cycles']} chu kỳ, tức mỗi request tuần tự trả thêm khoảng {_serial_gap:.0f} chu kỳ cho vòng handshake.

"""
s += """Định nghĩa: chờ nhận = accept − arrival; phục vụ = complete − accept; đáp ứng = complete − arrival. Các trường timestamp được kiểm tra và luôn thỏa đáp ứng = chờ nhận + phục vụ. Không trộn tổng service của các request chồng lấp với thời gian toàn thí nghiệm.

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

Bảng dưới đặt cạnh nhau cái được và cái mất của từng cơ chế, kèm số đo tương ứng, vì một cơ chế chỉ có nghĩa khi biết nó đổi lấy cái gì.

| Cơ chế | Được gì | Trả giá | Bằng chứng |
|---|---|---|---|
| Nhiều MSHR | Chờ miss giảm từ 4.858 xuống 2.060 chu kỳ | Diện tích, tra cứu, giữ entry lâu hơn | mshr 1/2/4/8 |
| Nhiều bank | Tách lookup khỏi refill, bớt 690 chu kỳ | Trọng tài, dây chọn bank | bank 1/2/4 |
| Early restart | Trả word cần sớm 15 chu kỳ | Bitmap và đường trả sớm | early_restart 0/1 |
| Trả đúng thứ tự | Không mất, không đảo phản hồi | Head-of-line blocking | 30 ca cache |
| Write-through và barrier | Không có dirty eviction, dữ liệu chắc | Store chặn load phía sau | byte-order, mixed |
| Forwarding | Stall dữ liệu từ 10 xuống 1 | Mux và so sánh thêm | sáu lượt CPU |

Ba hướng mở rộng bị loại có lý do, không phải vì thiếu thời gian. Out-of-order và LSQ suy đoán cần bộ kiểm thứ tự bộ nhớ tương ứng; thêm mà không có test thì sản phẩm mất đúng tính chất đang được chứng minh. Prefetcher cần mô hình truy cập để đo độ chính xác và độ phủ, và một prefetcher không đo được thì không thể báo cáo trung thực. Coherence và MMU đổi bài toán sang đa lõi và địa chỉ ảo, vượt phạm vi một bộ điều khiển cache dữ liệu.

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
s += f"- Simulator: `{v['simulator']}` [5]. Python `{v['python']}`.\n- Thời điểm kiểm chứng (UTC): `{v['verified_at']}`.\n- SHA-256 tập nguồn: `{v['source']['sha256']}`.\n"
s += """- Bằng chứng máy đọc: `results/verified/validation.json`, `test-summary.json`, `cpu-test-summary.json`, `benchmarks.json` và các transaction/commit/timeline đi kèm.
- Kiến trúc và giao thức: `docs/GIAO_THUC_VA_KIEN_TRUC.md`.
- Đối chiếu báo cáo cũ: `docs/DOI_CHIEU_BAO_CAO.md`.
- Kịch bản bảo vệ: `docs/KICH_BAN_BAO_VE.md`.
- Tài liệu tham khảo đánh số: Mục 10.

Nhóm cần xác nhận đóng góp, hiểu các thay đổi và đồng bộ báo cáo/slide trước khi nộp. Nhật ký hỗ trợ AI được ghi riêng trong `AI_USAGE.md`.

## 10. Tài liệu tham khảo

[1] RISC-V International, "The RISC-V Instruction Set Manual, Volume I: Unprivileged ISA." [Online]. Available: <https://docs.riscv.org/reference/isa/_attachments/riscv-unprivileged.pdf>

[2] J. Tuck, L. Ceze, and J. Torrellas, "Scalable Cache Miss Handling for High Memory-Level Parallelism," in Proc. 39th IEEE/ACM Int. Symp. Microarchitecture (MICRO), 2006, pp. 409-422, doi: 10.1109/MICRO.2006.44.

[3] J. Fisher-Ogden, "Putting Bank Conflicts Behind BARS," University of California, San Diego. [Online]. Available: <https://cseweb.ucsd.edu/~jfisherogden/bars.pdf>

[4] RISC-V BOOM, "Load/Store Unit," BOOM Documentation. [Online]. Available: <https://docs.boom-core.org>

[5] Icarus Verilog, "Icarus Verilog documentation." [Online]. Available: <https://steveicarus.github.io/iverilog/usage/installation.html>

[6] M. Asiatici and P. Ienne, "Request, Coalesce, Serve, and Forget: Miss-Optimized Memory Systems for Bandwidth-Bound Cache-Unfriendly Applications on FPGAs," ACM Trans. Reconfigurable Technol. Syst., vol. 15, no. 2, 2021.

## Phụ lục A. Kế hoạch làm việc của nhóm

Kế hoạch xếp theo thứ tự công việc và đầu ra, vì tài liệu phân công giữa kỳ không nêu ngày hoàn thành. Cột phụ trách giữ theo phân công đã thống nhất.

| Giai đoạn | Công việc và đầu ra | Phụ trách |
|---|---|---|
| 1. Nền tảng | Thống nhất ví dụ pipeline, các nhóm hazard, thuật ngữ dùng chung | Đăng |
| 2. Giải pháp phía lõi | Chuyển tiếp, stall/interlock, dự đoán nhánh, giới hạn pipeline đơn giản | Vũ Anh |
| 3. Cache pipeline | Tổ chức cache, phân bank, MSHR, giả định thiết kế | Huy, Thái |
| 4. Hiện thực và oracle | RTL cache/CPU, oracle kiến trúc, testbench, 64 ca | Minh chủ trì; cả nhóm phản biện |
| 5. Thực nghiệm | 11 cấu hình benchmark, đo CPI sáu lượt, đối chiếu backing memory | Minh chủ trì; cả nhóm |
| 6. Biên tập | Ghép phần, soát trích dẫn, định dạng APA và IEEE | Minh điều phối; cả nhóm rà |
| 7. Thuyết trình | Bối cảnh, bài toán, giải pháp, lý do phạm vi, demo trực tiếp | Cả nhóm |

Rủi ro đã nhận diện: kết quả RTL và mô hình cũ không tương đương theo chu kỳ, nên hai lớp kết quả được báo cáo riêng; thiếu tổng hợp FPGA và timing, nên không đưa ra Fmax hay diện tích; CPU chỉ giữ một giao dịch tại MEM, nên khả năng nhiều miss được đánh giá bằng nguồn trace riêng.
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
