---
title: "Pipeline hóa cache và phòng tránh hazard trong bộ xử lý pipeline"
subtitle: "Báo cáo môn học Kiến trúc máy tính, Nhóm 05"
author:
  - "Đăng"
  - "Vũ Anh"
  - "Huy"
  - "Thái"
  - "Minh"
date: "05/12/2026"
lang: vi-VN
geometry: margin=1in
fontsize: 12pt
linestretch: 2
mainfont: "Times New Roman"
colorlinks: false
toc: true
toc-depth: 2
header-includes:
  - \usepackage{microtype}
  - \setlength{\emergencystretch}{3em}
  - \usepackage{etoolbox}
  - \AtBeginEnvironment{longtable}{\small\singlespacing}
  - \usepackage{xurl}
  - \graphicspath{{../}{../figures/}}
---

# Đóng góp của các thành viên {#contributions .unnumbered}

Bảng dưới đây xếp đóng góp từ cao xuống thấp, tổng bằng 100%. Cột bằng chứng ghi khối lượng đã bàn giao, đếm được trong bản nháp từng phần và trong báo cáo này; tỷ lệ là quyết định của nhóm, không phải số giờ làm việc và không phải điểm số. Ba phần đứng đầu chiếm phần lớn khối lượng vì mỗi phần trong số đó vừa viết nội dung gốc vừa gánh việc dùng chung: Minh ghép bản cuối, dựng mô hình, script và slide; Đăng giữ phần lý thuyết dài nhất; Huy giữ phần cache mà Mục \ref{sec-cache-org}–\ref{sec-banking} dựa vào.

| Thành viên | Tỷ lệ | Phần đã bàn giao | Bằng chứng định lượng |
|:-----------|-------:|:-------------------------------------|:-----------------------------------------|
| Minh | 30% | Tích hợp và biên tập; mở đầu, phân tích CPI, bàn luận, kết luận, tài liệu tham khảo, phụ lục; mô hình, script, hình vẽ, slide | Bản báo cáo này; mô hình 27 KB và 8 script; 4 hình; bộ so khớp EXP-002; slide 24 trang; chạy đối chiếu cả bảy chuỗi |
| Đăng | 24% | Nguyên lý pipeline, ba nhóm hazard, thuật ngữ; nguồn cho Chương \ref{sec-background} | 12 trang, Mục \ref{sec-pipeline}–\ref{sec-schedule}, 2 hình, 7 bảng, 2 nguồn |
| Huy | 20% | Cache cơ bản, AMAT, cache pipeline, chia bank; nền cho Mục \ref{sec-cache-org}–\ref{sec-nonblocking} | 3 trang đặc, Mục \ref{sec-cache-org}–\ref{sec-banking}, 1 hình, 2 bảng |
| Thái | 13% | Cache không chặn, MSHR, hazard bộ nhớ, nạp trước | 5 trang, Mục \ref{sec-nonblocking}–\ref{sec-glossary}, 3 hình, 1 bảng, 5 nguồn |
| Vũ Anh | 13% | Phòng tránh hazard trong lõi | 6 tiểu mục, 4 hình, 2 bảng, 5 nguồn IEEE; khoảng một nửa trùng nội dung với phần của Đăng nên phần độc lập nhỏ hơn số trang |

Hai phần cuối có khối lượng đáng kể nhưng phần lớn nội dung hoặc trùng với phần khác, hoặc nằm ngoài phạm vi được đo: điều khiển hazard trong lõi đã có trong phần của Đăng, còn hàng đợi load/store và nạp trước chưa được cài trong RTL. Tỷ lệ phản ánh đóng góp cho báo cáo cuối, không phải nỗ lực đọc tài liệu.

Hai điều bảng này không nói: nó không xếp hạng chất lượng chuyên môn của từng phần, và nó không thay cho việc nhóm xác nhận lại tỷ lệ trước khi nộp. Tỷ lệ được chốt theo khối lượng bàn giao tính đến ngày 05/12/2026.

# Tóm tắt {#abstract .unnumbered}

Báo cáo phân tích hai nguồn cản trở khác nhau nhưng liên quan tới nhau trong một bộ xử lý có pipeline: hazard của pipeline lệnh, và các giới hạn tài nguyên bên trong cache khi cache được pipeline hóa. Phần nền tảng trình bày pipeline năm tầng, ba nhóm hazard, chuyển tiếp dữ liệu, nút thắt load-use, dự đoán nhánh, tổ chức cache, AMAT, cache không chặn, MSHR và chia bank. Phần phân tích tách hazard của lõi khỏi hazard của bộ điều khiển cache: va chạm cổng tag/dữ liệu, tranh bank, gộp miss, phụ thuộc dữ liệu, và điều kiện bảo toàn giao dịch.

Nhóm đã cài đặt một bộ điều khiển cache ba tầng bằng SystemVerilog gồm sáu module, một mô hình chu kỳ bằng Python, và một giao thức đối chiếu hai hiện thực. Kết quả định lượng từ các sweep mô hình Python được trình bày riêng với kiểm tra chức năng của hai demo SystemVerilog; chưa có kiến trúc CPU-cache tích hợp, nên không có CPI, tần số, diện tích hay năng lượng đo được. Báo cáo chỉ đưa ra một ước lượng CPI dựa trên chi phí cache đo được và một thành phần lệnh giả định, với giả định ghi rõ.

Phép đối chiếu mô hình-RTL trên bảy chuỗi (112 yêu cầu) khớp mọi kiểm tra chức năng ở ba chuỗi và có sai khác trạng thái ở bốn chuỗi; các giải thích từ đọc mã chưa được xác minh bằng can thiệp. Một lần rà soát độc lập sau đó tìm thêm bảy khiếm khuyết RTL và bảy khiếm khuyết phép đo, được liệt kê cùng vị trí trong Phụ lục \ref{appendix-defects}. Vì chưa sửa, không kết luận nào ở đây dựa trên tính đúng đắn của RTL.

# Giới thiệu và phạm vi đề tài {#sec-intro}

## Bối cảnh và vấn đề đặt ra {#sec-context}

Pipeline cho phép nhiều lệnh cùng tiến qua các tầng xử lý, nhưng hiệu quả của nó phụ thuộc vào khả năng cung cấp lệnh và dữ liệu. Một lõi ở 3 GHz có chu kỳ khoảng 0,33 ns, trong khi một lần truy cập DRAM mất 60–100 ns, tức 180–300 chu kỳ [1]. Khoảng cách đó không lấp được bằng cách làm CPU nhanh hơn. Khi một load chưa nhận được dữ liệu từ cache, lệnh phụ thuộc phải chờ; nếu bộ điều khiển cache còn ngừng tiếp nhận mọi yêu cầu trong thời gian miss, những truy cập độc lập cũng bị trì hoãn.

Đề tài tập trung vào ba nguồn cản trở: tranh chấp cổng đọc/ghi và bank; phụ thuộc giữa các truy cập; giới hạn tài nguyên theo dõi miss. Pipeline, MSHR, gộp miss, replay và chia bank giải quyết những phần khác nhau của bài toán này. Một cơ chế có thể giảm thời gian chờ ở một vị trí nhưng chuyển áp lực sang hàng đợi, đường refill hoặc cổng trả kết quả.

Báo cáo phân biệt pipeline CPU với pipeline cache. Pipeline CPU xử lý lệnh và các phụ thuộc kiến trúc; pipeline cache xử lý yêu cầu bộ nhớ và trạng thái của cache line. Cả hai tương tác qua giao diện yêu cầu–phản hồi, nhưng đạt một yêu cầu cache mỗi chu kỳ không đồng nghĩa CPU đạt một lệnh mỗi chu kỳ.

## Mục tiêu và câu hỏi đánh giá {#sec-goals}

Mục tiêu là giải thích nguyên lý cache pipeline, xác định các xung đột, đề xuất tổ chức bộ điều khiển, và đánh giá các cơ chế trên những tình huống có kiểm soát. Bốn câu hỏi dẫn dắt phần phân tích:

- Pipeline cải thiện thông lượng trong điều kiện nào, và khác gì với giảm độ trễ của một yêu cầu?
- Số MSHR, khả năng gộp miss và băng thông refill cùng giới hạn mức song song như thế nào?
- Replay và chia bank giảm chờ trong trường hợp nào; khi nào chúng không làm giảm tổng thời gian?
- Những tính chất nào phải được kiểm tra để kết quả đúng về dữ liệu, số lượng phản hồi và thứ tự truy cập?

Đối với phần cài đặt, yêu cầu quan trọng nhất là bảo toàn giao dịch: mỗi yêu cầu đã được nhận phải được theo dõi cho tới khi có phản hồi hợp lệ hoặc bị hủy theo một giao thức đã xác định. Tăng thông lượng chỉ có ý nghĩa sau khi yêu cầu này được đáp ứng.

## Phạm vi thiết kế và nguồn bằng chứng {#sec-scope}

Phạm vi là bộ điều khiển cache dữ liệu phục vụ một nguồn yêu cầu, dùng ví dụ CPU RISC-V năm tầng để giải thích tác động của độ trễ bộ nhớ. Báo cáo không hiện thực một lõi CPU hoàn chỉnh, không đánh giá IPC của chương trình, không triển khai coherence đa lõi, prefetcher phần cứng, TLB hay ngoại lệ chính xác. Các cơ chế đó chỉ được nhắc tới khi cần xác định ranh giới thiết kế.

Bảng \ref{tab:evidence} phân loại nội dung theo loại căn cứ, vì ba loại bằng chứng trong báo cáo này không thay thế được cho nhau: hiểu biết lý thuyết, mô tả kiến trúc, số liệu mô hình, và hành vi RTL đã chạy.

| Loại nội dung | Căn cứ hiện có | Cách sử dụng trong báo cáo |
|---|---|---|
| Lý thuyết và công thức | Giáo trình, tài liệu giảng dạy, bài báo đã tra cứu | Giải thích, nêu rõ giả định, không dùng làm số đo |
| Kiến trúc đề xuất | Sơ đồ và mô tả của nhóm | Chuẩn hóa thành yêu cầu thiết kế; không coi là bằng chứng RTL đã làm đủ |
| Hiệu năng mô hình Python | `results/*.json`, `results/compare/` | Số đo của mô hình; tính lại tỷ lệ; không phải CPI của CPU |
| Chức năng RTL | Log demo A–G, log interlock, bản ghi EXP-002 | Kết quả đã chạy; giới hạn bởi những gì testbench chạm tới |
| Khiếm khuyết đã biết | Rà soát độc lập, đối chiếu mã nguồn | Danh sách mở ở Phụ lục \ref{appendix-defects} |

: Phạm vi bằng chứng sử dụng trong báo cáo {#tab:evidence}

## Yêu cầu chức năng và tiêu chí chấp nhận {#sec-requirements}

Mười yêu cầu dưới đây là tiêu chí đánh giá thiết kế, không phải mô tả những gì đã xong. Cột phép kiểm chỉ ra bằng chứng tương ứng ở Chương \ref{sec-implementation}; ô ghi "thiếu" nghĩa là chưa có phép kiểm nào chạm tới yêu cầu đó.

| Mã | Yêu cầu | Phép kiểm tương ứng |
|---|---|---|
| R1 | Mỗi yêu cầu đã nhận có đúng một phản hồi | Accounting, identity trong EXP-002; thiếu kiểm tra khi `cpu_rsp_ready` thấp |
| R2 | Không mất yêu cầu bộ nhớ khi phía nhận chưa sẵn sàng | Thiếu; xem khiếm khuyết R2 |
| R3 | Store không mất dữ liệu qua gộp miss hoặc replay | Demo D, F, G; thiếu ca merge và replay |
| R4 | Không cấp hai entry MSHR cho cùng một line | Đếm MSHR trong EXP-002; chưa có assertion |
| R5 | Không đọc từ chưa có dữ liệu hợp lệ | Bit `word_v`; thiếu test cho từ chưa về |
| R6 | Không thay way đang được nạp hoặc đang được tham chiếu | Thiếu; xem khiếm khuyết R6 |
| R7 | Hàng đợi không tràn và không trả sai thứ tự | Đếm `rspq_cnt`, `rq_full`; chưa có test đầy hàng đợi |
| R8 | Mọi yêu cầu có phản hồi khi bộ nhớ trả lời hữu hạn | Giả định liveness; chưa chứng minh |
| R9 | Kết quả trả về đúng dữ liệu theo từng byte | Scoreboard demo; chưa phủ mọi giao dịch |
| R10 | Chính sách ghi được công bố và không mất dữ liệu khi thay line | Thiếu; xem khiếm khuyết R7 |

: Yêu cầu của bộ điều khiển và phép kiểm tương ứng {#tab:requirements}

# Nền tảng: pipeline của vi xử lý và kiến trúc cache {#sec-background}

## Pipeline năm tầng, thông lượng và độ trễ {#sec-pipeline}

Một pipeline cổ điển chia việc thực thi lệnh thành năm tầng: nạp lệnh (IF), giải mã và đọc thanh ghi (ID), thực thi (EX), truy cập bộ nhớ (MEM) và ghi kết quả (WB) [1], [2]. Mỗi tầng làm một việc trong một chu kỳ và có thanh ghi ở giữa. Nhờ vậy, mỗi chu kỳ một lệnh mới được nhận thay vì phải đợi lệnh trước xong.

Ba đại lượng phải tách rời:

- **Độ trễ (latency)** của một lệnh là số chu kỳ từ lúc vào IF tới lúc xong WB. Với pipeline năm tầng, con số này là năm chu kỳ, không phải một.
- **Khoảng cách khởi phát (initiation interval)** là số chu kỳ giữa hai lần nhận lệnh liên tiếp. Trong điều kiện lý tưởng, nó bằng một.
- **Thông lượng (throughput)** là số lệnh hoàn tất mỗi chu kỳ, xấp xỉ nghịch đảo của khoảng cách khởi phát khi pipeline đầy.

Pipeline không làm lệnh đơn lẻ nhanh hơn; nó tăng thông lượng. Một thay đổi làm giảm thông lượng của một tầng nhưng không đổi độ trễ có thể không hiện ra trong phép đo độ trễ trung bình, và ngược lại. Đây là lý do báo cáo tách hai đại lượng ở mọi chỗ so sánh.

![Đường dữ liệu pipeline năm tầng với hai đường chuyển tiếp về EX và khối phát hiện hazard ở tầng ID.](figures/fig1_pipeline.pdf){#fig:pipeline width=100%}

## Hazard cấu trúc, dữ liệu và điều khiển {#sec-hazards}

**Hazard cấu trúc** xảy ra khi các lệnh đang chồng lấp cần cùng một tài nguyên vượt khả năng phục vụ. Tách đường lệnh và dữ liệu tránh tranh cổng giữa IF và MEM ở L1; điều đó không suy ra diện tích phải tăng gấp đôi nếu tổng dung lượng được giữ nguyên. Register file hai cổng đọc, một cổng ghi là một lựa chọn tổ chức; không có quy tắc bắt buộc mọi thiết kế phải đọc ở sườn xuống.

**Hazard dữ liệu** gồm RAW, WAR và WAW. RAW là phụ thuộc đọc giá trị do lệnh trước ghi; WAR và WAW là ràng buộc thứ tự chống ghi đè sai. Trong mô hình đơn phát hành, đi đúng thứ tự, đọc ở ID và ghi ở WB với đường đi cố định, chỉ RAW cần xử lý, vì WAR và WAW trên thanh ghi không xuất hiện. Nếu có hoàn tất ngoài thứ tự hoặc đơn vị chức năng nhiều chu kỳ, kết luận này phải được xem lại.

**Hazard điều khiển** xuất hiện khi luồng lệnh đúng chưa được xác định. Dự đoán nhánh có thể giảm chờ nhưng phải flush các lệnh trẻ hơn bị lấy sai. Số chu kỳ phạt phụ thuộc tầng giải quyết nhánh và đường chuyển hướng; không dùng một tỷ lệ nhánh taken cố định để suy ra mức phạt cho mọi chương trình. Khi flush, chỉ hủy công việc chưa được phép tạo tác động kiến trúc.

## Chuyển tiếp dữ liệu và nút thắt load-use {#sec-forwarding}

Chuyển tiếp (forwarding) lấy giá trị đã sẵn sàng từ thanh ghi pipeline thay vì chờ ghi về register file. Với các producer ALU hợp lệ, EX/MEM được ưu tiên hơn MEM/WB vì chứa kết quả của lệnh gần nhất. Bộ chọn phải kiểm tra RegWrite, thanh ghi đích khác x0 và giá trị thực sự đã sẵn sàng; không được chuyển tiếp địa chỉ hiệu dụng của load như thể đó là dữ liệu load.

Load là ngoại lệ không chuyển tiếp được. Dữ liệu chỉ tồn tại sau MEM, nên lệnh ngay sau một load dùng kết quả đó phải chờ một chu kỳ và nhận một bubble. Bảng \ref{tab:loaduse} là lịch tính tay với quy ước: MEM một chu kỳ, có đường chuyển tiếp, giữ PC và IF/ID, đưa bubble vào EX.

| Lệnh | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 |
|---|---|---|---|---|---|---|---|---|
| `lw x1, 0(x2)` | IF | ID | EX | MEM | WB | — | — | — |
| `add x3, x1, x4` | — | IF | ID | giữ ID | EX | MEM | WB | — |
| `and x5, x1, x6` | — | — | IF | giữ IF | ID | EX | MEM | WB |
| bubble | — | — | — | EX | — | — | — | — |

: Lịch load-use với MEM một chu kỳ và chuyển tiếp {#tab:loaduse}

Một chu kỳ chờ chỉ đúng với độ trễ và đường bypass đã giả định. Khi cache được pipeline nhiều tầng hoặc gặp miss, phải chờ tới khi dữ liệu load hợp lệ. Ở CPU chặn điển hình, load đang chờ tại MEM; lệnh phụ thuộc có thể nằm ở ID hoặc ở ranh giới khác tùy thiết kế, nên không khẳng định load miss "nằm ở ID".

![Lịch thực thi chuỗi bốn lệnh với chuyển tiếp: chu kỳ 4 giữ `add` ở ID và chèn bubble, sau đó dữ liệu load được chuyển tiếp.](figures/fig2_load_use.pdf){#fig:timing width=100%}

## Sắp xếp lệnh và dự đoán nhánh {#sec-schedule}

Sắp xếp lệnh tĩnh để lấp khe load-use là cách rẻ nhất: compiler đưa một lệnh độc lập vào đúng khe. Cách này không cần phần cứng nhưng phụ thuộc khả năng của compiler và giảm khi mã ít lệnh độc lập.

Dự đoán nhánh dùng lịch sử để chọn hướng đi trước khi điều kiện được tính [3]. Ba mức phổ biến là bộ đếm hai bit (chỉ đổi hướng mạnh sau hai lần sai liên tiếp theo cùng chiều), bảng lịch sử nhánh theo địa chỉ, và tương quan dùng cả lịch sử nhánh trước đó. Trong RTL hiện có, nhánh được giải ở EX, chính sách là chờ kết quả; vì vậy phạt nhánh là hai chu kỳ và chưa có bộ dự đoán nào được cài. Mọi con số 14 hay 9 chu kỳ cho một chuỗi có nhánh phải đi kèm giả định về chính sách này và tiêu chí tính hoàn tất.

Lập lịch động trong phần cứng — bảng lệnh chờ và thuật toán Tomasulo [4] — cho phép phát lệnh không theo thứ tự chương trình và giảm ảnh hưởng của hazard dữ liệu. Cái giá là logic theo dõi phụ thuộc, đổi tên thanh ghi, và hoàn tất chính xác khi có ngoại lệ hoặc dự đoán sai. Báo cáo nhắc tới hướng này để xác định ranh giới, không cài đặt.

## Tổ chức cache và cách tách địa chỉ {#sec-cache-org}

Cache giữ các khối dữ liệu gần bộ xử lý để giảm thời gian truy cập trung bình. Một cache liên kết tập N đường ánh xạ line theo index: địa chỉ được chia thành tag, index và offset trong line. Với cache 32 KiB, bốn đường và dòng 64 byte, ví dụ trong báo cáo:

| Thành phần | Số bit | Công thức | Giá trị với ví dụ 0x12345678 |
|---|---:|---|---|
| Số set | 7 | 32768 / (4 × 64) = 128 | index = 89 |
| Offset trong line | 6 | log2(64) | offset = 56 |
| Tag | 19 | 32 − 7 − 6 | tag = 0x91A2 |

: Phân chia địa chỉ trong ví dụ 32 KiB {#tab:address}

Offset 6 bit chia thành hai phần khi cần đánh địa chỉ từng word: ba bit chọn word trong số 16 word của line (mỗi word 4 byte), và hai bit thấp chọn byte trong word. Chỉ số bank của cache chia bank dùng ánh xạ line-interleaved, `bank(a) = $\lfloor a/64 \rfloor \bmod N$`, tức chỉ phụ thuộc phần địa chỉ line, không phụ thuộc byte offset.

![Tách địa chỉ 32 bit cho cache 32 KiB, 4 đường, dòng 64 byte; ví dụ 0x12345678 cho tag 0x91A2, index 89 và offset 56.](figures/fig3_address.pdf){#fig:address width=100%}

## Chính sách ghi, refill và thay line {#sec-writepolicy}

Ba quyết định phải được công bố cùng nhau, vì thiếu một cái là mất dữ liệu im lặng. Trước hết là chọn write-through hay write-back: write-through ghi xuống bộ nhớ ở mọi store, còn write-back chỉ ghi khi line bẩn bị thay, và để làm được điều đó nó cần một bit dirty, địa chỉ nạn nhân, dữ liệu line cũ cùng một giao dịch ghi trả, bởi một bit dirty đơn lẻ không tạo thành cơ chế write-back. Kế đến là chọn write-allocate hay no-write-allocate: write-allocate nạp line trước khi ghi, nên nếu chọn cách này thì store miss phải đi qua MSHR như load miss, kèm dữ liệu và byte-enable. Cuối cùng là chọn chính sách thay line; round-robin, LRU xấp xỉ hoặc ngẫu nhiên đều dùng được, nhưng phải bảo vệ line đang nạp và line còn được hàng đợi phản hồi tham chiếu.

Refill phải gắn với đúng giao dịch miss. Với truyền nhiều beat, bộ điều khiển cần biết offset của beat, way đích và beat cuối. Nếu hỗ trợ trả lời trước khi toàn line về, phải phân biệt "tag đã được cấp cho line mới" với "từ được yêu cầu đã có dữ liệu hợp lệ". Trong RTL của nhóm, sự phân biệt này được cài bằng một bitmap valid theo từng word.

## AMAT và CPI {#sec-amat}

AMAT biểu diễn thời gian truy cập trung bình theo xác suất hit/miss [1]. Với một cấp, miss penalty là phần thời gian bổ sung sau lần tra cứu thất bại:

```text
AMAT = T_hit + MR × P_miss
```

Ví dụ T_hit = 1, MR = 0,02 và P_miss = 20 cho AMAT = 1,4 chu kỳ. Với hai cấp, dùng miss rate cục bộ của L2, tức xác suất miss L2 trong các truy cập đã tới L2:

```text
AMAT = T_L1 + MR_L1 × (T_L2 + MR_L2 × P_mem)
```

Ví dụ 1 + 0,05 × (10 + 0,2 × 200) = 3,5 chu kỳ. Các độ trễ phải dùng cùng đơn vị và cùng cách xác định phần thời gian bổ sung; nếu latency bộ nhớ đã bao gồm thời gian tra cache thì cộng lại là tính trùng.

Đối với mô hình chặn đơn giản, giả sử mỗi miss gây stall toàn bộ và chi phí hit đã nằm trong CPI gốc:

```text
CPI ~= CPI_base + f_mem × MR × P_miss
```

Với f_mem = 0,3, MR = 0,02 và P_miss = 20, phần tăng CPI là 0,3 × 0,02 × 20 = 0,12. Đây là minh họa theo giả định, không phải CPI đo được của thiết kế. Miss của cache lệnh, stall của write buffer hoặc các khoản chưa nằm trong CPI_base phải tính riêng nếu xuất hiện.

AMAT không mất ý nghĩa khi cache cho phép nhiều miss chồng lấp. Nhưng nhân số truy cập với AMAT để ước lượng thời gian chương trình thì không còn đủ: phải xét phần độ trễ lộ ra trên đường phụ thuộc, khả năng phát truy cập độc lập, hàng đợi và băng thông. Đo IPC cần một mô hình hoặc bộ xử lý thực thi lệnh, nhưng không bắt buộc bộ xử lý đó phải ngoài thứ tự.

## Cache pipeline, blocking và non-blocking {#sec-cache-pipeline}

Một pipeline cache minh họa chia một lần truy cập thành ba việc: đọc mảng tag và mảng dữ liệu theo index, so tag và chọn way, rồi chọn word và tạo phản hồi. Mỗi việc một chu kỳ, có thanh ghi ở giữa. Nếu mỗi công đoạn nhận được một yêu cầu mới mỗi chu kỳ thì khoảng cách khởi phát bằng một, trong khi độ trễ hit vẫn là ba chu kỳ. Khi có backpressure, khoảng cách giữa hai phản hồi không còn giữ nguyên.

Cache chặn ngừng phục vụ các truy cập khác trong lúc xử lý miss. Cache không chặn cho phép hit-under-miss và, khi đủ tài nguyên, miss-under-miss. Hit-under-miss vẫn cần lưu trạng thái của miss đang chờ; không nhất thiết tăng số entry so với một miss, nhưng không thể bỏ hoàn toàn phần theo dõi này.

Lấy ví dụ giả định: A đến ở t = 0 và miss, B đến ở t = 1 và hit, C đến ở t = 2 và miss. Thời gian hit là 1, thời gian miss là 20 chu kỳ tính từ lúc bắt đầu được phục vụ, và cho phép bắt đầu truy cập mới ngay khi tài nguyên được giải phóng ở cùng mốc thời gian.

| Cơ chế | A hoàn tất | B hoàn tất | C hoàn tất |
|---|---:|---:|---:|
| Chặn hoàn toàn | 20 | 21 | 41 |
| Hit-under-miss, một miss đang chờ | 20 | 2 | 40 |
| Hit-under-miss và miss-under-miss | 20 | 2 | 22 |

: Ví dụ timing với hai miss độc lập và một hit {#tab:hum}

Đây là lịch tính tay với quy ước ở trên. Nếu giao diện phải đợi thêm một cạnh clock để tái cấp MSHR, C ở hàng giữa hoàn tất muộn thêm một chu kỳ. Quy ước phải được nêu trước khi so lịch với log, vì chênh một chu kỳ là đủ để hai bên lệch nhau ở mọi checkpoint.

Cache không chặn tạo khả năng chồng lấp, còn phía phát phải cung cấp truy cập độc lập. Lõi ngoài thứ tự thường làm được việc đó; bộ gia tốc hoặc nhiều luồng cũng có thể tạo nhiều yêu cầu đang chờ. Một CPU năm tầng chặn ở MEM có thể không khai thác hết khả năng của cache.

## MSHR, MLP và giới hạn thông lượng {#sec-nonblocking}

MSHR lưu trạng thái của primary miss đang được phục vụ [5]. Secondary miss là yêu cầu tới line đã có giao dịch nạp đang chờ; thiết kế có thể gộp nó vào danh sách waiter hoặc giữ trong hàng đợi replay để đọc sau refill. Không hỗ trợ gộp không có nghĩa bắt buộc phát nhiều lần nạp trùng line: cache cũng có thể chặn yêu cầu sau cho tới khi lần nạp trước hoàn tất.

Định luật Little liên hệ số giao dịch trung bình đang hoạt động với tốc độ hoàn tất và thời gian giữ tài nguyên, khi các đại lượng được đo trên cùng hệ và cùng cửa sổ:

```text
N_active = lambda_miss × L_hold
```

Với M entry, giới hạn do riêng MSHR là λ_miss ≤ M / L_hold. L_hold phải đo từ lúc cấp entry tới khi entry có thể tái sử dụng, kể cả thời gian chờ gửi yêu cầu, nhận burst và chuyển quyền sở hữu waiter. Nó không nhất thiết bằng tham số "miss latency" của mô hình bộ nhớ.

Với một trace toàn primary miss độc lập, cận thông lượng tổng quát là:

```text
T <= min(R_in, M / L_hold, BW_mem / B_line, BW_array / W_line, R_rsp)
```

R_in và R_rsp có đơn vị yêu cầu/chu kỳ; BW_mem là byte/chu kỳ; B_line là byte/line; BW_array là từ/chu kỳ dành cho refill; W_line là từ/line. Khi mỗi primary miss ứng với một yêu cầu thì các vế so trực tiếp được. Nếu nhiều yêu cầu gộp vào một line, phải đổi giữa tốc độ yêu cầu CPU và tốc độ cấp primary miss trước khi dùng công thức.

Ví dụ lý tưởng M = 4 và L_hold = 20 cho cận 0,2 miss/chu kỳ, tức ít nhất 5 chu kỳ mỗi miss. Với đường refill 16 từ/line, một từ/chu kỳ và chỉ một burst hoạt động, riêng băng thông refill đã tạo cận 16 chu kỳ mỗi line. Tăng MSHR không loại bỏ cận này. Đây chính là lý do kết quả quét MSHR ở Mục \ref{sec-mshr-sweep} bão hoà chứ không tiếp tục giảm.

Các hướng mở rộng khả năng theo dõi miss được điểm lại ở Mục \ref{sec-related-mshr}, gồm MSHR phân cấp và việc dùng chính không gian cache để lưu trạng thái miss [6].

## Banking và các kỹ thuật giảm độ trễ {#sec-banking}

Với ánh xạ line-interleaved, `bank(a) = $\lfloor a/64 \rfloor \bmod N_{bank}$`. Hai truy cập cùng bank một cổng phải được tuần tự hóa, kể cả khi một truy cập là lookup và truy cập kia là refill. Bước nhảy 256 byte trên line 64 byte tương ứng bước nhảy bốn line: với bốn bank, các truy cập giữ nguyên bank; với tám bank, chúng luân phiên giữa hai bank. Điều này giải thích khả năng giảm tranh chấp, nhưng không bảo đảm mọi trace hết xung đột khi tăng lên tám bank.

Hai kỹ thuật thường bị gộp chung nhưng khác nhau. Critical-word-first đổi thứ tự truyền để từ cần trước được trả trước, còn early restart cho phép hoàn tất yêu cầu khi phần dữ liệu cần đã sẵn sàng, dù line chưa nhận đủ.

Early restart có ích cả với thứ tự burst thông thường; không bắt buộc phải đi kèm CWF. Ngược lại, nhận từ tới hạn sớm chỉ giúp CPU nếu đường phản hồi cho phép dùng nó sớm. Trong RTL của nhóm, early restart được cài bằng bitmap valid theo từng word; CWF chỉ được khảo sát trong mô hình.

Way prediction giảm chi phí chọn way khi dự đoán đúng. Victim cache giảm một số conflict miss [7]. Prefetch tìm cách nạp dữ liệu trước nhu cầu; hiệu quả phụ thuộc độ chính xác, độ bao phủ và tính kịp thời, và prefetch tranh MSHR cùng băng thông với truy cập nhu cầu [8]. Ba cơ chế này chưa được cài trong RTL của nhóm.

## Thuật ngữ dùng trong báo cáo {#sec-glossary}

| Ký hiệu | Giải thích |
|---|---|
| CPU | Bộ xử lý trung tâm |
| RTL | Mô tả phần cứng ở mức thanh ghi |
| MSHR | Entry theo dõi một miss đang chờ |
| MLP | Mức song song truy cập bộ nhớ, đo bằng số miss đồng thời |
| AMAT | Thời gian truy cập bộ nhớ trung bình |
| CPI / IPC | Chu kỳ trên lệnh / lệnh hoàn tất trên chu kỳ |
| RAW / WAR / WAW | Đọc sau ghi / ghi sau đọc / ghi sau ghi |
| LSQ | Hàng đợi load–store |
| CWF | Critical-word-first, truyền từ tới hạn trước |
| Primary / secondary miss | Miss cần giao dịch nạp mới / truy cập tới line đã có miss đang chờ |
| Waiter | Yêu cầu đang đợi một giao dịch refill, có offset riêng |
| Service / response latency | Thời gian từ lúc được nhận / từ lúc xuất hiện tới lúc hoàn tất |
| Valid / ready | Tín hiệu dữ liệu hợp lệ / phía nhận sẵn sàng |
| Beat / refill / eviction | Đơn vị truyền trong burst / nạp line / thay line |

: Thuật ngữ và chữ viết tắt {#tab:glossary}

# Phân tích xung đột và điều kiện đúng đắn {#sec-problem}

## Xung đột trong bộ điều khiển cache {#sec-cache-limits}

Hazard của pipeline lệnh và hazard của bộ điều khiển cache có cùng dạng — hai tác nhân muốn cùng một tài nguyên trong cùng một chu kỳ — nhưng khác nguồn. Bảng \ref{tab:cache-hazards} liệt kê bảy nguồn trong cache và cách xử lý cần có cho mỗi nguồn.

| Nguồn xung đột | Tình huống | Cách xử lý cần có |
|---|---|---|
| Cổng tag/dữ liệu | Lookup trùng chu kỳ với cập nhật tag hoặc refill | Phân xử, bypass, hoặc định nghĩa rõ read-during-write |
| Bank | Nhiều thao tác cùng bank vượt số cổng | Giữ yêu cầu, replay, hoặc cấp cổng cho thao tác ưu tiên |
| MSHR | Primary miss mới khi hết entry | Backpressure hoặc replay, vẫn xét gộp hợp lệ |
| Danh sách waiter | MSHR còn nhưng chỗ chứa yêu cầu cùng line đã đầy | Không nhận thêm waiter nếu chưa dành được chỗ |
| Đường phản hồi | Hit và refill cùng muốn trả kết quả | Hàng đợi, phân xử và giữ payload khi bị chặn |
| Trạng thái line | Lookup chồng refill, eviction hoặc store | Giữ tag/way nhất quán; khóa line/way đang dùng |
| Điều khiển | Reset, hủy, lỗi bộ nhớ, hoặc chuyển trạng thái đồng thời | Xác định quyền sở hữu giao dịch và thứ tự cập nhật |

: Xung đột trong bộ điều khiển cache {#tab:cache-hazards}

"Xung đột điều khiển" trong cache không đồng nghĩa control hazard do rẽ nhánh của CPU. Vấn đề của cache là xử lý một giao dịch đúng một lần khi nhiều điều kiện thay đổi cùng một cạnh clock. Nếu một yêu cầu vẫn valid trong nhiều chu kỳ chờ, logic gộp không được tăng waiter mỗi chu kỳ; chỉ cập nhật khi có sự kiện nhận thực sự.

## Gộp miss và vòng đời MSHR {#sec-mshr-life}

Tra MSHR bằng địa chỉ line đã bỏ offset. Khi có entry cùng line và còn chỗ waiter, lưu yêu cầu vào entry đó; khi chưa có entry, phải đồng thời bảo đảm có MSHR và có nơi giữ yêu cầu bộ nhớ. Nếu không đủ điều kiện, giữ nguyên yêu cầu hoặc chuyển vào hàng đợi replay bằng một giao dịch có xác nhận.

![Luồng xử lý miss: tra cứu, cấp hoặc gộp một mục MSHR, nạp theo beat, rồi trả lời; khi bảng đầy, yêu cầu đi vào hàng đợi replay.](figures/fig4_mshr.pdf){#fig:mshr width=100%}

Một waiter cần tối thiểu ID hoặc thông tin định tuyến phản hồi, offset, loại đọc/ghi và trạng thái hoàn tất. Store còn cần dữ liệu và byte-enable. Chỉ đếm số waiter mà trả cùng một từ cho mọi waiter không đủ cho các truy cập khác offset — đây là lỗi từng có trong bản trước của RTL và được sửa bằng cách giữ địa chỉ của chính yêu cầu trong hàng đợi phản hồi.

Không giải phóng entry chỉ vì đã thấy `refill_valid`. Với burst, phải nhận beat cuối bằng handshake; đồng thời mọi thông tin còn cần cho phản hồi phải đã được chuyển sang nơi lưu an toàn. Nếu hàng đợi phản hồi chỉ giữ địa chỉ rồi đọc lại mảng sau này, line phải được bảo vệ khỏi eviction cho tới lúc đọc, hoặc hàng đợi phải giữ dữ liệu để tránh đọc nhầm thế hệ line mới.

## Phụ thuộc dữ liệu và store buffer {#sec-load-store}

Đọc sau ghi phải lấy giá trị của store cũ gần nhất theo thứ tự mà giao diện cam kết. Với truy cập chồng lấp từng byte, mỗi byte của load có thể đến từ một store khác nhau hoặc từ cache. Khi không có đủ dữ liệu để ghép đúng, chặn hoặc replay là hành vi hợp lệ; trả dữ liệu cũ là sai.

Ví dụ little-endian: cache chứa từ `0xAABBCCDD` và một store ghi byte `0x11` tại offset byte 1. Kết quả đúng là `0xAABB11DD`. Ví dụ này kiểm tra byte-enable của đường ghi. Để kiểm tra chuyển tiếp, load phải được phát khi store còn nằm trong buffer và chưa ghi vào mảng; nếu chờ ghi xong rồi mới đọc, kết quả đúng chưa chứng minh có chuyển tiếp.

Store buffer cần tuổi hoặc thứ tự logic của entry, không chỉ thứ tự chỉ số vật lý. Khi vòng đệm quay vòng, entry có chỉ số lớn nhất không nhất thiết là store trẻ nhất. Commit và drain phải tôn trọng thứ tự cần thiết; store suy đoán chưa commit phải có cơ chế hủy. Nếu cache chỉ nhận store đã commit từ lõi, giao diện phải nói rõ và không cần giả định có một cơ chế squash nội bộ chưa được thiết kế.

Trong hệ ngoài thứ tự, hàng đợi load–store còn theo dõi load, store chưa biết địa chỉ, disambiguation và phục hồi khi dự đoán sai; vì vậy store buffer không thể được coi là LSQ đầy đủ. RVWMO ràng buộc thứ tự quan sát được của truy cập RISC-V [9]; tuân thứ tự cùng line trong cache là một phần của việc triển khai, không tự nó chứng minh toàn hệ tuân RVWMO.

## Replay, công bằng và khả năng tiến triển {#sec-replay}

Replay giữ yêu cầu bị chặn để thử lại khi tài nguyên sẵn sàng. Cần lưu lý do chờ, tránh phát lại vô ích và giữ thứ tự giữa các yêu cầu phụ thuộc. FIFO đơn giản có thể bị head-of-line blocking; bảng cho phép chọn entry sẵn sàng thì phức tạp hơn nhưng tránh bị kẹt sau một yêu cầu chưa đủ điều kiện.

Refill thường được ưu tiên vì nó giải phóng tài nguyên, nhưng ưu tiên tuyệt đối có thể làm request mới chờ lâu nếu refill đến liên tục. Thiết kế cần cả đường thoát cho refill lẫn điều kiện công bằng cho các nguồn khác. Round-robin bảo đảm lượt giữa các ứng viên đủ điều kiện; nó không bảo đảm tiến triển cho một yêu cầu luôn bị `bank_busy` hoặc luôn gặp MSHR đầy.

Liveness phải được phát biểu cùng giả định môi trường: bộ nhớ cuối cùng trả lời, phía nhận cuối cùng nâng `ready`, reset không kéo dài vô hạn, và arbiter công bằng. Mệnh đề "mọi valid đều có đường tới ready", hoặc một bộ directed test, không chứng minh cache không deadlock. Ngược lại, replay giảm stall tại một điểm không có nghĩa tổng thời gian chờ của yêu cầu bằng không.

## Ví dụ timing có quy ước rõ ràng {#sec-timing-example}

Ví dụ bank một cổng: A và B cùng muốn tra cứu ở chu kỳ 1. A được cấp cổng, B chờ. Nếu bank rảnh ở chu kỳ 2 và pipeline nhận mỗi chu kỳ, B có thể tra cứu ngay ở chu kỳ 2, so tag ở 3 và trả ở 4. Không có lý do tự động bắt B chờ tới chu kỳ 3; muốn có lịch đó phải nêu thêm thời gian chiếm cổng hoặc một chính sách replay cụ thể.

Ví dụ hai MSHR: A được cấp tại t = 1, B tại t = 2, mỗi entry giữ 20 chu kỳ. C đến t = 3 nhưng chưa được cấp, chờ tới t = 21 nếu cho tái sử dụng đúng mốc A hoàn tất, rồi hoàn tất tại t = 41. Với ba entry, C hoàn tất ở t = 23. Chênh lệch 18 chu kỳ. Đây là phép tính trên lịch minh họa, không phải số liệu mô phỏng.

# Các hướng giải quyết và cơ sở lựa chọn {#sec-related}

## Thiết kế tham chiếu HPDcache {#sec-hpdcache}

HPDcache là cache L1 dữ liệu mã nguồn mở cho RISC-V, công bố tại Computing Frontiers 2023 [10]. Tài liệu kiến trúc mô tả pipeline ba tầng: tầng đầu phân xử, tầng kế tiếp xử lý load hit và store, tầng cuối xử lý load miss. Thứ tự ưu tiên ở đầu vào là refill, replay rồi yêu cầu mới; các yêu cầu bị chặn được giữ trong bảng replay nhiều entry [11].

Điểm đáng học là tách đường hit khỏi việc chờ miss, đồng thời tạo đường quay lại có kiểm soát cho yêu cầu chưa thể tiến. Tuy nhiên HPDcache đưa một số truy cập gặp pending miss vào bảng replay; không nên coi mọi replay ở thiết kế đó giống danh sách waiter gộp trực tiếp trong MSHR của kiến trúc đề xuất. Khả năng của HPDcache cũng không phải bằng chứng cho mức hoàn thiện RTL của nhóm.

## Mở rộng khả năng theo dõi miss {#sec-related-mshr}

**MiCache** dùng chung không gian lưu trữ cho cache entry và MSHR entry, đồng thời có hai pipeline xử lý yêu cầu và phản hồi. Thông tin của nhóm tác giả cho biết tiết kiệm khoảng 17% bộ nhớ trên chip ở cấu hình tương đương, và cùng ngân sách bộ nhớ có thể đạt mức tăng hiệu năng tới 1,56 lần [12]. Đây là kết quả của MiCache trên FPGA, không phải ước lượng tài nguyên của thiết kế trong báo cáo này.

**MORIA** khai thác chính cache line để lưu trạng thái miss khi MSHR chuyên dụng không đủ. Hồ sơ tác giả mô tả hai biến thể hybrid và full in-cache, công bố mức tăng hiệu năng trung bình 1,14 lần trên 86 workload [13]. Khi áp dụng ý tưởng này phải giải quyết việc giữ line chứa trạng thái miss và trao đổi dung lượng dữ liệu với tài nguyên theo dõi.

**NBCache** đồng thiết kế directory controller và MSHR cho hệ nhiều chiplet có coherence. Tóm tắt hội nghị công bố geometric mean tăng 1,30 lần so với thiết kế đối chiếu với chi phí phần cứng tương đương [14]. Nguồn đã xác nhận hướng đồng thiết kế, nhưng chưa đủ để diễn giải mọi chi tiết cấp phát nội bộ.

**S-MSHR** tách khả năng theo dõi miss khỏi mảng MSHR trung tâm bằng cách dùng bit data-ready trong tag và hàng đợi theo index [15]. Hướng này gần với cách RTL của nhóm dùng bitmap valid theo từ, nhưng ở quy mô lớn hơn nhiều và có đánh giá riêng.

| Hướng | Tài nguyên thay đổi | Lợi ích kỳ vọng | Ràng buộc cần xem xét |
|---|---|---|---|
| Tăng số MSHR tĩnh | Entry, bộ so khớp và logic chọn | Cho phép thêm primary miss đồng thời | Không giải quyết thiếu băng thông refill hoặc thiếu waiter |
| Gộp theo line | Lưu thêm waiter cho entry đang có | Tránh phát nạp trùng, giảm nhu cầu primary entry | Cần offset/ID và thứ tự đúng cho từng waiter |
| MiCache / MORIA | Tái sử dụng không gian cache | Cung miss state thay đổi theo nhu cầu | Tương tác với dung lượng, thay line và thời gian tra cứu |
| NBCache | Đồng thiết kế directory–MSHR | Thích ứng nhu cầu trong hệ nhiều chiplet | Ngoài phạm vi một cache đơn lõi không coherence |
| Bit data-ready | State trong tag và hàng đợi index | Giảm chi phí so khớp khi số miss lớn | Cần kiểm tính nhất quán của bit theo beat |

: So sánh các hướng quản lý miss {#tab:mshr-approaches}

Các tỷ lệ 1,14 lần, 1,30 lần và 1,56 lần có baseline, workload và nền tảng khác nhau. Không xếp hạng các công trình chỉ bằng các tỷ lệ này và không nhân chúng với nhau để dự đoán hiệu năng tổng hợp.

## Banking, điều tiết và chất lượng dịch vụ {#sec-qos}

Thay hàm ánh xạ bank có thể phân tán các bước nhảy đều đặn, nhưng thêm bank không tự tạo thêm cổng ở mọi tầng. Nếu arbiter chỉ cấp một yêu cầu mỗi chu kỳ thì chia bank giúp tra cứu chồng với refill; nó không biến thiết kế thành cache hai yêu cầu mỗi chu kỳ.

Valsan, Yun và Farshchi chỉ ra tranh chấp MSHR vẫn gây nhiễu dù dung lượng cache đã được phân vùng, với mức tăng WCET tới 21 lần trong thí nghiệm được khảo sát [16]. Sullivan và cộng sự điều tiết băng thông theo từng bank trên nền tảng RISC-V; mức cải thiện tới 3,66 lần thuộc các tác vụ best-effort lành tính đang bị throttling, đồng thời vẫn bảo vệ tác vụ thời gian thực [17]. MemGuard phân biệt băng thông được bảo đảm với phần best-effort và thu hồi phần dự trữ chưa dùng [18].

Các kết quả này cho thấy phải xác định đúng loại tài nguyên chia sẻ: dung lượng, MSHR, bank và băng thông là những giới hạn khác nhau. Báo cáo chưa mô phỏng nhiễu đa lõi nên chỉ dùng chúng để định hướng mở rộng.

## Lựa chọn cho bộ điều khiển trong báo cáo {#sec-design-choice}

| Cơ chế | Quyết định thiết kế | Cơ sở |
|---|---|---|
| Pipeline đường hit | Thành phần chính | Tách công đoạn để tăng khả năng tiếp nhận |
| MSHR hữu hạn | Thành phần chính | Quản lý primary miss và giới hạn tài nguyên rõ ràng |
| Gộp secondary miss | Thành phần chính | Có ích khi nhiều yêu cầu cùng line; phải lưu waiter riêng |
| Replay và backpressure | Thành phần chính | Giữ yêu cầu khi chưa đủ tài nguyên |
| Chia bank | Tham số khảo sát | Hiệu quả phụ thuộc ánh xạ và lịch refill |
| Store buffer | Thành phần cần hoàn thiện | Chưa đủ bằng chứng về drain, tuổi entry và chuyển tiếp theo byte |
| Early restart | Đã cài bằng bitmap valid theo từ | Cần kiểm riêng từ đã về, từ chưa về và eviction trước khi hoàn tất |
| Critical-word-first | Chỉ khảo sát trong mô hình | Chưa có đường RTL trả beat tới hạn trước |
| Way prediction, victim cache, prefetch | Chưa tích hợp | Tăng phạm vi trạng thái và kiểm thử, chưa có số liệu của nhóm |
| Coherence và QoS đa lõi | Hướng phát triển | Cần thêm giao thức và nguồn yêu cầu |

: Lựa chọn cho bộ điều khiển trong báo cáo {#tab:design-choice}

# Kiến trúc cache pipeline tích hợp đề xuất {#sec-architecture}

## Tổng thể và quan hệ với CPU {#sec-topology}

Kiến trúc gồm đường tiếp nhận yêu cầu, pipeline tra cứu, bảng MSHR, hàng đợi replay, xử lý refill và đường phản hồi. CPU gửi yêu cầu ở tầng truy cập bộ nhớ; cache báo nhận bằng `ready` và trả kết quả bằng một giao dịch riêng. Trong CPU chặn, chưa nhận được kết quả load sẽ giữ các tầng liên quan; trong nguồn hỗ trợ nhiều yêu cầu đang chờ, phải dùng ID để ghép phản hồi về đúng yêu cầu.

Sơ đồ không đồng nhất việc "nhận store" với "store đã được commit theo ISA". Giao thức tích hợp phải quy định CPU chỉ đưa store đã commit xuống cache, hoặc bổ sung commit/squash và theo dõi tuổi giao dịch. Báo cáo chọn cách tách rõ yêu cầu tích hợp này thay vì khẳng định RTL đã có ngoại lệ chính xác.

## Giao diện và quyền sở hữu giao dịch {#sec-interface}

| Giao diện | Payload | Quy tắc |
|---|---|---|
| Yêu cầu từ CPU | `addr`, `we`, `wdata`, byte-enable; ID khi cần nhiều yêu cầu | Nhận khi `valid` và `ready` cùng bằng 1 tại cạnh clock |
| Phản hồi về CPU | Dữ liệu, trạng thái/lỗi và ID tương ứng | Giữ ổn định khi `rsp_valid = 1` và `rsp_ready = 0` |
| Yêu cầu ra bộ nhớ | Địa chỉ line, loại thao tác và định danh giao dịch | Giữ yêu cầu cho tới khi cấp dưới chấp nhận |
| Phản hồi từ bộ nhớ | Dữ liệu beat, beat index, `last`, lỗi và định danh | Chỉ cập nhật refill khi `mem_rsp_valid` và `mem_rsp_ready` cùng bằng 1 |
| Nội bộ replay | Yêu cầu đầy đủ và lý do chờ | Chuyển quyền sở hữu đúng một lần khi enqueue/dequeue thành công |

: Hợp đồng giao diện cần có {#tab:interface}

Khi `valid` giữ mức 1 qua nhiều chu kỳ, mỗi cạnh có `ready = 1` là một giao dịch mới. Bên phát có thể thay payload ngay sau giao dịch đó để đưa yêu cầu kế tiếp mà không cần hạ `valid` một chu kỳ. Nếu chưa handshake, payload phải được giữ nguyên. Vì vậy một cờ "đã nhận một lần" khóa đến khi `valid` xuống sẽ làm mất thông lượng hoặc chặn nhầm giao dịch hợp lệ.

## Các khối chức năng và trạng thái {#sec-modules}

| Khối | Trách nhiệm | Trạng thái cần giữ |
|---|---|---|
| `cache_top` | Ghép giao diện, định tuyến và phân xử phản hồi | Trạng thái hàng đợi và handshake |
| `cache_pipeline` | Đọc tag/dữ liệu, xác định hit/miss, cập nhật line | Thanh ghi valid/payload, tag, dữ liệu, valid và dirty |
| `mshr_controller` | Tra line, cấp entry, lưu waiter, hoàn tất refill | Line, trạng thái burst, waiter và thông tin đích |
| `bank_arbiter` | Chọn nguồn đủ điều kiện theo tài nguyên bank | Con trỏ round-robin và thông tin grant |
| `replay_queue` | Lưu yêu cầu chưa thể xử lý | Entry, head/tail, count và điều kiện chờ |
| `store_buffer` | Giữ store, drain và chuyển tiếp nếu được hỗ trợ | Địa chỉ, dữ liệu, mask byte, tuổi, commit/hủy |
| Refill controller | Nhận beat, giữ way, cập nhật dữ liệu hợp lệ | Beat index, line/way và trạng thái hoàn tất |
| Hàng đợi phản hồi | Đệm hit và kết quả miss | ID, dữ liệu hoặc địa chỉ được bảo vệ, trạng thái lỗi |

: Phân rã kiến trúc {#tab:modules}

Tám khối logic không tương ứng tám tệp RTL. Kho mã có sáu tệp, trong đó refill và hàng đợi phản hồi được tích hợp trong các module còn lại. Arbiter round-robin có trạng thái con trỏ, và `cache_top` giữ trạng thái hàng đợi phản hồi, nên hai khối này không phải không trạng thái.

## Đường hit, primary miss và secondary miss {#sec-dataflow}

Đường hit nhận một yêu cầu khi tầng đầu có chỗ, chuyển payload qua các tầng và đưa kết quả vào nơi giữ phản hồi. Khi phía nhận chậm, kết quả không được bị request kế tiếp ghi đè. Store hit chỉ được coi là hoàn tất theo chính sách đã chọn, không chỉ dựa vào tag khớp.

Đường primary miss chỉ chuyển yêu cầu ra khỏi pipeline khi MSHR đã tiếp nhận trách nhiệm và yêu cầu bộ nhớ đã có nơi lưu. Không được tạo entry nhưng đánh mất xung `mem_req_valid`. Nếu bộ nhớ chưa `ready`, phải giữ payload ở thanh ghi hoặc hàng đợi, hoặc trì hoãn việc phát.

Đường secondary miss giữ riêng offset và thông tin của yêu cầu mới. Khi refill tới, các waiter được phục vụ theo khả năng của cổng phản hồi, thường một yêu cầu mỗi chu kỳ. Cùng chờ một line không có nghĩa mọi waiter nhận kết quả trong cùng một chu kỳ.

## Refill, valid theo từ và eviction {#sec-refill}

Way đích phải được chọn một lần và giữ suốt burst. Nếu giao diện cho phép các burst xen kẽ, way phải gắn với từng giao dịch; chỉ nhớ line/way của beat trước là không đủ. Khi chọn lại một way cho line mới, phải xóa bitmap valid của line cũ trước khi công bố dữ liệu mới.

Với early restart, điều kiện đọc hit phải gồm tag khớp và bit valid của đúng từ được hỏi. Từ chưa về phải chờ hoặc gộp vào pending miss. Beat vừa nhận có thể được chuyển thẳng tới waiter nếu kiểm soát đúng handshake, lỗi và thứ tự store; không cần đợi dữ liệu ghi xuống mảng rồi đọc lại trong mọi trường hợp.

Với store trong lúc refill, cần quy tắc byte mới thắng dữ liệu cũ từ bộ nhớ. Có thể lưu store chờ rồi áp sau beat tương ứng, hoặc ghép mask khi nhận beat. Không được để beat về muộn ghi đè một byte store đã cập nhật. Đây là phép kiểm riêng, khác với store hit sau khi refill đã xong.

Eviction phải bảo vệ line đang nạp và line còn được hàng đợi phản hồi tham chiếu. Nếu chọn write-back, cần kiểm thêm dirty victim và backpressure ở đường ghi trả. Trace chỉ đọc và hỏi lại line cũ có ích cho clean eviction, nhưng chưa chứng minh dữ liệu store tồn tại sau khi line bẩn bị thay.

## Phân xử và các bất biến {#sec-invariants}

Refill được ưu tiên ở tài nguyên cần cho tiến triển; replay và request mới được phân xử theo chính sách có công bằng. Mọi đường ghi vào cùng bank phải dùng cùng kết quả phân xử. Hai lệnh gán nonblocking cùng địa chỉ trong một khối `always` không thay thế được bộ phân xử: lệnh gán sau có thể làm mất cập nhật của store trước.

Các bất biến thiết kế dùng làm cơ sở cho phép kiểm ở Chương \ref{sec-implementation}:

- Không có hai MSHR hoạt động cho cùng một line.
- Không cập nhật waiter khi chưa nhận yêu cầu.
- Không ghi đè một payload chưa được tiêu thụ.
- Không đọc từ chưa valid.
- Không thay way đang bị giữ.
- Mọi thao tác giải phóng phải chuyển hết thông tin cần thiết sang chủ sở hữu kế tiếp.

# Cài đặt SystemVerilog và kiểm chứng {#sec-implementation}

## Trạng thái hiện thực trong kho mã {#sec-current-status}

Toàn bộ mã nguồn, trace, script và bản ghi của báo cáo nằm trong một kho duy nhất [19], nên khác với một báo cáo chỉ dựa trên hồ sơ giấy, mọi con số ở Chương \ref{sec-performance} tái lập được bằng một lệnh. Bảng \ref{tab:status} phân biệt ba mức: đã cài và đã chạy, đã cài nhưng chưa kiểm đủ, và mới có mô tả.

| Thành phần | Đã cài đặt | Bằng chứng đã chạy | Giới hạn còn lại |
|---|---|---|---|
| `cache_pipeline.sv` | Pipeline ba tầng, mảng tag/dữ liệu, bitmap valid theo từ, ghi byte-enable | Demo A–G | Chưa có write-back khi thay line bẩn |
| `mshr_controller.sv` | Cấp, gộp, giải phóng entry; đếm beat của burst | Demo C, E; các chuỗi EXP-002 | Merge làm mất dữ liệu store; xem R3 |
| `bank_arbiter.sv` | Round-robin, busy mask theo bank | Demo B, E | Chưa có unit test riêng cho arbiter |
| `replay_queue.sv` | FIFO có `full`, push/pop | Đường từ chối khi MSHR đầy | Payload của store không được giữ; xem R4 |
| `store_buffer.sv` | Theo dõi store và so địa chỉ | Demo D, F, G | Chưa có drain, tuổi entry và chuyển tiếp theo byte |
| `cache_top.sv` | Tích hợp, hàng đợi phản hồi, hai tín hiệu `ready` | 849 chu kỳ, 24 phản hồi, 14 yêu cầu bộ nhớ | Hai đường `ready` chưa được kiểm; xem R1, R2 |
| Interlock load-use | Module riêng, tách khỏi cache | 10 ca directed | Không nằm trong RTL của mô hình cache |
| Đường phát lệnh độc lập | Chưa có | — | Chặn việc đo CPI/IPC |

: Trạng thái thiết kế, cài đặt và kiểm thử {#tab:status}

Hình học của hai bản RTL khác nhau và điều đó phải được nêu cùng kết quả. Demo dùng 8 set × 2 way × 4 từ, tức 256 byte dữ liệu; bản dùng cho EXP-002 là 128 set × 4 way × 16 từ, tức 32 KiB, khớp hình học của mô hình Python. Cùng một tham số phải được truyền cho cả RTL lẫn testbench; không dùng kết quả của bản nhỏ để khẳng định đã phủ bản lớn.

## Pipeline và xử lý cập nhật đồng thời {#sec-concurrent-update}

Mảng đọc tổ hợp làm việc mô phỏng thuận tiện nhưng không bảo đảm suy ra được SRAM/BRAM như mong muốn. Khi chuyển sang mảng đọc đồng bộ, độ trễ và đường `valid`/`ready` có thể phải thay đổi. Kết luận về timing, diện tích hoặc ánh xạ FPGA cần một lần tổng hợp với đích công nghệ cụ thể.

Một đoạn mã cũ cho refill ghi sau store để tạo ưu tiên. Cách viết đó chỉ xác định giá trị cuối cùng nếu cùng một phần tử được gán nhiều lần; nó chưa chứng minh store bị tranh cổng. Hai lệnh gán nonblocking liên tiếp không thay thế cho một bộ phân xử ghi.

Tương tự, snapshot tag/dữ liệu phải gắn với chính địa chỉ của yêu cầu. Nếu lookup và refill cùng cập nhật một line, phải định nghĩa đọc trạng thái trước hay sau ghi, hoặc có bypass. Việc bỏ thanh ghi tag rồi đọc trực tiếp ở tầng thứ hai là một lựa chọn của mảng đọc tổ hợp, không phải cách sửa dùng được nguyên trạng cho mọi loại SRAM.

## MSHR, waiter và hàng đợi {#sec-mshr-rtl}

Các sự kiện dưới đây là đặc tả logic, không phải trích mã:

```text
request_fire  = request_valid AND request_ready
refill_fire   = refill_valid AND refill_ready
burst_done    = refill_fire AND refill_last
release_ok    = refill_complete_next AND waiter_state_transferred
```

`refill_complete` là trạng thái được giữ sau khi nhận beat cuối và được xóa khi cấp entry mới. Nhờ đó entry vẫn giải phóng được ở chu kỳ sau nếu việc chuyển waiter chưa xong tại beat cuối.

Cấp MSHR và phát yêu cầu bộ nhớ phải dùng cùng một quyết định phát. Một entry vừa giải phóng có thể được tái cấp trong cùng chu kỳ nếu logic next-state xác định rõ thứ tự. Khi một request mới cùng line với entry đang kết thúc, phải xử lý theo một quy tắc duy nhất: gộp, hit sau refill, hoặc chờ; không được tạo hai chủ sở hữu.

Nếu danh sách waiter đã đầy, bão hòa bộ đếm chỉ ngăn tràn số, không ngăn mất yêu cầu. Phải hạ `ready` hoặc chuyển yêu cầu sang chỗ lưu khác trước khi nhận. Độ rộng bộ đếm chọn theo số waiter tối đa và phải biểu diễn được trạng thái đầy, không chọn chỉ theo số MSHR — đây chính là lỗi từng làm mất phản hồi trên trace tuần tự ở bản trước của RTL.

## Store buffer và phạm vi tính đúng {#sec-store-rtl}

Demo F kiểm tra ghi từng byte vào line có sẵn. Demo G kiểm tra store miss rồi đọc lại. Hai phép thử này phù hợp với việc bổ sung byte-enable và write-allocate ở `cache_pipeline`, trong khi `store_buffer` vẫn chưa được nối vào đường drain và chuyển tiếp đầy đủ. Vì vậy không dùng chúng để xóa các hạn chế ở Mục \ref{sec-store-rtl}.

Những phép kiểm còn cần: nhiều store cùng từ trước một load; các mask byte chồng nhau; wrap-around của buffer; store bị chặn khi phía dưới chưa `ready`; load trong lúc store chưa drain; store chồng refill; và hủy đúng những store chưa commit nếu có hỗ trợ suy đoán. Chính sách cho truy cập không căn chỉnh hoặc đi qua hai từ hay hai line phải được công bố trước khi kiểm thử.

## Mười hai nhóm kiểm thử {#sec-test-plan}

| Mã | Nội dung và tiêu chí đạt | Liên hệ với bằng chứng hiện có |
|---|---|---|
| TC1 | Chuỗi hit sau warm-up; đo khoảng cách khởi phát và dữ liệu | Demo A chỉ có hit lặp lại; chưa đủ log đo thông lượng ổn định |
| TC2 | Một miss; nhận đủ burst và trả đúng dữ liệu | Demo A ghi nhận đạt |
| TC3 | Nhiều primary miss độc lập, không trùng ID | Demo B và trace `mshr-sat` |
| TC4 | Nhiều offset cùng line; một lần nạp, dữ liệu riêng từng từ | Demo C và trace `line-burst` |
| TC5 | Cạn MSHR, không nhận vượt sức chứa | Demo E: sáu miss với bốn entry |
| TC6 | Replay sau khi tài nguyên được giải phóng | Cần log riêng của enqueue, retry, complete |
| TC7 | Lookup và refill cùng bank; không vượt số cổng | Trace `same-bank` chưa thay cho unit test arbiter |
| TC8 | Khác bank; chỉ cho song song nếu đủ làn và cổng | Không yêu cầu arbiter cấp hai request trong một chu kỳ |
| TC9 | Store–load đúng dữ liệu và từng byte | Demo D/F/G; chuyển tiếp khi store còn trong buffer chưa được phủ |
| TC10 | Backpressure kéo dài ở đường phản hồi | Cần kiểm giữ payload ổn định và số phản hồi sau khi bỏ chặn |
| TC11 | Lookup đồng thời refill hoặc eviction | Phải kiểm cả cùng line, khác line và từ chưa về |
| TC12 | Cấp và giải phóng đồng thời, FIFO đầy, wrap-around | Có mô tả lỗi; cần test tái hiện riêng |

: Danh mục TC1–TC12 và mức bằng chứng {#tab:tests}

Mười hai nhóm trên là kế hoạch kiểm thử, không phải mười hai bài đã chạy đạt. Bộ demo gồm bảy kịch bản A–G, bộ trace chính gồm chín trace. Các nhóm này có phạm vi khác nhau nên không cộng lẫn thành một tỷ lệ đạt duy nhất.

## Bảy kịch bản demo {#sec-demo}

| Mã | Nội dung | Kết quả |
|---|---|---|
| A | Miss, refill, hit lại ở từ khác cùng line | Đạt |
| B | Bốn miss độc lập | Đạt |
| C | Bốn từ cùng line, một yêu cầu bộ nhớ | Đạt |
| D | Store rồi load cùng địa chỉ | Đạt |
| E | Sáu miss với bốn MSHR | 6/6 phản hồi, có assertion |
| F | Ghi cả từ rồi ghi một byte | Đạt |
| G | Ghi vào line chưa có, sau đó đọc lại | Đạt |

: Bảy kịch bản demo A–G {#tab:demo}

Toàn bộ demo chạy 849 chu kỳ với 24 phản hồi, 14 yêu cầu bộ nhớ và 0 lỗi được báo. Đây là kết quả trên hình học 256 byte của demo, không phải trên hình học 32 KiB dùng cho EXP-002. Phép kiểm âm bằng `-DBREAK_DATA` lật một bit dữ liệu trả về và scoreboard bắt được lỗi, nên phép kiểm dữ liệu không phải loại luôn báo đạt.

Cả hai testbench giữ `cpu_rsp_ready` và `mem_req_ready` bằng 1 suốt lần chạy. Điều này có nghĩa mọi con số ở Bảng \ref{tab:demo} và cả Chương \ref{sec-performance} không phải bằng chứng cho hành vi khi phía nhận chặn.

## Đối chiếu mô hình với RTL {#sec-model-rtl}

Phép đối chiếu chạy trên bảy chuỗi có hướng, mỗi chuỗi 16 yêu cầu, tổng cộng 112 yêu cầu: năm kịch bản đăng ký trước và hai chuỗi đối chứng, mỗi đối chứng mang dự đoán ghi trong chính tệp trace trước khi chạy. Hai bên đọc cùng một tệp trace, phát một bản ghi cho mỗi yêu cầu và một sự kiện cho mỗi checkpoint, rồi được so ở hai lớp không trộn: tương đương chức năng, phải không có sai khác nào, và tương đương thời gian, báo cáo riêng và không bao giờ đổi thành kết luận chức năng. RTL được chạy ở hình học của mô hình vì hai máy khác hình học thì cùng một địa chỉ là hai dòng khác nhau, và phép so vô nghĩa trước khi nói tới thời gian.

| Chuỗi | Kịch bản | Chức năng | Chu kỳ mô hình | Chu kỳ RTL |
|---|---|---|---:|---:|
| `exp002a` | miss đầu và miss thứ cấp, ánh xạ gộp | ĐẠT | 67 | 71 |
| `exp002b` | cạn MSHR và đường từ chối | SAI, trạng thái | 52 | 86 |
| `exp002c` | refill tranh tra cứu trên một cổng | SAI, trạng thái | 68 | 80 |
| `exp002d` | store rồi load trên cùng dòng | ĐẠT | 105 | 106 |
| `exp002e` | cấp phát và giải phóng trong cùng chu kỳ | SAI, trạng thái | 90 | 136 |
| `exp002f` | đối chứng: một fill, không stall | ĐẠT | 62 | 63 |
| `exp002g` | đối chứng: gộp trong một fill | SAI, trạng thái | 60 | 61 |

: Kết quả đối chiếu mô hình với RTL trên bảy chuỗi {#tab:exp002}

Cả hai cột tổng chu kỳ đếm từ chu kỳ 0 tới khi yêu cầu cuối hoàn tất, nên so trực tiếp được: cột mô hình lấy trường `cycles` trong `results/compare/<chuỗi>/summary_model.json`, cột RTL lấy sự kiện cuối trong `events_rtl.jsonl` cộng một vì chỉ số chu kỳ trong tệp là 0-based. `experiments/exp002_cycles.py` sinh lại cả bảng vào `results/compare/cycles.json`. Chênh lệch tập trung ở các chuỗi có stall nhiều: `exp002e` lệch 46 chu kỳ; còn `exp002d`, `exp002f` và `exp002g` lệch một chu kỳ, trong đó `exp002d` và `exp002f` không stall. Đó là dấu hiệu hai bên xử lý stall khác nhau, nên chênh lệch này không dùng để suy ra mô hình tương đương cổng với RTL.

Kiểm tra accounting (`accepted = completed + outstanding` mỗi chu kỳ, cuối chuỗi `outstanding = 0`), identity, thứ tự và phantom traffic đạt ở cả hai phía trong cả bảy chuỗi; kiểm tra dữ liệu đạt ở mọi nơi. Ba chuỗi đạt mọi kiểm tra chức năng; bốn chuỗi còn lại sai khác ở trạng thái: ở `exp002b` và `exp002e` RTL ghi nhận gộp trong khi mô hình ghi hit, còn ở `exp002c` và `exp002g` mô hình ghi nhận gộp trong khi RTL ghi hit. Các sai khác tương quan với một số khác biệt cơ chế thấy qua đọc mã, nhưng chưa được xác minh bằng can thiệp; phần dưới trình bày các giả thuyết, không kết luận nhân quả.

**Băng thông refill, `exp002b` và `exp002e`.** Mô hình đặt thời điểm hoàn tất mỗi fill ở 20 chu kỳ sau miss và có thể tiến hành nhiều fill cùng lúc. RTL và testbench phát refill qua một kênh phản hồi, mỗi beat một word. Trong `exp002b`, các beat cuối của bốn fill đầu xuất hiện ở chu kỳ 21, 22, 23, 24 trong mô hình nhưng ở chu kỳ 22, 39, 56, 73 trong RTL, cách nhau đúng 17 chu kỳ trong log RTL — 16 beat cộng một chu kỳ quay lại, khớp với hình học 16 từ mỗi line. Khác biệt này phù hợp với giả thuyết rằng mô hình không phản ánh cùng băng thông refill như RTL; chưa có can thiệp riêng để xác nhận đây là nguyên nhân của sai khác trạng thái.

**Thời điểm tra cứu và trạng thái refill từng word, `exp002c` và `exp002g`.** Khi refill và tra cứu cùng nhắm tới một bank, mô hình hoãn fill một chu kỳ, còn RTL giữ bank bận trong suốt burst và trì hoãn tra cứu. Ở `exp002c`, mô hình tra cứu yêu cầu 4 ở chu kỳ 42 khi fill chưa hoàn tất ở chu kỳ 44 và ghi nhận gộp; RTL tra cứu ở chu kỳ 49 sau khi fill hoàn tất ở chu kỳ 45 và ghi nhận hit. Ở `exp002g`, mô hình tra cứu hai yêu cầu thứ cấp ở chu kỳ 9 và 11, trước khi fill hoàn tất ở chu kỳ 21, nên ghi nhận gộp. RTL trì hoãn chúng tới chu kỳ 25 và 26; khi đó các word được yêu cầu đã hợp lệ theo bit `word_v` của cache pipeline, nên RTL ghi nhận hit.

Hai hiện thực biểu diễn refill khác nhau: `cache_model.py` chỉ đưa tag của cả dòng vào cache khi fill hoàn tất và không mô hình hóa valid từng word; cấu hình `early` thay đổi thời điểm phản hồi chứ không thêm trạng thái dữ liệu từng beat. `cache_pipeline` dùng `word_v` để nhận biết word nào đã về. Vì thời điểm tra cứu trong mô hình và RTL cũng khác nhau, các bản ghi hiện có không tách được ảnh hưởng của bank busy khỏi khác biệt biểu diễn refill từng word. Do đó `exp002g` chưa xác nhận bằng can thiệp, nhưng đọc mã nguồn cho thấy nguyên nhân là lỗi phân loại early-restart trong mô hình: mô hình không biến một request đã có word thành hit như RTL; đây là một sai khác về thời điểm tra cứu và cách mô hình hóa refill, cần kiểm tra bằng can thiệp để xác nhận.

Hai chuỗi đối chứng được thêm sau khi thấy sai khác, với dự đoán ghi trong tệp trace trước khi chạy. `exp002f` dự đoán hai phía khớp khi bỏ các fill tranh nhau; 16/16 lần chấp nhận trùng nhau và các yêu cầu sau fill đều có trạng thái `ok` ở hai phía. `exp002g` dự đoán cả hai phía gộp hai yêu cầu giữa fill vào cùng primary; **dự đoán này không đúng**: mô hình ghi nhận gộp, RTL ghi nhận hit. Phần giải thích trên được hình thành sau khi xem kết quả và đọc mã, chưa được kiểm chứng bằng can thiệp.

Tương đương thời gian không đạt. Cả 16 tra cứu đều lệch ở mọi chuỗi, và mọi lần hoàn tất cũng lệch trừ bốn lần trùng đúng chu kỳ ở `exp002d`. Ở `exp002d` và `exp002f`, nơi bộ điều khiển không stall, mỗi tra cứu chậm đúng một chu kỳ ở RTL. Nơi có stall, toàn bộ phần sau dịch theo stall và độ lệch ở một tra cứu muộn lên tới 10 chu kỳ ở `exp002a`, 29 ở `exp002b`, 12 ở `exp002c`, 30 ở `exp002e` và 16 ở `exp002g`, với độ lệch hoàn tất lớn nhất là 64 chu kỳ. Các bản ghi phù hợp với khác biệt cấu trúc: mô hình đọc mảng trong chu kỳ chấp nhận yêu cầu, còn RTL đăng ký tầng một rồi tầng hai. Tuy nhiên độ lệch một chu kỳ chưa được xác minh bằng một thí nghiệm can thiệp. Mô hình không chính xác theo chu kỳ so với RTL này, nên không dùng tổng số chu kỳ của mô hình làm bằng chứng về số chu kỳ phần cứng.

Phép đối chiếu xác lập rằng ba trong bảy chuỗi khớp mọi kiểm tra chức năng, còn bốn chuỗi có sai khác trạng thái; nó không xác lập nguyên nhân nhân quả của các sai khác. Cần đồng bộ giả định băng thông bộ nhớ, thời điểm tra cứu và trạng thái refill từng word trước khi dùng mô hình để dự đoán số chu kỳ RTL.

Cách tái lập, cho mỗi chuỗi, theo đúng thứ tự vì bộ so đọc bản ghi của cả hai phía:

```text
python experiments/exp002_model.py trace/directed/exp002a.trace
powershell -NoProfile -File harness/exp002_rtl.ps1 trace/directed/exp002a.trace
python experiments/exp002_compare.py exp002a
```

Thay `a` bằng `b` tới `g` để chạy sáu chuỗi còn lại; kết quả nằm trong `results/compare/<chuỗi>/`. Chạy lại một phía trên cùng trace cho ra tệp bản ghi giống hệt từng byte.

## Khiếm khuyết đã biết {#sec-defects}

Một lần rà soát độc lập sau khi đóng băng kết quả đã tái hiện được các trường hợp mất phản hồi, mất yêu cầu bộ nhớ và mất dữ liệu store, cùng vài phép đo mô hình không khớp định nghĩa trong tài liệu. Các trường hợp này nằm ngoài phạm vi testbench hiện có, vì cả hai testbench buộc hai tín hiệu `ready` bằng 1. Danh sách đầy đủ với vị trí dòng và nguyên nhân nằm ở Phụ lục \ref{appendix-defects}.

Bốn nhóm đáng chú ý nhất:

- **Mất phản hồi và mất yêu cầu bộ nhớ khi bị chặn.** Hàng đợi phản hồi lấy phần tử ra mà không kiểm `cpu_rsp_ready`, và `mem_req_valid` chỉ là một xung một chu kỳ trong khi `mem_req_ready` không tham gia đường điều khiển.
- **Mất payload qua replay và qua gộp.** Hàng đợi replay được đẩy với `push_we = 0` và `push_wdata = 0`; nhánh gộp chỉ tăng số waiter nên dữ liệu của store gộp bị bỏ.
- **Đọc sau ghi trên cùng line.** Tầng thứ ba chốt dữ liệu bằng lệnh gán nonblocking trong cùng cạnh clock mà store ghi mảng, nên đọc thấy giá trị cũ.
- **Chính sách ghi chưa khép kín.** Có bit dirty nhưng không có giao dịch ghi trả khi thay line bẩn.

Vì chưa sửa, báo cáo không dùng tính đúng đắn của RTL làm tiền đề cho bất kỳ kết luận hiệu năng nào ở Chương \ref{sec-performance}, và không tuyên bố đây là một cache đã đúng chức năng.

# Đánh giá hiệu năng và kiểm chứng số liệu {#sec-performance}

## Phương pháp và định nghĩa phép đo {#sec-measurement}

Đánh giá tích hợp cần đo CPI và IPC ở cấp CPU; số chu kỳ stall lộ ra theo nguyên nhân; độ trễ hit và thông lượng của cache; số miss đồng thời, mức chiếm dụng MSHR, tỷ lệ gộp miss; xung đột bank; cùng tần số và diện tích nếu có tổng hợp phần cứng. Thời gian phản hồi của một yêu cầu không thay thế cho thông lượng, và mức chiếm dụng MSHR trung bình không cho biết CPU có tận dụng được các miss đó hay không.

Ba mốc thời gian phải tách cho mỗi yêu cầu i: a_i là lúc xuất hiện ở phía phát, b_i là lúc được cache chấp nhận, c_i là lúc phản hồi được tiêu thụ. Quy ước dùng trong báo cáo:

```text
W_i         = b_i − a_i        (thời gian chờ)
L_service,i = c_i − b_i        (thời gian phục vụ)
L_response,i = c_i − a_i       (tổng, bằng W_i + L_service,i)
```

Nếu đo tại lúc `response_valid` được tạo thay vì lúc handshake phản hồi thì phải dùng tên khác, hoặc nêu rõ giả định `response_ready` luôn bằng 1.

Tổng chu kỳ C đo từ đầu cửa sổ tới khi yêu cầu cuối hoàn tất; chu kỳ mỗi yêu cầu là C/N, thông lượng hữu ích là N/C. Tốc độ cải thiện giữa hai cấu hình chạy cùng trace là C_trước / C_sau; tỷ lệ giảm thời gian là (C_trước − C_sau) / C_trước. Không gọi C/N là độ trễ phục vụ trung bình.

## Cấu hình và workload {#sec-configs}

| Cấu hình | Thành phần | Giới hạn khi diễn giải |
|---|---|---|
| C0 | Chặn hoàn toàn, không pipeline | Baseline của mô hình, không phải CPU một chu kỳ mỗi lệnh |
| C1 | Pipeline ba tầng, một MSHR, không gộp | Miss làm dừng tiếp nhận yêu cầu |
| C2 | C1 với bốn MSHR | Không gộp; phải kiểm cách xử lý miss cùng line |
| C3 | C2 thêm gộp miss | So sánh tác động gộp |
| C4 | C3 thêm replay | Stall trong pipeline chuyển thành chờ và thử lại |
| C5 | C4 thêm bốn bank và store buffer | Thay hai yếu tố cùng lúc, không phải thí nghiệm một biến |

: Thang cấu hình C0–C5 {#tab:ladder}

Bước C4 sang C5 thay đồng thời số bank và store buffer, nên kết quả của bước đó chỉ được quy cho cặp yếu tố, không quy riêng cho chia bank.

| Trace | Mô tả | Câu hỏi đánh giá |
|---|---|---|
| `hot-word` | 256 truy cập cùng một từ | Hành vi sau miss đầu và thông lượng khi tái sử dụng |
| `sequential` | 256 từ liên tiếp | Locality theo line và gộp miss |
| `random` | Địa chỉ giả ngẫu nhiên, seed cố định | Áp lực miss; có thể lặp line |
| `line-burst` | Nhóm bốn từ của mỗi line | Secondary miss ở các offset khác nhau |
| `same-bank` | Bước nhảy 256 byte để gây alias bank | Cần trace gốc để biết thứ tự truy cập chính xác |
| `store-load` | Cặp ghi–đọc cùng địa chỉ | Thời gian trong mô hình; dữ liệu phải kiểm riêng ở RTL |
| `mshr-sat` | 256 yêu cầu tới các line độc lập | Bão hòa primary miss |
| `dep-limited` | Phát theo khoảng thời gian cố định | Proxy cho arrival thưa, không mô phỏng phụ thuộc động của CPU |
| `independent` | 256 yêu cầu, tất cả sẵn sàng ở chu kỳ 0 | Cặp đối chứng với `dep-limited`; không phụ thuộc, MLP cao |

: Các trace dùng trong đánh giá {#tab:traces}

`dep-limited` phát theo khoảng thời gian cố định và không được điều khiển bởi kết quả phản hồi trước, nên nó là proxy với arrival thưa, không phải mô phỏng phụ thuộc động của một CPU thật.

Các số hiện có đến từ mô hình chu kỳ Python riêng, với chín trace, mỗi trace 256 yêu cầu; tám trace chỉ đọc và một trace trộn store/load. Trace ngẫu nhiên dùng seed cố định 2506; mỗi cấu hình chạy một lần, không có phép lặp để ước lượng phương sai. Mô hình dùng cache 128 set, 4 way, dòng 64 byte, độ trễ miss 20 chu kỳ và tốc độ phát tối đa một yêu cầu mỗi chu kỳ. MLP là số entry MSHR đang chiếm dụng trung bình trên toàn khoảng đo, kể cả chu kỳ không có miss đang chờ.

## Kết quả C0–C5 {#sec-ladder}

| Cấu hình | `hot-word`: chu kỳ | `hot-word`: chu kỳ/yêu cầu | `random`: chu kỳ | `random`: chu kỳ/yêu cầu |
|---|---:|---:|---:|---:|
| C0 | 532 | 2,08 | 5612 | 21,92 |
| C1 | 279 | 1,09 | 5613 | 21,93 |
| C2 | 276 | 1,08 | 1413 | 5,52 |
| C3 | 258 | 1,01 | 1413 | 5,52 |
| C4 | 258 | 1,01 | 1414 | 5,52 |
| C5 | 258 | 1,01 | 1393 | 5,44 |

: Tổng chu kỳ và chu kỳ mỗi yêu cầu theo cấu hình {#tab:ladder-results}

Bảng \ref{tab:ladder-results} nói bốn điều, và chỉ bốn điều:

1. **Trên `hot-word`, pipeline một mình đã giúp.** 532 xuống 279 chu kỳ, tức 2,08 xuống 1,09 chu kỳ mỗi yêu cầu. Trace này gần như toàn hit sau miss đầu, nên phần lớn cải thiện đến từ việc nhận yêu cầu mỗi chu kỳ thay vì phục vụ tuần tự.
2. **Trên `random`, pipeline một mình không giúp.** 5612 lên 5613 chu kỳ, chênh 0,01 chu kỳ mỗi yêu cầu. Khi mọi yêu cầu đều miss và chỉ có một MSHR, không có yêu cầu độc lập nào để chồng lấp, nên tăng tốc độ nhận không rút ngắn được miss.
3. **Tăng từ một lên bốn MSHR là bước duy nhất đổi mạnh kết quả**, từ 21,93 xuống 5,52 chu kỳ mỗi yêu cầu trên `random`, tức 3,97 lần. Đây là hệ quả trực tiếp của việc chồng lấp miss.
4. **Gộp, replay và bốn bank gần như không đổi kết quả trên `random`.** 5,52 xuống 5,44. Trace này không lặp dòng và xung đột bank chỉ chiếm phần nhỏ, nên không có gì để gộp và không có gì để phân xử.

Chu kỳ mỗi yêu cầu giảm trong khi độ trễ phục vụ tăng là điều có thể xảy ra khi nhiều yêu cầu chồng lấp: C/N đo thông lượng, không đo độ trễ. Với trace ngắn khởi động lạnh, độ trễ phục vụ trung bình còn chịu ảnh hưởng của miss đầu và các waiter, nên không đồng nhất nó với độ trễ hit cố định của pipeline ba tầng.

## Quét MSHR và MLP {#sec-mshr-sweep}

Trên trace `random`, quét MSHR thay đổi dung lượng từ 1 đến 32 trong khi giữ các trường khác theo thiết lập của script. Kết quả:

| Số MSHR | Chu kỳ/yêu cầu | MLP |
|---:|---:|---:|
| 1 | 21,93 | 0,91 |
| 2 | 11,01 | 1,90 |
| 4 | 5,52 | 3,84 |
| 8 | 2,79 | 7,70 |
| 16 | 1,45 | 14,92 |
| 32 | 1,09 | 19,88 |

: Quét số MSHR trên trace `random` {#tab:mshr-sweep}

Cấu hình 32 entry đạt MLP 19,88. Với tốc độ phát tối đa một yêu cầu mỗi chu kỳ và độ trễ miss 20 chu kỳ, mô hình có thể duy trì tối đa khoảng 20 miss đồng thời ở trạng thái bão hòa, nên giá trị này gần giới hạn do tốc độ phát và độ trễ quy định chứ không phải do MSHR còn thiếu. Quét không thử dung lượng lớn hơn 32, nên không khẳng định được điều gì ở trên mức đó.

Đây là một phép quét một trục, không phải phân tích thành phần. Nó không tách được phần nào của mức tăng đến từ việc giảm xung đột tra cứu và phần nào từ việc giữ thêm yêu cầu chờ. Báo cáo dùng chữ "quét" thay vì "ablation" vì lý do đó.

## Quét số bank {#sec-bank-sweep}

Ở phép quét bank, MSHR giữ ở 4, gộp và replay bật, số bank thay đổi từ 1 đến 8. Trên cùng trace `random`:

| Số bank | Chu kỳ/yêu cầu | Xung đột bank |
|---:|---:|---:|
| 1 | 5,52 | 294 |
| 2 | 5,46 | 109 |
| 4 | 5,44 | 56 |
| 8 | 5,44 | 25 |

: Quét số bank trên trace `random` {#tab:bank-sweep}

Số xung đột giảm gần tuyến tính theo số bank nhưng chu kỳ mỗi yêu cầu gần như không đổi. Trên trace này, xung đột không phải nút thắt: sau khi đã có bốn MSHR, thời gian chờ chủ yếu là miss latency chứ không phải tranh cổng. Kết quả này không nói gì về trace có bước nhảy gây alias như `same-bank`, nơi mọi truy cập rơi vào cùng một bank.

Hai bảng quét là hai thiết lập khác nhau, không nên so trực tiếp như một phép thử cùng baseline.

## Ước lượng CPI từ chi phí cache đo được {#sec-cpi-evidence}

Báo cáo không có CPI đo được: chưa có mô phỏng tích hợp CPU-cache và chưa có workload lệnh. Tuy vậy có thể ước lượng CPI bằng cách tách ba thành phần và chỉ lấy đúng một thành phần từ phép đo:

```text
CPI = 1 + f_branch × 2 + f_mem × (chu_kỳ/yêu_cầu − 1)
```

Ba số hạng có nguồn khác nhau và được ghi rõ để không bị đọc như một phép đo:

- `1` là CPI của lõi theo thứ tự lệnh khi không có hazard.
- `f_branch × 2` là phạt điều khiển. Nhánh được giải ở EX theo chính sách chờ kết quả, nên IF/ID bị giữ hai chu kỳ; đây là giả định về vi điều khiển, không phải số đo.
- `f_mem × (chu_kỳ/yêu_cầu − 1)` là phần lộ ra của truy cập cache. Bộ điều khiển nhận một yêu cầu mỗi chu kỳ, nên `chu_kỳ/yêu_cầu − 1` là số chu kỳ trung bình một yêu cầu giữ máy bận thêm. Chỉ số hạng này lấy từ mô hình.

Không có số hạng load-use riêng. Với độ trễ hit 3 chu kỳ, stall load-use đã nằm trong chi phí mỗi yêu cầu khi truy cập trúng; cộng thêm một lần nữa là đếm trùng chu kỳ.

`chu_kỳ/yêu_cầu` được đo trên trace `random`, nơi gần như mọi yêu cầu đều miss. Ba tổ hợp lệnh dưới đây bao một khoảng hợp lý cho mã tuần tự thông thường.

| Thành phần lệnh | `f_mem` | `f_branch` |
|---|---:|---:|
| cân bằng | 0,30 | 0,15 |
| nhiều load | 0,45 | 0,10 |
| nhiều nhánh | 0,25 | 0,25 |

: Ba tổ hợp thành phần lệnh dùng cho ước lượng {#tab:mix}

| Cấu hình | Chu kỳ/yêu cầu | Lộ ra mỗi truy cập | CPI cân bằng | CPI nhiều load | CPI nhiều nhánh |
|---|---:|---:|---:|---:|---:|
| C0 | 21,92 | 20,92 | 7,58 | 10,61 | 6,73 |
| C1 | 21,93 | 20,93 | 7,58 | 10,62 | 6,73 |
| C2 | 5,52 | 4,52 | 2,66 | 3,23 | 2,63 |
| C3 | 5,52 | 4,52 | 2,66 | 3,23 | 2,63 |
| C4 | 5,52 | 4,52 | 2,66 | 3,24 | 2,63 |
| C5 | 5,44 | 4,44 | 2,63 | 3,20 | 2,61 |

: Ước lượng CPI theo cấu hình và tổ hợp lệnh {#tab:cpi}

Bảng \ref{tab:cpi} cho thấy đúng ba điều, trùng với ba quan sát ở Mục \ref{sec-ladder}: pipeline một mình không đổi CPI trên trace này; tăng MSHR từ một lên bốn là bước duy nhất làm CPI đổi mạnh, từ 7,58 xuống 2,66; và gộp, replay cùng bốn bank gần như không đổi CPI.

Ba giới hạn phải đọc cùng bảng: thành phần lệnh là giả định, không phải đo từ chương trình thật; phạt nhánh 2 chu kỳ ứng với chính sách chờ kết quả ở EX, còn một bộ dự đoán nhánh sẽ hạ số hạng này; và phần lộ ra lấy từ mô hình cache, nên kế thừa mọi giới hạn ở Mục \ref{sec-exp-limits}. CPI ở đây là ước lượng có ghi giả định, không phải CPI của một bộ xử lý đã đo.

## Giới hạn thực nghiệm {#sec-exp-limits}

Tính đại diện của workload còn hạn chế, vì trace tổng hợp ngắn và phần lớn chỉ đọc, không đại diện cho chương trình thực, workload đa chương trình hay phân phối MLP của một CPU. Độ trung thực của mô hình cũng bị giới hạn: phép đối chiếu ở Mục \ref{sec-model-rtl} chỉ khớp mọi kiểm tra chức năng ở ba trong bảy chuỗi, còn bốn chuỗi có sai khác trạng thái; khác biệt về băng thông refill, lịch tra cứu và biểu diễn trạng thái từng word là giả thuyết từ đọc mã, chưa xác minh bằng can thiệp, và mô hình lệch thời gian so với RTL nên không dùng để dự đoán số chu kỳ phần cứng. Mỗi cấu hình chỉ chạy một lần, nên không có ước lượng phương sai, và các so sánh dựa trên trace tất định với seed cố định.

Thiết kế tích hợp còn thiếu: chưa có SystemVerilog end-to-end cho cache pipeline, MSHR, bank, hàng đợi load–store và lõi phát lệnh, nên chưa có CPI hay IPC đo được. Kiểm chứng chức năng cũng chưa đầy đủ, vì log smoke test hoặc dấu thành công không thay thế kiểm tra kết quả kiến trúc, thứ tự phản hồi và tính đúng một lần. Nhiều tham số chưa cố định, gồm độ trễ hit, độ trễ bộ nhớ, chính sách ghi, số cổng bank, kích thước hàng đợi và cơ chế phát lệnh; vì thế một cấu hình thay đồng thời nhiều trường không cho phép quy kết thay đổi cho một cơ chế duy nhất. Kết quả cũng thuộc phạm vi đơn lõi nên không chứng minh tính đúng đắn coherence hoặc thứ tự bộ nhớ giữa nhiều lõi, và vì chưa tổng hợp phần cứng, mô phỏng chu kỳ không cho biết timing closure, diện tích hay năng lượng.

# Bàn luận và đánh đổi thiết kế {#sec-discussion}

## MSHR và băng thông phải được xét cùng nhau {#sec-disc-mshr}

Tăng MSHR chỉ hữu ích khi có primary miss độc lập để phát và có băng thông để trả dữ liệu. Khi refill đã bão hòa, entry bổ sung chủ yếu giữ nhiều yêu cầu chờ hơn. Vì vậy cần đo thời gian giữ entry, mức đầy và băng thông từng đường thay vì chọn số MSHR từ riêng tham số độ trễ bộ nhớ.

Chi phí của MSHR gồm lưu trạng thái, so khớp line, chọn entry và danh sách waiter. Tăng số entry làm các cấu trúc này lớn hơn, nhưng không có căn cứ để khẳng định tăng từ 8 lên 32 bắt buộc thêm một tầng pipeline hoặc làm diện tích toàn cache tăng bốn lần. Những kết luận đó cần tổng hợp và phân tích timing.

Gộp đặc biệt phù hợp với truy cập nhiều từ cùng line. Nhưng nó chuyển chi phí từ primary entry sang waiter, đường phản hồi và bảo đảm thứ tự. Một lượng lớn waiter có thể làm một refill hoàn tất dữ liệu mà chưa giải phóng được toàn bộ trạng thái liên quan.

## Banking, replay và phụ thuộc {#sec-disc-bank}

Kết quả quét bank cho thấy cấu hình bank phải đi cùng hàm ánh xạ và workload. Chỉ tăng số bank không xử lý được mọi bước nhảy có alias. Một hệ có một arbiter và một đường phản hồi cũng vẫn bị giới hạn bởi các tài nguyên chung đó.

Replay giúp một yêu cầu bị chặn rời đường hit, nhưng hiệu quả phụ thuộc cách chọn yêu cầu thử lại và khả năng gộp. Một FIFO không bỏ qua đầu hàng có thể làm các yêu cầu đủ điều kiện phía sau phải chờ; một bảng replay linh hoạt hơn cần thêm thông tin phụ thuộc và công bằng. Vì chưa có phân bố đuôi độ trễ, báo cáo không kết luận replay tốt hơn stall về độ trễ trường hợp xấu nhất.

Chuyển tiếp chỉ được dùng khi đã có đúng dữ liệu cần thiết. Với refill, có thể chuyển tiếp beat vừa về nếu giao thức cho phép, nhưng không chuyển tiếp được từ chưa nhận. Với store, có thể lấy byte từ buffer nếu xác định được store cũ gần nhất và dữ liệu đã sẵn sàng; nếu không, chờ là phương án đúng. Tốc độ không được đánh đổi bằng việc trả giá trị chưa xác định.

## Ý nghĩa của các đại lượng hiệu năng {#sec-disc-metrics}

Chu kỳ mỗi yêu cầu và độ trễ phục vụ trả lời hai câu hỏi khác nhau. Trên `hot-word`, chu kỳ mỗi yêu cầu giảm từ 2,08 xuống 1,09 trong khi độ trễ phục vụ tăng từ 2,1 lên 3,1: pipeline nhận được nhiều yêu cầu hơn mỗi chu kỳ, nhưng mỗi yêu cầu đi qua nhiều tầng hơn. Không đồng nhất 3,1 với độ trễ hit cố định của pipeline ba tầng, vì với trace ngắn khởi động lạnh, độ trễ trung bình còn chịu ảnh hưởng của miss đầu và các waiter.

Để đánh giá kỹ thuật trả từ sớm, nên đo độ trễ của load phụ thuộc, phân bố thời gian đáp ứng và thời điểm từ tới hạn về. Để đánh giá một hệ xử lý, cần số lệnh hoàn tất, số chu kỳ và workload thực thi. Các thước đo bổ sung này nằm ngoài dữ liệu hiện có, nhưng chúng chỉ ra rõ phần độ trễ nào thực sự làm CPU chờ.

## Mức hoàn thiện và khả năng khái quát {#sec-disc-completeness}

Đóng góp chắc chắn của hồ sơ hiện tại là mô tả bài toán, kiến trúc mục tiêu, kế hoạch kiểm thử và các bộ kết quả được ghi lại. Những số liệu đó cho thấy các hướng khảo sát có ý nghĩa, đồng thời bộc lộ các điểm cần kiểm lại ở cách đo và ở phần tích hợp.

Thiết kế chưa đủ bằng chứng để gọi là một cache sản xuất hoàn chỉnh: chưa có hợp đồng ngoại lệ và commit, chưa có write-back cho dirty victim, chưa có nhiều nguồn yêu cầu, chưa có đặc tính SRAM đích và chưa có kiểm chứng thứ tự bộ nhớ. Giữ các giới hạn này giúp đánh giá đúng một đồ án ở mức bộ điều khiển, thay vì gán thêm khả năng của các cache công nghiệp được tham khảo.

# Kết luận và hướng phát triển {#sec-conclusion}

## Đối chiếu với mục tiêu {#sec-conclusion-goals}

| Mục tiêu | Kết quả trình bày được | Giới hạn |
|---|---|---|
| Làm rõ cache pipeline | Phân biệt độ trễ, khoảng cách khởi phát và thông lượng | Chưa có timing vật lý của RTL |
| Phân tích xung đột | Tách hazard CPU khỏi tranh tài nguyên và trạng thái cache | Chưa mô hình hóa toàn bộ CPU |
| Đề xuất kiến trúc | Pipeline, MSHR, gộp, replay, chia bank và hàng đợi phản hồi | Store buffer, commit và dirty eviction cần hoàn thiện |
| Đánh giá định lượng | Bảng C0–C5, quét MSHR và bank, ước lượng CPI có giả định | Một lần chạy mỗi cấu hình; chưa phải CPI của CPU |
| Kiểm tính đúng | Bộ TC1–TC12, bảy kịch bản A–G, bảy chuỗi EXP-002 | Thiếu scoreboard đầy đủ cho store; còn bảy khiếm khuyết RTL |

: Kết luận theo mục tiêu đề tài {#tab:conclusion}

Hazard của pipeline và giới hạn của cache có quan hệ với nhau nhưng không phải cùng một vấn đề. Chuyển tiếp, interlock và dự đoán nhánh xử lý phụ thuộc hoặc quyết định luồng lệnh; phân xử bank, MSHR và hàng đợi load–store xử lý tài nguyên cache, miss đang chờ và thứ tự truy cập. Cache pipeline có thể đổi độ trễ lấy thông lượng, còn cache không chặn chỉ giúp CPU nếu lõi tạo được yêu cầu độc lập và giữ đúng quan hệ phụ thuộc.

Trong các trace được công bố, pipeline cải thiện `hot-word`, nhiều MSHR giúp chồng lấp miss, và gộp có ích khi truy cập cùng line. Replay không luôn giảm tổng chu kỳ; chia bank phụ thuộc ánh xạ và trace. Các kết quả này là của mô hình, không đại diện cho IPC hay chi phí vật lý. Điều kiện tiên quyết của thiết kế vẫn là bảo toàn yêu cầu và dữ liệu qua refill, store, eviction và backpressure — và đây chính là phần còn hở.

## Hạn chế còn tồn tại {#sec-conclusion-limits}

Chưa có bộ trace ứng dụng, nên chưa xác nhận được các mốc độ trễ, thời gian giữ MSHR, cửa sổ MLP và waveform trên workload thật. Phép kiểm store–load còn thiếu ca chồng lấn byte và ca store còn chờ. Python và RTL chưa tương đương mô hình refill, và hai bên cũng không tương đương theo chu kỳ. Store buffer, dirty eviction và phạm vi early restart cần bằng chứng riêng. Chưa có kết quả tổng hợp trên đích công nghệ nên không đánh giá được tần số, diện tích hay CPI/IPC.

Bảy khiếm khuyết RTL và bảy khiếm khuyết phép đo ở Phụ lục \ref{appendix-defects} là phần hở lớn nhất. Chúng không làm sai các bảng số liệu đã công bố, vì các bảng đó sinh từ mô hình và từ những đường mà testbench có chạm tới, nhưng chúng chặn việc gọi sản phẩm là đúng chức năng.

## Hướng phát triển theo thứ tự ưu tiên {#sec-conclusion-next}

Hướng phát triển theo thứ tự ưu tiên bắt đầu bằng việc đóng các khiếm khuyết bảo toàn giao dịch: mất phản hồi khi `cpu_rsp_ready` thấp, mất yêu cầu bộ nhớ khi `mem_req_ready` thấp, payload của replay, và payload `post_*` sau refill; mỗi lần sửa phải có test tái hiện thất bại trước khi sửa. Tiếp theo là chốt trạng thái của `store_buffer` trong báo cáo, không để phần tử này tiếp tục là nửa vời giống như một bảng chuyển tiếp vô hạn: hoặc thêm capacity, thời gian sống và commit, hoặc ép nó ở trạng thái mô tả chưa cài đặt. Sau đó là chốt chính sách ghi và dirty eviction, đồng thời bảo vệ way đang nạp hoặc đang được hàng đợi phản hồi tham chiếu.

Bước kế tiếp là thử backpressure ngẫu nhiên, thời gian bộ nhớ biến thiên, burst xen kẽ nếu được hỗ trợ, hàng đợi đầy, và các sự kiện cấp/free đồng thời, vì đây là những đường mà testbench hiện tại không chạm tới. Song song, cần đo riêng thời gian giữ MSHR, băng thông refill, độ trễ phục vụ và số lần thử lại; dùng cùng quy ước để đối chiếu Python với RTL, rồi thiết kế can thiệp cho các giả thuyết từ `exp002b` đến `exp002g`. Sau khi chức năng ổn định, tổng hợp trên một đích cụ thể rồi tích hợp với lõi thực thi lệnh để đo CPI/IPC; coherence và QoS đa lõi là bước mở rộng sau đó.

# Tài liệu tham khảo {.unnumbered #references}

[1] D. A. Patterson and J. L. Hennessy, *Computer Organization and Design: The Hardware/Software Interface, RISC-V Edition*, 2nd ed. Morgan Kaufmann, 2021, ISBN 978-0-12-820331-6.

[2] Cornell University, CS 3410 Course Staff, “Pipelining & Performance,” Spring 2025. [Tài liệu giảng dạy trực tuyến]. <https://www.cs.cornell.edu/courses/cs3410/2025sp/notes/pipelining.html>

[3] J. E. Smith, “A Study of Branch Prediction Strategies,” in *Proceedings of the 8th Annual Symposium on Computer Architecture (ISCA ’81)*, 1981, pp. 135–148.

[4] R. M. Tomasulo, “An Efficient Algorithm for Exploiting Multiple Arithmetic Units,” *IBM Journal of Research and Development*, vol. 11, no. 1, pp. 25–33, Jan. 1967, doi: [10.1147/rd.111.0025](https://doi.org/10.1147/rd.111.0025).

[5] D. Kroft, “Lockup-Free Instruction Fetch/Prefetch Cache Organization,” in *Proceedings of the 8th Annual Symposium on Computer Architecture (ISCA ’81)*, Minneapolis, MN, 1981, pp. 81–87. Available: [ACM Digital Library record](https://dl.acm.org/doi/10.5555/800052.801868).

[6] J. Tuck, L. Ceze, and J. Torrellas, “Scalable Cache Miss Handling for High Memory-Level Parallelism,” in *Proceedings of the 39th Annual IEEE/ACM International Symposium on Microarchitecture (MICRO)*, 2006, pp. 409–422, doi: [10.1109/MICRO.2006.44](https://doi.org/10.1109/MICRO.2006.44).

[7] N. P. Jouppi, “Improving Direct-Mapped Cache Performance by the Addition of a Small Fully-Associative Cache and Prefetch Buffers,” in *Proceedings of the 17th Annual International Symposium on Computer Architecture*, 1990, pp. 364–373, doi: [10.1109/ISCA.1990.134547](https://doi.org/10.1109/ISCA.1990.134547).

[8] G. Vavouliotis, G. Chacon, L. Alvarez, P. V. Gratz, D. A. Jimenez, and M. Casas, “Page Size Aware Cache Prefetching,” in *Proceedings of the 55th IEEE/ACM International Symposium on Microarchitecture (MICRO)*, 2022, pp. 956–974, doi: [10.1109/MICRO56248.2022.00070](https://doi.org/10.1109/MICRO56248.2022.00070).

[9] RISC-V International, “RVWMO Memory Consistency Model, Version 2.0,” RISC-V Ratified Specifications Library. [Đặc tả kỹ thuật trực tuyến]. <https://docs.riscv.org/reference/isa/unpriv/rvwmo.html>

[10] C. Fuguet, “HPDcache: Open-Source High-Performance L1 Data Cache for RISC-V Cores,” in *Proceedings of the 20th ACM International Conference on Computing Frontiers (CF)*, 2023, pp. 377–378, doi: [10.1145/3587135.3591413](https://doi.org/10.1145/3587135.3591413).

[11] OpenHW Group, “Architecture,” *HPDcache User Guide*, v1.0.1. [Tài liệu kỹ thuật trực tuyến]. <https://openhw-group-cv-hpdcache.readthedocs-hosted.com/architecture.html>

[12] S. Xu, S. Lu, Z. Shao, X. Liao, and H. Jin, “MiCache: An MSHR-Inclusive Non-Blocking Cache Design for FPGAs,” in *Proceedings of the 2024 ACM/SIGDA International Symposium on Field-Programmable Gate Arrays (FPGA ’24)*, 2024, pp. 22–32, doi: [10.1145/3626202.3637571](https://doi.org/10.1145/3626202.3637571).

[13] M. Vemmou and A. Daglis, “MORIA: Mining the Cache for Miss Parallelism,” accepted author manuscript, 59th IEEE/ACM International Symposium on Microarchitecture (MICRO), 2026. Hồ sơ tác giả: <https://www.research.ed.ac.uk/en/publications/moria-mining-the-cache-for-miss-parallelism/>

[14] Z. Ye, Y. Zhang, P. Wang, T. Lu, Z. Li, Z. Yu, and M. Wang, “NBCache: An Efficient and Scalable Non-Blocking Cache for Coherent Multi-Chiplet Systems,” in *Proceedings of the 31st Asia and South Pacific Design Automation Conference (ASP-DAC)*, 2026, doi: [10.1109/ASP-DAC66049.2026.11420550](https://doi.org/10.1109/ASP-DAC66049.2026.11420550).

[15] S. Wu, X. Zhang, Y. Xu, Y. Zhao, T. Lu, and M. Chen, “S-MSHR: A Scalable MSHR Architecture Using Cache Tag Data-Ready Bits and Index Queues,” in *Proceedings of the 2026 IEEE 26th International Symposium on Cluster, Cloud and Internet Computing (CCGrid)*, 2026, pp. 462–471, doi: [10.1109/CCGrid68966.2026.00055](https://doi.org/10.1109/CCGrid68966.2026.00055).

[16] P. K. Valsan, H. Yun, and F. Farshchi, “Taming Non-Blocking Caches to Improve Isolation in Multicore Real-Time Systems,” in *Proceedings of the IEEE Real-Time and Embedded Technology and Applications Symposium (RTAS)*, 2016, doi: [10.1109/RTAS.2016.7461361](https://doi.org/10.1109/RTAS.2016.7461361).

[17] C. Sullivan, A. Manley, M. Alian, and H. Yun, “Per-Bank Bandwidth Regulation of Shared Last-Level Cache for Real-Time Systems,” in *Proceedings of the IEEE Real-Time Systems Symposium (RTSS)*, 2024, pp. 336–348, doi: [10.1109/RTSS62706.2024.00036](https://doi.org/10.1109/RTSS62706.2024.00036).

[18] H. Yun, G. Yao, R. Pellizzoni, M. Caccamo, and L. Sha, “MemGuard: Memory Bandwidth Reservation System for Efficient Performance Isolation in Multi-Core Platforms,” in *Proceedings of the IEEE Real-Time and Embedded Technology and Applications Symposium (RTAS)*, 2013, pp. 55–64, doi: [10.1109/RTAS.2013.6531079](https://doi.org/10.1109/RTAS.2013.6531079).

[19] Mã nguồn mô hình cache, RTL SystemVerilog, trace, sweep và các bản ghi so sánh mô hình-RTL của dự án. Nguồn repository nội bộ, không phải ấn phẩm độc lập.

# Phụ lục A. Kế hoạch làm việc của nhóm {#appendix-plan .unnumbered}

Kế hoạch được trình bày theo thứ tự công việc và đầu ra, vì tài liệu phân công giữa kỳ không nêu ngày hoàn thành.

| Giai đoạn | Công việc và đầu ra | Phụ trách theo kế hoạch |
|---|---|---|
| 1. Nền tảng và thuật ngữ | Thống nhất ví dụ pipeline, các loại hazard và thuật ngữ dùng trong báo cáo. | Đăng |
| 2. Giải pháp phía lõi | Mô tả chuyển tiếp, stall/interlock, dự đoán nhánh và giới hạn của pipeline đơn giản. | Vũ Anh |
| 3. Cache pipeline | Mô tả tổ chức cache, phân bank, MSHR và các giả định thiết kế. | Huy, Thái |
| 4. Thực nghiệm và phân tích | Chạy sweep mô hình, kiểm tra demo RTL, đối chiếu hai hiện thực và ghi rõ giới hạn kết quả. | Minh chủ trì; cả nhóm |
| 5. Biên tập và hoàn thiện | Ghép các phần, kiểm tra lập luận và trích dẫn, chuẩn hóa định dạng, chuẩn bị bản nộp. | Minh điều phối; cả nhóm rà soát |
| 6. Thuyết trình và trình diễn | Trình bày bối cảnh, bài toán, giải pháp và mô phỏng/demo theo hướng dẫn môn học. | Cả nhóm |

: Kế hoạch làm việc theo giai đoạn {#tab:plan}

| Rủi ro | Ảnh hưởng | Cách xử lý |
|---|---|---|
| Kết quả RTL và mô hình không tương đương theo chu kỳ | Không dùng được số chu kỳ RTL để kiểm chứng số của mô hình | Báo cáo riêng hai lớp kết quả; chỉ dùng mô hình cho so sánh giữa các cấu hình |
| Khiếm khuyết RTL chưa đóng | Không được tuyên bố cache đúng chức năng | Liệt kê công khai ở Phụ lục C; giới hạn mọi kết luận hiệu năng |
| Thiếu CPU tích hợp | Không có CPI/IPC đo được | Chỉ đưa ước lượng CPI với giả định ghi rõ |
| Phụ thuộc công cụ | Build và số liệu không tái lập được trên máy khác | Ghi phiên bản và seed; script kiểm tra tính nhất quán giữa các tài liệu |

: Rủi ro và cách xử lý {#tab:risks}

# Phụ lục B. Quy trình tái lập thực nghiệm {#appendix-repro .unnumbered}

Mọi bước dưới đây chạy từ thư mục gốc của kho, trên Windows với Python 3.14, Icarus Verilog 14.0, pandoc 3.11 và TeX Live 2025.

```text
python model\cache_model.py                 # thang C0–C5 và hai phép quét
python experiments\sweep.py                 # results/sweep*.json
python experiments\pairs.py                 # results/pairs.json
python experiments\manifest.py              # results/manifest.json
python experiments\check_preload.py         # kiểm tra chính sách preload
python experiments\cpi.py                   # results/cpi.json
python experiments\exp002_cycles.py         # results/compare/cycles.json
python check\check_docs.py                  # cổng nhất quán giữa các tài liệu
powershell -NoProfile -File report-final\build_report.ps1
powershell -NoProfile -File slides\build.ps1
```

Bảng \ref{tab:evidence-required} nêu bằng chứng cần có cho một lần tái lập đầy đủ, kể cả những nhóm chưa có.

| Nhóm kiểm | Điều kiện hoàn tất | Tệp minh chứng |
|---|---|---|
| Mô hình C0–C5 | Đủ trace, đúng tham số, định nghĩa timestamp và MLP | `results/*.json`, `results/model_run.txt` |
| Demo A–G | Tất cả assertion bật, không mất hoặc lặp phản hồi | Log đầy đủ và mã thoát |
| Chín trace | Scoreboard theo ID, offset và dữ liệu | Trace đầu vào, log từng trace |
| `reuse` | Có hit lại và refill sau eviction đúng dữ liệu | Log và trạng thái victim |
| Dirty eviction | Store, ép thay line, đọc lại đúng từ bộ nhớ | Scoreboard có cập nhật store và write-back |
| Kiểm thử âm | Lỗi chèn được phép kiểm phát hiện | Cờ build và kết quả kiểm âm |
| Backpressure và burst | Payload ổn định, hoàn tất từng beat đúng handshake | CSV hoặc VCD/FST của cùng lần chạy |

: Bằng chứng cần có cho một lần tái lập {#tab:evidence-required}

# Phụ lục C. Nhật ký khiếm khuyết {#appendix-defects .unnumbered}

Danh sách dưới đây là kết quả một lần rà soát độc lập sau khi đóng băng kết quả, được đối chiếu lại với mã nguồn hiện tại. Không mục nào đã được sửa. Mức P1 nghĩa là mất giao dịch hoặc trả sai dữ liệu trên một giao diện thiết kế đã công bố.

| Mã | Mức | Hiện tượng | Nguyên nhân | Vị trí |
|:---|:----|:----------------|:----------------|:-------------------|
|---|---|---|---|---|
| R1 | P1 | CPU giữ `cpu_rsp_ready` thấp khi miss hoàn tất rồi bật lại: nhận 1 yêu cầu, nhận 0 phản hồi | `rspq_pop` không xét `cpu_rsp_ready` | `cache_top.sv:287` |
| R2 | P1 | `mem_req_ready` thấp lúc phát miss: 1 xung valid, 0 handshake, CPU không có phản hồi | `mem_req_valid = alloc` chỉ là xung một chu kỳ; cổng `mem_req_ready` không được đọc | `cache_top.sv:260` |
| R3 | P1 | Load miss A rồi store A khi line còn chờ: sau refill load đọc giá trị bộ nhớ | Nhánh gộp chỉ tăng waiter, không lưu dữ liệu và byte-enable của store | `mshr_controller.sv:160` |
| R4 | P1 | MSHR đầy, store thứ năm đi qua replay: đọc lại nhận giá trị bộ nhớ | Hàng đợi replay được đẩy với `push_we = 0`, `push_wdata = 0` | `cache_top.sv:330` |
| R5 | P1 | Store rồi load cùng địa chỉ ở hai chu kỳ liền nhau: load nhận giá trị cũ | Tầng ba chốt mảng bằng lệnh gán nonblocking trong cùng cạnh store ghi mảng | `cache_pipeline.sv:224` |
| R6 | P1 | Store miss ở entry 1: sau refill đọc lại nhận giá trị bộ nhớ | `post_d1` chỉ trễ valid; `post_addr/data/be` vẫn lấy theo `refill_idx` có thể đã bị cấp lại | `cache_top.sv:255` |
| R7 | P1 nếu công bố hỗ trợ ghi và thay line | Store, hai line khác cùng set đẩy line ra, đọc lại: mất giá trị đã ghi | Có bit dirty nhưng không có giao dịch ghi trả; way nạn nhân bị ghi đè trực tiếp | `cache_pipeline.sv:274` |

: Khiếm khuyết RTL đã biết {#tab:defects-rtl}

| Mã | Hiện tượng | Vị trí |
|:---|:-----------------------------------------|:-------------------|
|---|---|---|
| M1 | C0 cộng chi phí phục vụ vào đồng hồ thay vì đo tới lúc có phản hồi, nên thời gian chờ không xuất hiện | `cache_model.py:202` |
| M2 | Đường replay ghi đè `start` và `accept_cycle`, nên thời gian phục vụ tính lại từ lần thử sau | `cache_model.py:263, 298` |
| M3 | Với `early=True`, cửa sổ đo kết thúc ở phản hồi cuối chứ không phải khi tài nguyên được giải phóng | `cache_model.py:269` |
| M4 | `hit_rate()` trả `(hits + merges)/n` dưới dạng phần trăm; định nghĩa nay đã khớp tài liệu nhưng vẫn tính cả merges và bỏ qua retry hit, nên không phải tỉ lệ "yêu cầu không cần bộ nhớ" như tên gọi | `cache_model.py:92` |
| M5 | Sau tối đa hai lần hoãn, refill vẫn chạy dù bank bận, mâu thuẫn giả định một cổng | `cache_model.py:316` |
| M6 | `store_pending` không bao giờ được giải phóng, nên store buffer thành bảng chuyển tiếp vĩnh viễn | `cache_model.py:344` |
| M7 | Manifest kết luận word offset không đổi từ `addr & 3`, nhưng đó là byte offset trong word | `manifest.py:57` |

: Khiếm khuyết phép đo đã biết {#tab:defects-model}

Ba điểm hở của bộ so sánh cần đóng trước khi dùng nó làm bằng chứng: accounting gom sự kiện vào từ điển theo ID nên một accept và hai complete vẫn thỏa; một cặp checkpoint trùng chu kỳ được tính là khớp mà không so trạng thái; và chỉ sự kiện đầu của mỗi cặp (yêu cầu, loại) được so, nên các lần thử lại không được kiểm theo thứ tự. Cổng nhất quán tài liệu cũng chỉ đọc năm tệp thiết kế, không đọc báo cáo và slide, nên một lần PASS không có nghĩa là bản nộp đã thống nhất.

