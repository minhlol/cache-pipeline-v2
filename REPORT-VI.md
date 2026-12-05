---
title: "Pipeline hóa cache và phòng tránh hazard trong bộ xử lý pipeline"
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
header-includes:
  - \usepackage{microtype}
  - \setlength{\emergencystretch}{3em}
  - \usepackage{etoolbox}
  - \AtBeginEnvironment{longtable}{\small\singlespacing}
---

# Đóng góp của các thành viên {#contributions .unnumbered}

Bảng dưới đây xếp đóng góp từ cao xuống thấp, tổng bằng 100%. Cột bằng chứng ghi khối lượng đã bàn giao, đếm được trong bản nháp từng phần và trong báo cáo này; tỷ lệ là quyết định của nhóm, không phải số giờ làm việc và không phải điểm số. Ba phần đứng đầu chiếm phần lớn khối lượng vì mỗi phần trong số đó vừa viết nội dung gốc vừa gánh việc dùng chung: Minh ghép bản cuối, dựng mô hình, script và slide; Đăng giữ phần lý thuyết dài nhất; Huy giữ phần cache mà Mục 2.6–2.8 dựa vào.

| Thành viên | Tỷ lệ | Phần đã bàn giao | Bằng chứng định lượng |
|---|---:|---|---|
| Minh | 30% | Tích hợp và biên tập; mở đầu, phân tích CPI, bàn luận, kết luận, tài liệu tham khảo, phụ lục; mô hình, script, hình vẽ, slide | Bản báo cáo này; mô hình 27 KB và 8 script; 4 hình; bộ so khớp EXP-002; slide 24 trang; chạy đối chiếu cả bảy chuỗi |
| Đăng | 24% | Nguyên lý pipeline, ba nhóm hazard, thuật ngữ; nguồn cho Mục 2 | 12 trang, §2.1–2.10, 2 hình, 7 bảng, 2 nguồn |
| Huy | 20% | Cache cơ bản, AMAT, cache pipeline, chia bank; nền cho Mục 2.6–2.8 | 3 trang đặc, §4.1–4.5, 1 hình, 2 bảng |
| Thái | 13% | Cache không chặn, MSHR, hazard bộ nhớ, nạp trước | 5 trang, §5.1–5.4, 3 hình, 1 bảng, 5 nguồn |
| Vũ Anh | 13% | Phòng tránh hazard trong lõi | 6 tiểu mục, 4 hình, 2 bảng, 5 nguồn IEEE; khoảng một nửa trùng nội dung với Part 1 nên phần độc lập nhỏ hơn số trang |

Hai phần cuối có khối lượng đáng kể nhưng phần lớn nội dung hoặc trùng với phần khác, hoặc nằm ngoài phạm vi được đo: điều khiển hazard trong lõi đã có trong Part 1, còn hàng đợi load/store và nạp trước chưa được cài trong RTL. Tỷ lệ phản ánh đóng góp cho báo cáo cuối, không phải nỗ lực đọc tài liệu.

Ba việc chung mà cả nhóm cùng làm không tính riêng vào tỷ lệ trên: thống nhất ví dụ bốn lệnh RISC-V, rà soát chéo trích dẫn và hình vẽ, và tổng duyệt bài thuyết trình.

Hai điều bảng này không nói: nó không xếp hạng chất lượng chuyên môn của từng phần, và nó không thay cho việc nhóm xác nhận lại tỷ lệ trước khi nộp. Tỷ lệ được chốt theo khối lượng bàn giao tính đến ngày 05/12/2026.

\newpage

# Tóm tắt {#abstract .unnumbered}

Pipeline tăng thông lượng lệnh bằng cách cho nhiều lệnh cùng tồn tại ở các giai đoạn khác nhau, nhưng hazard cấu trúc, dữ liệu và điều khiển có thể buộc pipeline chờ hoặc hủy công việc đã nạp. Hệ thống nhớ tạo thêm giới hạn về độ trễ cache, xung đột bank, số miss đang chờ và thứ tự load/store. Báo cáo tổng hợp các cơ chế xử lý những giới hạn này và đề xuất một thiết kế gồm cache dữ liệu hai giai đoạn, bốn bank, MSHR, hàng đợi load/store và đường chuyển tiếp dữ liệu. Các cấu hình này là điểm khởi đầu để đánh giá, không phải kết quả tối ưu. Kết quả định lượng từ các sweep mô hình Python được trình bày riêng với kiểm tra chức năng của hai demo SystemVerilog; chưa có kiến trúc CPU-cache tích hợp, nên không có CPI, tần số, diện tích hay năng lượng đo được. Báo cáo chỉ đưa ra một ước lượng CPI dựa trên chi phí cache đo được và một thành phần lệnh giả định, với giả định ghi rõ. Phép đối chiếu mô hình-RTL trên bảy chuỗi (112 yêu cầu) khớp mọi kiểm tra chức năng ở ba chuỗi và có sai khác trạng thái ở bốn chuỗi; các giải thích từ đọc mã chưa được xác minh bằng can thiệp.

**Từ khóa:** pipeline, hazard, cache pipeline, cache không chặn, MSHR, load/store queue, CPI.

# Giới thiệu, đặt vấn đề {#sec-intro}

Pipeline năm tầng thường được mô tả bằng các giai đoạn nạp lệnh (IF), giải mã (ID), thực thi (EX), truy cập bộ nhớ (MEM) và ghi kết quả (WB). Khi các giai đoạn hoạt động đồng thời, nhiều lệnh có thể được xử lý trong cùng một chu kỳ. Tuy nhiên, thông lượng lý tưởng chỉ đạt được khi lệnh không phải chờ dữ liệu, không tranh chấp tài nguyên và không đi sai đường điều khiển [1].

Hazard dữ liệu xuất hiện khi lệnh sau cần kết quả chưa sẵn sàng; hazard điều khiển xuất hiện khi chưa biết địa chỉ lệnh kế tiếp; hazard cấu trúc xuất hiện khi nhiều thao tác cần cùng một tài nguyên. Cache làm giảm thời gian truy cập bộ nhớ so với bộ nhớ chính, nhưng cache cũng có độ trễ, giới hạn số cổng và khả năng xảy ra trượt. Khi cache chặn pipeline trong suốt một lần trượt, chi phí đó có thể lấn át lợi ích của các kỹ thuật xử lý hazard bên trong lõi.

Báo cáo tập trung vào ba câu hỏi:

1. Những kỹ thuật nào xử lý hazard dữ liệu, điều khiển, tài nguyên và thứ tự truy cập bộ nhớ?
2. Cache pipeline, chia bank và cache không chặn tương tác thế nào với load-use, MSHR và hàng đợi load/store?
3. Cần thiết kế và đo lường những gì trước khi có thể kết luận một kiến trúc tích hợp cải thiện hiệu năng?

Đầu ra của giai đoạn này là tổng hợp tài liệu và một kiến trúc thử nghiệm có thể triển khai, không phải tuyên bố về cơ chế mới. Các nội dung dưới đây dùng một ví dụ RISC-V năm tầng thống nhất. Mô hình cache Python và lõi MIPS có trong các tài liệu dự án được xem là nguồn chứng cứ riêng; chúng không được coi là cùng một hệ thống.

# Nền tảng: pipeline của vi xử lý và kiến trúc cache {#sec-background}

## Pipeline năm tầng và các nhóm hazard {#sec-pipeline}

Trong pipeline thực thi theo thứ tự lệnh, IF nạp lệnh; ID giải mã và đọc thanh ghi; EX thực hiện phép toán hoặc tính địa chỉ; MEM truy cập cache dữ liệu; WB ghi kết quả. Thanh ghi pipeline giữ dữ liệu và tín hiệu điều khiển giữa các tầng. Mỗi tầng cần hoàn thành đúng công việc của lệnh đang đi qua nó, hoặc phải được giữ lại hay xóa khi có hazard [1].

| Tầng | Việc của tầng | Tài nguyên chính |
|---|---|---|
| IF | Nạp lệnh tại PC, tính PC kế tiếp | Bộ nhớ lệnh, bộ cộng PC |
| ID | Giải mã, đọc toán hạng, mở rộng immediate | Tập thanh ghi, bộ giải mã |
| EX | Tính toán ALU, tính địa chỉ hiệu dụng, so sánh nhánh | ALU, bộ cộng nhánh |
| MEM | Đọc hoặc ghi cache dữ liệu | Cache dữ liệu, hàng đợi bộ nhớ |
| WB | Ghi kết quả về tập thanh ghi | Cổng ghi tập thanh ghi |

Bốn thanh ghi pipeline giữ cả dữ liệu lẫn tín hiệu điều khiển, để một lệnh vẫn đúng khi các lệnh khác chen vào giữa:

| Thanh ghi | Nội dung được giữ |
|---|---|
| IF/ID | Lệnh vừa nạp, địa chỉ lệnh, PC kế tiếp |
| ID/EX | Toán hạng đọc từ tập thanh ghi, immediate, số hiệu thanh ghi đích, tín hiệu điều khiển |
| EX/MEM | Kết quả ALU hoặc địa chỉ hiệu dụng, dữ liệu cần ghi, tín hiệu đọc/ghi bộ nhớ |
| MEM/WB | Dữ liệu đọc từ cache hoặc kết quả ALU, số hiệu đích, tín hiệu cho phép ghi |

Chu kỳ xung tối thiểu do đường tổ hợp chậm nhất cộng trễ clock-to-Q, thời gian setup và bất định xung quyết định; cân bằng độ trễ giữa các tầng là mục tiêu thiết kế, và tầng chậm nhất đặt giới hạn cho toàn pipeline [1].

Ba nhóm hazard cơ bản là:

- **Cấu trúc:** nhiều lệnh cùng cần một tài nguyên trong một chu kỳ, chẳng hạn IF và MEM cùng dùng một bộ nhớ một cổng.
- **Dữ liệu:** một lệnh cần kết quả của lệnh trước. Trong pipeline thực thi theo thứ tự, phụ thuộc đọc sau ghi (RAW) là phụ thuộc cần xử lý trực tiếp. Phụ thuộc ghi sau đọc (WAR) và ghi sau ghi (WAW) là phụ thuộc tên, chỉ thành vấn đề khi cho phép thực thi hoặc hoàn tất ngoài thứ tự.
- **Điều khiển:** nhánh hoặc lệnh nhảy làm thay đổi PC; trước khi biết kết quả, pipeline có thể nạp các lệnh sai đường.

Ví dụ dùng xuyên suốt:

```text
lw   x1, 0(x2)
add  x3, x1, x4
sub  x5, x3, x6
beq  x5, x0, L
```

`add` phụ thuộc vào dữ liệu do `lw` nạp; `sub` phụ thuộc vào `add`; `beq` cần kết quả của `sub` để quyết định nhánh. Ví dụ này cho thấy phụ thuộc dữ liệu và điều khiển có thể nối tiếp nhau. Số chu kỳ cụ thể phụ thuộc vào vị trí giải quyết nhánh, thời điểm dữ liệu cache sẵn sàng, đường chuyển tiếp và chính sách stall; không nên gán một con số cố định nếu chưa xác định các giả định đó [1].

Ba loại phụ thuộc khác nhau ở chỗ chúng ràng buộc điều gì. RAW ràng buộc giá trị: `add x3, x1, x4` phải nhận x1 mới. WAR ràng buộc thứ tự đọc trước ghi, ví dụ `add x5, x1, x2` rồi `addi x1, x0, 7`; nếu lệnh trẻ ghi x1 trước khi lệnh cũ đọc, lệnh cũ nhận sai giá trị. WAW ràng buộc thứ tự hai lần ghi, ví dụ `mul x1, x2, x3` rồi `addi x1, x0, 7`; nếu lệnh chậm hoàn tất sau, giá trị cuối cùng sai thứ tự chương trình. Pipeline năm tầng phát hành theo thứ tự đọc ở ID và ghi ở WB nên WAR và WAW không xảy ra; chúng xuất hiện khi thực thi ngoài thứ tự, và được xử lý bằng đổi tên thanh ghi hoặc hoàn tất theo thứ tự [1], [3].

## Stall, bubble và khối phát hiện hazard {#sec-stall}

**Stall và bubble** giữ các lệnh chưa thể chạy ở IF/ID và đưa một thao tác rỗng vào tầng thích hợp, trong khi các lệnh cũ hơn tiếp tục hoàn tất. Cách này tương đối đơn giản nhưng tiêu tốn chu kỳ.

Khối phát hiện hazard đặt ở tầng ID so sánh hai thanh ghi nguồn của lệnh đang giải mã với thanh ghi đích của các lệnh phía trước, và chỉ coi là xung đột khi lệnh phía trước thực sự ghi (`RegWrite = 1`) và đích khác `x0`. Khi có xung đột, phần cứng làm ba việc trong cùng chu kỳ: giữ PC và IF/ID, ép các tín hiệu điều khiển vào ID/EX về 0 để tạo bubble, và để các tầng sau tiếp tục chạy. Nếu tập thanh ghi ghi ở nửa đầu chu kỳ và đọc ở nửa sau, mỗi phụ thuộc liền kề không có chuyển tiếp tốn hai chu kỳ chờ.

![Đường dữ liệu pipeline năm tầng với hai đường chuyển tiếp về EX và khối phát hiện hazard ở tầng ID.](figures/fig1_pipeline.pdf){#fig:pipeline width=100%}

Hình \ref{fig:pipeline} đặt khối phát hiện hazard bên dưới tầng ID, nơi nó so thanh ghi nguồn của lệnh đang giải mã với đích của lệnh đang ở EX. Với chuỗi bốn lệnh ở trên, nếu chỉ chèn bong bóng cho cả ba phụ thuộc thì thời gian chạy là 14 chu kỳ thay vì 8 chu kỳ lý tưởng. Mục \ref{sec-forwarding} trình bày cách chuyển tiếp rút con số đó xuống 9 chu kỳ.

## Chuyển tiếp dữ liệu và nút thắt load-use {#sec-forwarding}

**Forwarding** đưa kết quả từ các thanh ghi pipeline phía sau về đầu vào cần dữ liệu, thay vì chờ ghi rồi đọc lại tập thanh ghi. Hai đường thường dùng là EX/MEM → EX cho kết quả ALU vừa tính và MEM/WB → EX cho dữ liệu vừa đọc hoặc vừa ghi. Khi cả hai cùng thỏa, đường EX/MEM được ưu tiên vì nó mang giá trị mới hơn. Hình \ref{fig:pipeline} đã vẽ hai đường này trên đường dữ liệu.

Forwarding loại bỏ stall cho phụ thuộc ALU-to-ALU nhưng không thể cung cấp dữ liệu load trước khi cache trả dữ liệu: kết quả load chỉ có sau tầng MEM, trong khi ALU cần toán hạng ở đầu EX. Vì vậy phụ thuộc load-use vẫn cần đúng một chu kỳ chờ, với điều kiện phát hiện là lệnh đang ở EX là load, đích khác `x0`, và lệnh ở ID thực sự dùng thanh ghi đích đó. Điều kiện thứ ba quan trọng: nếu chỉ so bit trường nguồn mà không biết lệnh có dùng trường đó hay không, các bit immediate sẽ bị đọc nhầm thành số hiệu thanh ghi [1].

![Lịch thực thi chuỗi bốn lệnh với chuyển tiếp: chu kỳ 4 giữ `add` ở ID và chèn bubble, sau đó dữ liệu load được chuyển tiếp.](figures/fig2_load_use.pdf){#fig:timing width=100%}

Hình \ref{fig:timing} cho thấy kết quả trên chuỗi bốn lệnh: chỉ còn một chu kỳ chờ ở cặp `lw`–`add`, và toàn chuỗi hoàn tất trong 9 chu kỳ thay vì 14. Độ dài khoảng chờ này phụ thuộc trực tiếp vào độ trễ của cache. Nếu cache L1 được pipeline hóa với độ trễ trúng 2–3 chu kỳ thay vì 1, số chu kỳ chờ sau `lw` tăng tương ứng; nếu `lw` trượt cache, chi phí miss mới là yếu tố chi phối.

## Sắp xếp lệnh tĩnh và dự đoán nhánh {#sec-schedule}

**Sắp xếp lệnh tĩnh** đặt một lệnh độc lập vào khe ngay sau load để che chu kỳ chờ load-use mà không tốn phần cứng. Với chuỗi năm lệnh có thêm `add x7, x8, x9`, việc đưa lệnh này lên ngay sau `lw` đưa thời gian chạy từ 10 xuống 9 chu kỳ, tức xóa hẳn chu kỳ chờ. Cách này bị giới hạn bởi ba yếu tố: khối cơ bản thường ngắn nên ít lệnh độc lập, đảo lệnh làm tăng áp lực thanh ghi, và trình biên dịch không chứng minh được hai con trỏ có trỏ cùng ô nhớ hay không nên khó đưa `lw` lên trước `sw` cũ hơn [1].

**Dự đoán nhánh** cho phép nạp lệnh trước khi biết kết quả rẽ nhánh. Ba mức thường gặp: dự đoán tĩnh, gồm dừng chờ và dự đoán không rẽ; bộ đếm bão hòa 1 bit và 2 bit, trong đó bộ 2 bit chỉ đổi hướng sau hai lần sai liên tiếp nên giảm số lần đoán sai khi thoát vòng lặp; và bộ đệm đích rẽ nhánh BTB, lưu cặp PC và địa chỉ đích để nạp thẳng đích ngay chu kỳ sau. Bộ dự đoán tương quan dùng thêm lịch sử các nhánh trước, vì kết quả một nhánh thường phụ thuộc nhánh vừa chạy [1], [2].

Dự đoán sai cần hủy các lệnh sai đường và nạp lại từ đích đúng. Nếu nhánh được giải quyết ở EX, phạt là hai chu kỳ; đẩy phép so sánh lên ID giảm phạt còn một chu kỳ nhưng lại thêm một phụ thuộc ALU-to-nhánh cần đường chuyển tiếp riêng. Tăng độ sâu pipeline làm tăng lượng công việc phải hủy, nên độ chính xác dự đoán phải được xem cùng chi phí phục hồi [1].

## Lập lịch động và đổi tên thanh ghi {#sec-dynamic}

**Lập lịch động** cho phép lệnh độc lập tiếp tục tiến triển khi lệnh khác đang chờ toán hạng. Khi một lệnh đứng đầu pipeline bị kẹt vì `lw` trượt cache, các lệnh phía sau vẫn có thể chạy nếu phần cứng tự sắp xếp thứ tự thực thi. Cái giá là hai phụ thuộc tên WAR và WAW quay lại, và cần cơ chế bảo toàn trạng thái kiến trúc.

| Cơ chế | Điều kiện tiên quyết | Loại bỏ được | Chi phí |
|---|---|---|---|
| Scoreboard | Tách phát hành và đọc toán hạng | Chạy ngoài thứ tự trong giới hạn | Bảng trạng thái trung tâm; vẫn dừng ở WAR và WAW |
| Tomasulo | Trạm đặt chỗ, bus dữ liệu chung | WAR và WAW nhờ đổi tên ngầm | Mạch so sánh kết hợp (CAM), nhiều cổng đọc |
| Tomasulo cộng ROB | Thêm hàng đợi hoàn tất theo thứ tự | Ngoại lệ chính xác và khôi phục sau đoán sai | Diện tích và độ phức tạp kiểm chứng cao nhất |

Tomasulo mô tả một thuật toán khai thác nhiều đơn vị số học; các thiết kế hiện đại thường kết hợp lập lịch, đổi tên thanh ghi và hoàn tất theo thứ tự để duy trì trạng thái kiến trúc chính xác [3], [1]. Những cơ chế này giảm một số giới hạn của lõi phát lệnh theo thứ tự nhưng làm tăng trạng thái, điều khiển và chi phí kiểm chứng. Chúng cũng là điều kiện để cache không chặn có ích: chỉ khi lõi phát được yêu cầu độc lập thì nhiều miss mới có thể cùng tồn tại [5].

## Tổ chức cache và cách tách địa chỉ {#sec-cache-org}

Cache lưu các dòng bộ nhớ. Địa chỉ được chia thành **tag**, **index** và **offset**: index chọn set, tag xác định dòng có đúng địa chỉ cần truy cập hay không, còn offset chọn byte trong dòng. Cache có thể ánh xạ trực tiếp, kết hợp theo set hoặc kết hợp đầy đủ; tăng số way có thể giảm một số xung đột nhưng làm tăng lượng phần cứng cần tra cứu [1].

Ví dụ minh họa với địa chỉ 32 bit, cache 32 KiB, dòng 64 byte và 4 way:

| Đại lượng | Phép tính | Kết quả |
|---|---:|---:|
| Số set | 32.768 byte / (64 byte × 4 way) | 128 |
| Số bit offset | $\log_2(64)$ | 6 |
| Số bit index | $\log_2(128)$ | 7 |
| Số bit tag | $32 - 6 - 7$ | 19 |

Đây là ví dụ tính địa chỉ, không phải cấu hình được đo trong phần đánh giá CPU. Cấu hình cache thực tế cần được ghi cùng với mỗi kết quả.

![Tách địa chỉ 32 bit cho cache 32 KiB, 4 đường, dòng 64 byte; ví dụ 0x12345678 cho tag 0x91A2, index 89 và offset 56.](figures/fig3_address.pdf){#fig:address width=100%}

Với địa chỉ 0x12345678, tag là 0x91A2, index là 89 và offset là 56. Truy cập trúng khi trong tập 89 có một dòng hợp lệ mang đúng tag đó. Hình \ref{fig:address} vẽ cách tách này trên thước bit.

Ba loại trượt cần phân biệt vì chúng có cách xử lý khác nhau: trượt bắt buộc khi lần đầu truy cập khối, trượt dung lượng khi cache không đủ chỗ giữ các khối đang dùng lại, và trượt xung đột khi nhiều khối tranh cùng một vị trí do cách ánh xạ. Chính sách ghi cũng phải chọn: write-through cập nhật xuống cấp dưới ngay, write-back giữ thay đổi và ghi khối bẩn khi bị thay thế [1].

## Chia bank và đa cổng {#sec-banking}

Chia bank tách mảng cache thành các phần truy cập độc lập. Với bốn bank và dòng 64 byte, bank của một địa chỉ là `⌊a / 64⌋ mod 4`. Hai địa chỉ cách nhau 64 byte rơi vào hai bank khác nhau và có thể phục vụ song song nếu bộ điều khiển cho phép; hai địa chỉ cách nhau 256 byte rơi lại cùng bank, và nếu bank đó chỉ có một cổng thì một yêu cầu phải chờ.

Đa cổng thật cho phép nhiều truy cập cùng tới một mảng trong một chu kỳ, nhưng mỗi cổng thêm làm tăng diện tích và năng lượng. Vì vậy chia bank và đa cổng là hai cách khác nhau để tăng băng thông: chia bank chỉ giúp khi các truy cập phân tán, còn đa cổng giúp cả khi chúng dồn vào một mảng [8]. Kết quả của thiết kế trong báo cáo khớp với điều này: thêm bank không xóa được xung đột, nó chỉ làm xung đột hiếm hơn.

## AMAT và cache pipeline {#sec-amat}

Thời gian truy cập bộ nhớ trung bình (AMAT) ở mô hình một cấp được viết:

```text
AMAT = hit time + miss rate × miss penalty
```

Nếu thời gian hit là 1 chu kỳ, tỷ lệ miss là 2% và miss penalty là 20 chu kỳ, AMAT minh họa bằng 1,4 chu kỳ mỗi truy cập. Nó không tự mô tả CPI của CPU, vì CPI còn phụ thuộc số truy cập bộ nhớ trên mỗi lệnh, số chu kỳ miss thật sự làm dừng lõi và mức chồng lấp giữa các sự kiện [1].

Cache pipeline chia một lần truy cập thành nhiều giai đoạn để có thể tăng tần số hoặc bắt đầu một truy cập mới trước khi truy cập trước hoàn tất. Đổi lại, độ trễ hit tính theo chu kỳ có thể tăng. **Độ trễ** của một yêu cầu và **thông lượng** của nhiều yêu cầu là hai đại lượng khác nhau: một cache có thể nhận yêu cầu thường xuyên hơn nhưng trả kết quả của từng load muộn hơn. Điều đó có thể làm tăng thời gian chờ load-use nếu lõi không có đủ lệnh độc lập để che giấu độ trễ [1].

## Cache không chặn và MSHR {#sec-nonblocking}

Cache không chặn có thể tiếp tục phục vụ hit trong lúc một miss đang xử lý (**hit under miss**) và phát thêm miss khi còn tài nguyên (**miss under miss**). MSHR lưu trạng thái mỗi dòng đang chờ dữ liệu; các yêu cầu cùng dòng có thể được gộp [4]–[6]. Khi bảng MSHR đầy, thiết kế phải tạo back-pressure hoặc từ chối yêu cầu theo giao thức đã định; một yêu cầu đã được chấp nhận không được bị mất. Đây là yêu cầu của thiết kế đang xét.

![Luồng xử lý miss: tra cứu, cấp hoặc gộp một mục MSHR, nạp theo beat, rồi trả lời; khi bảng đầy, yêu cầu đi vào hàng đợi replay.](figures/fig4_mshr.pdf){#fig:mshr width=100%}

Hình \ref{fig:mshr} tóm tắt luồng đó: một miss tìm mục cùng dòng, cấp mục mới hoặc gộp vào mục đang có, rồi chờ nạp đủ beat trước khi trả lời; nhánh còn lại là bảng đầy, khi đó yêu cầu đi vào hàng đợi replay thay vì bị mất.

Số mục MSHR đặt trần cho số miss độc lập đang xử lý. Nếu có M mục và thời gian lưu trung bình là L chu kỳ, tốc độ phát miss ổn định bị giới hạn xấp xỉ M/L miss mỗi chu kỳ, chưa kể giới hạn băng thông và tranh chấp. Tăng số mục không bảo đảm tăng hiệu năng: lõi có thể thiếu lệnh độc lập, hoặc bộ nhớ đã bão hòa. Ở mức cao hơn, một bảng kết hợp lớn trở thành điểm nghẽn băng thông tra cứu, nên các thiết kế mở rộng dùng cấu trúc phân cấp hoặc bảng băm thay vì chỉ tăng dung lượng [5], [6], [11].

## Hazard bộ nhớ và hàng đợi load/store {#sec-mem-hazard}

Phụ thuộc qua bộ nhớ chỉ được xác định sau khi tính địa chỉ hiệu dụng, muộn hơn phụ thuộc thanh ghi. Với `sw x7, 0(x2)` rồi `lw x8, 0(x2)`, load phải nhận giá trị store vừa ghi; nếu load đọc cache trước khi store cập nhật, nó nhận giá trị cũ. Đó là RAW qua bộ nhớ, và với truy cập khác kích thước thì phần cứng còn phải so cả vùng byte chồng lấn.

Hàng đợi load và store theo dõi các thao tác chưa hoàn tất. Khi load đã biết địa chỉ, nó kiểm tra các store cũ hơn; nếu store gần nhất ghi đè đủ vùng byte cần đọc và dữ liệu đã sẵn sàng, load nhận trực tiếp giá trị từ hàng đợi store thay vì chờ ghi xuống cache. Khi địa chỉ của một store cũ chưa được xác định, bộ xử lý có hai lựa chọn: chờ cho an toàn, hoặc cho load chạy trước rồi kiểm tra lại và chạy lại nếu phát hiện vi phạm. Lựa chọn thứ hai là phân giải mơ hồ địa chỉ, đánh đổi khả năng chạy song song lấy chi phí khôi phục khi đoán sai [1], [9].

Ở mức hệ thống, thứ tự chương trình, thứ tự thực thi nội bộ và thứ tự mà lõi khác quan sát được là ba thứ tự khác nhau. RISC-V dùng mô hình bộ nhớ yếu RVWMO, cho phép một số phép sắp xếp lại và dùng hàng rào `fence` để ràng buộc những thứ tự cần thiết. Coherence và memory consistency là hai khái niệm khác nhau: coherence ràng buộc từng vị trí nhớ, consistency quy định thứ tự quan sát được giữa nhiều thao tác. Báo cáo này chỉ xét một lõi và để coherence ngoài phạm vi.

## Giảm thời gian trúng và chi phí trượt {#sec-hit-time}

Bốn kỹ thuật thường được xếp cùng nhóm vì chúng không xóa miss mà rút ngắn thời gian: dự đoán đường, cache nhiều cấp, victim cache, và nạp từ cần trước hoặc khởi động lại sớm.

**Dự đoán đường** đoán way sẽ trúng và đọc way đó trước; nếu đoán đúng thì dữ liệu về sớm hơn, nếu sai cần thêm chu kỳ để tra các way còn lại. **Cache nhiều cấp** để L2 phục vụ phần lớn miss của L1 với độ trễ thấp hơn bộ nhớ chính. **Victim cache** là bộ đệm nhỏ giữ các dòng vừa bị đẩy ra, hữu ích khi các khối đẩy nhau do xung đột; Jouppi đề xuất cấu trúc này cho cache ánh xạ trực tiếp và báo cáo lợi ích trong phạm vi cấu hình đó, không phải một khuyến nghị kích thước cho mọi thiết kế [7]. **Nạp từ cần trước** ưu tiên từ mà bộ xử lý đang chờ và trả ngay khi từ đó về, còn **khởi động lại sớm** vẫn nạp theo thứ tự nhưng cho lõi tiếp tục khi từ cần đã có. Cả hai cắt thời gian chờ, không cắt số miss, nên chỉ có ích khi lõi dùng được dữ liệu sớm [1].

Với thiết kế trong báo cáo, chỉ bước nạp từ cần trước là được mô hình hóa, và kết quả cho thấy nó rút độ trễ trả lời chứ không đổi số miss; đó là lý do phần đánh giá xếp nó sau MSHR và bank.

## Nạp trước {#sec-prefetch}

Nạp trước chủ động yêu cầu dữ liệu trước khi lệnh cần đến, khác với cache không chặn vốn chỉ chồng lấp những miss đã xảy ra. Phần cứng có thể đoán dòng kế tiếp, đoán theo bước nhảy cố định, hoặc dùng stream buffer để giữ các khối dự đoán [7]; phần mềm có thể phát lệnh gợi ý nếu ISA và trình biên dịch hỗ trợ.

Ba thước đo thường dùng là độ chính xác (tỉ lệ khối nạp trước được dùng), độ bao phủ (tỉ lệ miss nhu cầu được loại bỏ) và tính kịp thời (dữ liệu đến trước khi cần). Nạp sai gây ô nhiễm cache, tăng lưu lượng và chiếm mục MSHR; nạp quá sớm có thể bị thay thế trước khi dùng, còn quá muộn thì không che được độ trễ. Vì vậy nạp trước là cơ chế đánh đổi, không phải cơ chế luôn có lợi [1], [7].

## Thuật ngữ dùng trong báo cáo {#sec-glossary}

Bảng dưới đây chốt nghĩa của các thuật ngữ xuất hiện nhiều lần, để một từ chỉ mang một nghĩa trong toàn báo cáo.

| Thuật ngữ | Nghĩa dùng trong báo cáo |
|---|---|
| Hazard | Xung đột tài nguyên, dữ liệu hoặc luồng điều khiển làm lệnh không chạy đúng lịch dự kiến |
| Stall | Giữ một phần pipeline trong khi chờ điều kiện thực thi |
| Bubble | Khe thực thi rỗng được chèn vào pipeline, không phải lệnh có hiệu lực |
| Chuyển tiếp | Đưa kết quả tới toán hạng đang cần trước khi kết quả được ghi về tập thanh ghi |
| Hit latency | Số chu kỳ từ lúc cache nhận yêu cầu tới lúc trả dữ liệu khi trúng |
| Miss penalty | Chi phí thêm khi trượt, tính từ lúc phát hiện trượt tới lúc dữ liệu về |
| AMAT | Thời gian truy cập bộ nhớ trung bình của một lần truy cập |
| MSHR | Bảng ghi nhận các miss đang xử lý, mỗi mục ứng với một dòng và danh sách waiter |
| MLP | Số miss độc lập đang xử lý đồng thời, trung bình trên khoảng đo |
| Waiter | Yêu cầu đang chờ dữ liệu của một dòng đã có mục MSHR |
| Replay | Đưa yêu cầu trở lại đường tra cứu khi chưa thể phục vụ ngay |
| CPI | Số chu kỳ trung bình cho một lệnh |

# Công trình liên quan và các hướng giải pháp {#sec-related}

Các hướng giải pháp khác nhau ở nơi chúng đặt trạng thái và loại giới hạn mà chúng xử lý. Giáo trình Patterson và Hennessy trình bày nền tảng pipeline, forwarding, dự đoán nhánh, phân cấp nhớ và đánh đổi giữa độ trễ với thông lượng [1]. Đây là cơ sở để phân loại cơ chế; các kết quả từ một bộ xử lý hay workload trong tài liệu không được chuyển thành dự đoán cho thiết kế đang đề xuất.

| Hướng | Vấn đề chính | Lợi ích dự kiến | Chi phí hoặc giới hạn |
|---|---|---|---|
| Stall, bubble, interlock | Toán hạng hoặc tài nguyên chưa sẵn sàng | Bảo toàn thực thi đúng bằng cơ chế điều khiển trực tiếp | Mất chu kỳ; stall toàn pipeline có thể chặn cả lệnh độc lập |
| Forwarding | RAW khi kết quả đã có ở một tầng sau | Giảm thời gian chờ ghi rồi đọc thanh ghi | Cần đường dữ liệu và ưu tiên nguồn mới nhất; không giải quyết load trước khi dữ liệu đến |
| Sắp xếp lệnh | Khoảng trống sau load hoặc trước nhánh | Che một phần stall bằng công việc độc lập | Phụ thuộc chương trình và ràng buộc trình biên dịch |
| Dự đoán nhánh | Chưa biết PC tiếp theo | Duy trì nạp lệnh trước khi nhánh được giải quyết | Dự đoán sai gây flush; độ sâu pipeline ảnh hưởng chi phí phục hồi |
| Lập lịch động và đổi tên | Lệnh độc lập bị chặn bởi lệnh đang chờ; WAR/WAW khi thực thi ngoài thứ tự | Tăng khả năng khai thác song song lệnh | Tăng cấu trúc hàng đợi, logic phụ thuộc, đổi tên và kiểm chứng [1], [3] |
| MSHR và cache không chặn | Một miss chặn mọi yêu cầu cache | Theo dõi nhiều miss và gộp miss cùng dòng | Tăng trạng thái; MSHR hữu hạn; lợi ích phụ thuộc khả năng phát yêu cầu độc lập [4]–[6] |
| Chia bank | Tranh chấp cổng truy cập cache | Cho phép truy cập đồng thời tới các bank khác nhau | Truy cập cùng bank vẫn phải chờ; cần arbitration và bố trí dữ liệu thích hợp [8] |
| Victim cache, prefetch buffer | Miss do xung đột hoặc miss có thể dự đoán | Có thể giảm một số miss hoặc che một phần độ trễ | Tốn dung lượng/băng thông; phụ thuộc locality và độ chính xác prefetch [7] |

Tomasulo là nguồn gốc quan trọng cho thảo luận lập lịch động, nhưng không phải bằng chứng rằng đổi tên thanh ghi hoặc thực thi ngoài thứ tự là lựa chọn phù hợp với mọi lõi [3]. Jouppi khảo sát victim cache và prefetch buffer trong bối cảnh cache ánh xạ trực tiếp; kết quả của cấu hình nghiên cứu đó không xác định kích thước hay chính sách tốt nhất cho thiết kế này [7]. Kroft mô tả tổ chức cache lockup-free với trạng thái theo dõi các miss đang xử lý [4]. Các nghiên cứu về MSHR và bảng miss cho thấy tổ chức và khả năng mở rộng của trạng thái miss là câu hỏi thiết kế riêng, không thể rút gọn thành “càng nhiều MSHR càng tốt” [5], [6]. Loi và Benini khảo sát cache L2 chia bank, trong đó các bank tăng băng thông nhưng tranh chấp vẫn cần arbitration; phạm vi của nghiên cứu là một hệ thống MPSoC cụ thể [8]. Xu và cộng sự mô tả MiCache, một thiết kế cache không chặn có MSHR cho hệ thống FPGA; Vavouliotis và cộng sự nghiên cứu prefetching nhận biết kích thước trang; Wu và cộng sự mô tả kiến trúc MSHR dùng bit data-ready trong tag cache và hàng đợi chỉ mục [9]–[11]. Đây là các hướng nghiên cứu liên quan, không phải kết quả đo của mô hình hoặc RTL trong dự án; các con số hiệu năng từ bài báo không được chuyển sang dự án.

Vì vậy, báo cáo chọn hướng kiểm chứng theo từng lớp: trước hết làm rõ chính xác các hazard và giao thức; sau đó đánh giá cache pipeline và bank; cuối cùng mới bật MSHR, hàng đợi load/store và prefetch. Không bật đồng thời nhiều cơ chế trong một thí nghiệm ban đầu, vì khi đó khó xác định thành phần nào tạo ra thay đổi.

# Phân tích vấn đề: xung đột trong pipeline và trong cache {#sec-problem}

## Hazard trong pipeline lệnh {#sec-hazard-pipeline}

Với ví dụ bốn lệnh ở Mục \ref{sec-background}, `add` cần dữ liệu từ `lw`. Nếu load trả dữ liệu sau khi `add` cần toán hạng, pipeline phải giữ lệnh phụ thuộc hoặc đưa bubble vào. Forwarding có thể giảm thời gian chờ cho kết quả ALU của `add` trước khi `sub` cần nó. Khi nhánh `beq` được giải quyết, các lệnh đã nạp theo hướng dự đoán sai phải bị loại bỏ.

Hazard cấu trúc không chỉ là tên gọi cho mọi lần chờ. Nếu IF và MEM dùng chung một cổng bộ nhớ thì đó là tranh chấp tài nguyên; dùng I-cache và D-cache riêng có thể loại bỏ tranh chấp cụ thể này nhưng không loại bỏ xung đột bank trong cache dữ liệu. Tương tự, forwarding giải quyết một số phụ thuộc thanh ghi, không giải quyết phụ thuộc địa chỉ giữa store và load.

## Hazard và giới hạn phía cache {#sec-cache-limits}

Cache pipeline làm tăng số điểm mà yêu cầu có thể bị giữ: tra cứu tag/dữ liệu, chọn way, căn chỉnh byte, bank arbitration và trả lời. Một bank đơn cổng vẫn chỉ nhận được số truy cập giới hạn trong một chu kỳ. Nhiều bank giúp khi yêu cầu phân tán, nhưng không loại bỏ tranh chấp nếu chúng rơi vào cùng bank.

MSHR đầy tạo giới hạn khác: cache không còn chỗ ghi nhận miss mới. Gộp yêu cầu cùng dòng tiết kiệm lần truy cập tới bộ nhớ nhưng cần lưu đủ thông tin cho mọi waiter và trả lời đúng từng yêu cầu. Nếu phản hồi về không theo thứ tự, mỗi phản hồi phải được ghép với đúng giao dịch và đúng lệnh load. Lỗi ghép phản hồi có thể cho ra dữ liệu sai dù tổng số phản hồi trông hợp lý.

Ở phía bộ xử lý, một cache có MSHR không tự động tạo ra nhiều miss đồng thời. Nếu CPU đóng băng toàn bộ pipeline khi load ở MEM bị miss, các lệnh trẻ hơn không thể phát yêu cầu. Muốn tận dụng miss-under-miss cần giữ các lệnh đang chờ, phát được lệnh độc lập, xử lý phụ thuộc dữ liệu và bảo toàn thứ tự hoàn tất kiến trúc. Đây là vấn đề tích hợp bộ xử lý với cache, không chỉ là tăng kích thước bảng MSHR [1], [4], [5].

## Hazard giữa load và store {#sec-load-store}

Một load không được phép bỏ qua store cũ hơn nếu store đó ghi vào cùng địa chỉ và dữ liệu đã có thể chuyển tiếp. Nếu địa chỉ store chưa biết, thiết kế phải chờ hoặc dự đoán rồi phát hiện và chạy lại load khi dự đoán sai. Store buffer cần giữ dữ liệu và byte-enable cho tới khi ghi hoàn tất; hàng đợi load cần ghi nhận phụ thuộc và định danh để nhận đúng phản hồi.

Trong báo cáo này, coherence đa lõi, nhất quán bộ nhớ giữa nhiều lõi và các tối ưu phân giải mơ hồ địa chỉ được để ngoài phạm vi triển khai đầu tiên. Chúng cần mô hình hệ thống và kiểm chứng bổ sung; không nên mặc định rằng một thử nghiệm đơn lõi chứng minh được tính đúng đắn đa lõi.

# Kiến trúc cache pipeline tích hợp đề xuất {#sec-architecture}

## Mục tiêu và ranh giới đề xuất {#sec-design-goals}

Kiến trúc thử nghiệm nhằm đo riêng ba câu hỏi: cache pipeline thay đổi hit latency và thông lượng ra sao; bank và arbitration ảnh hưởng đến xung đột thế nào; MSHR cùng khả năng phát yêu cầu độc lập có giảm số chu kỳ miss lộ ra với CPU hay không. Cấu hình đầu tiên có thể dùng cache 32 KiB, 4 way, dòng 64 byte, bốn bank và cache hit hai giai đoạn. Đây là điểm khởi đầu để xây dựng prototype, không phải cấu hình đã được chứng minh tối ưu.

Prefetch bị tắt ở baseline. MSHR, số bank, độ sâu cache pipeline, hàng đợi load/store và prefetch được bật lần lượt trong các sweep một trục để mỗi so sánh thay đổi một yếu tố. Chính sách ghi, độ trễ bộ nhớ, quy tắc trả phản hồi và cách xử lý byte-enable phải được chốt trong đặc tả trước khi chạy thí nghiệm.

## Luồng dữ liệu và trạng thái {#sec-dataflow}

```text
IF/ID -> phát lệnh + theo dõi phụ thuộc -> EX -> hàng đợi load/store -> hoàn tất theo thứ tự
                                               |
                                               v
                     chọn bank -> S1: đọc tag/dữ liệu -> S2: so tag, chọn way, căn chỉnh
                                      | hit                       | miss
                                      v                            v
                               trả phản hồi             MSHR -> bộ nhớ -> fill/merge
```

Hai giai đoạn cache là lựa chọn triển khai dự kiến: S1 chọn bank/set và đọc mảng; S2 so tag, chọn way, căn chỉnh dữ liệu và tạo phản hồi. Thực tế có thể cần thêm tầng tùy công nghệ bộ nhớ và mục tiêu clock. Không được coi hai tầng trên là bằng chứng rằng thiết kế đạt một chu kỳ mỗi yêu cầu hoặc đạt tần số cụ thể.

Mỗi bank có arbitration riêng. Yêu cầu đồng thời tới các bank khác nhau có thể được nhận nếu giao thức và số cổng cho phép; yêu cầu cùng bank được xếp hàng hoặc back-pressure. MSHR ghi địa chỉ dòng, định danh giao dịch, trạng thái refill và danh sách waiter. Miss cùng dòng được gộp; khi MSHR đầy, yêu cầu mới phải chờ. Phản hồi mang định danh để cache và CPU ghép đúng load.

Hàng đợi load/store theo dõi các thao tác bộ nhớ chưa hoàn tất. Load kiểm tra các store cũ hơn có địa chỉ khớp để chuyển tiếp dữ liệu khi hợp lệ. Store được giữ cho tới khi ghi hoàn tất theo quy tắc thứ tự đã định. Độ rộng hàng đợi, chính sách ghi và số waiter mỗi MSHR là tham số cần đánh giá, không phải số liệu hiện có.

## Tích hợp với pipeline lệnh {#sec-cpu-integration}

Để cache không chặn có thể phát huy tác dụng với luồng lệnh, lõi không thể chỉ dừng toàn bộ khi gặp miss. Phương án tích hợp cần ít nhất cơ chế giữ trạng thái các load đang chờ, chặn lệnh phụ thuộc, tiếp tục phát lệnh độc lập khi an toàn, và hoàn tất thay đổi trạng thái kiến trúc theo thứ tự chương trình. Một hàng đợi phát lệnh nhỏ, theo dõi phụ thuộc và reorder buffer là một hướng triển khai; nó làm phạm vi phần cứng và kiểm chứng lớn hơn đáng kể so với cache controller đơn lẻ [1].

Nếu nguồn lực môn học không cho phép xây dựng đường phát lệnh/hoàn tất này, phạm vi nên được thu hẹp thành đánh giá thông lượng của cache controller với nhiều requester tổng hợp. Khi đó có thể báo cáo số miss chồng lấp hoặc throughput của cache, nhưng không kết luận CPU có CPI thấp hơn. Cách tách phạm vi này tránh gán lợi ích MSHR của mô hình controller cho lõi đang stall toàn pipeline.

# Cài đặt bằng SystemVerilog {#sec-implementation}

## Cài đặt và kiểm chứng demo {#sec-current-status}

Kết quả sweep định lượng hiện có đến từ mô hình Python, không phải RTL tích hợp cho kiến trúc ở Mục \ref{sec-architecture}. Demo SystemVerilog độc lập trong thư mục `cache-hazard-demo` gồm cache pipeline ba giai đoạn (8 set, 2 way, 4 word mỗi line), MSHR, replay và store modules, cùng một `load_use_interlock` riêng biệt; đây không phải CPU và không được nối thành kiến trúc đề xuất. Lõi MIPS được phân tích trước đây trong `mips-report/report.tex` là một thiết kế khác với D-cache chặn và cơ chế stall riêng. Không dùng kết quả hoặc hành vi của lõi MIPS đó để khẳng định kiến trúc RISC-V đề xuất đã được cài đặt.

Trong lần chạy lại ngày 05/12/2026 bằng Icarus Verilog 14.0 (development build) qua `run_demo.ps1`, testbench cache hoàn tất 849 chu kỳ mô phỏng, 24 phản hồi, 14 yêu cầu bộ nhớ và 0 lỗi theo bộ đếm của testbench; cả mười tình huống trong testbench interlock cũng đạt. Icarus phát cảnh báo không fatal về hỗ trợ `constant selects` trong `always_*`; script vẫn hoàn tất thành công và các kiểm tra tự so sánh đều đạt. Đây là kết quả chức năng của hai testbench riêng, không phải phép đo hiệu năng. Demo có bốn bank ID nhưng arbiter chọn một nguồn yêu cầu mỗi chu kỳ; không có bốn cổng truy cập song song. Store-buffer module chưa được dùng để forwarding dữ liệu load trong cache top. Phép đối chiếu với mô hình Python được trình bày ở Mục \ref{sec-model-rtl}. Chưa có mô phỏng SystemVerilog end-to-end cho CPU, cache và hazard logic được tích hợp.

## Ranh giới module dự kiến {#sec-modules}

| Module | Trách nhiệm | Trạng thái |
|---|---|---|
| `hazard_unit` | Phát hiện phụ thuộc thanh ghi, chọn forwarding, stall load-use, flush nhánh | Demo chỉ có `load_use_interlock` độc lập; forwarding và flush nhánh chưa cài |
| `issue_queue` và `reorder_buffer` | Giữ lệnh chờ toán hạng, phát lệnh độc lập và hoàn tất theo thứ tự | Đề xuất; chưa chọn kích thước |
| `l1d_bank` | Thực hiện các giai đoạn tra cứu, so tag, chọn way và căn chỉnh | Demo có hai module `cache_top` và `cache_pipeline` với ba giai đoạn; không phải kiến trúc hai giai đoạn ở Mục \ref{sec-architecture} |
| `bank_arbiter` | Chấp nhận hoặc xếp hàng yêu cầu theo bank | Có trong demo; chọn một nguồn mỗi chu kỳ, không cung cấp bốn truy cập đồng thời |
| `mshr_table` | Ghi nhận miss, gộp cùng dòng, quản lý waiter và ghép phản hồi | Demo có `mshr_controller`; đã đối chiếu với mô hình Python ở Mục \ref{sec-model-rtl}, kết quả từng phần |
| `load_store_queue` | Theo dõi phụ thuộc địa chỉ, chuyển tiếp store-to-load và thứ tự | Chưa có LSQ đầy đủ; store-buffer demo không forward load trong cache top |
| `memory_model` | Mô phỏng độ trễ, back-pressure và thứ tự phản hồi có thể thay đổi | Cần đặc tả |
| `prefetcher` | Sinh yêu cầu nạp trước có thể bật/tắt | Để sau baseline |

Giao diện giữa module nên dùng quy ước `valid/ready` hoặc giao thức tương đương đã được đặc tả. Một yêu cầu được chấp nhận khi cả hai phía đồng ý; từ thời điểm đó, định danh giao dịch phải được giữ tới phản hồi. Reset, hủy lệnh sai đường, phản hồi trễ và back-pressure cần có hành vi xác định. Không nên hoàn thiện RTL trước khi quy định các trường hợp này.

## Kế hoạch kiểm chứng {#sec-verification}

Hai testbench độc lập hiện có: test cache bao phủ miss/refill/hit, miss độc lập và gộp cùng dòng, áp lực MSHR, store và byte-enable; test interlock bao phủ phụ thuộc trên hai toán hạng nguồn, x0, producer không phải load, các trường toán hạng không dùng và slot không hợp lệ. Chúng không chứng minh tính đúng đắn của CPU tích hợp. Phép đối chiếu cache controller với mô hình Python được báo cáo ở Mục \ref{sec-model-rtl}. Các kiểm tra còn cần bổ sung trước khi đo hiệu năng:

- **Hazard lệnh:** phụ thuộc ALU liền kề và cách quãng; nhiều producer cùng ghi một thanh ghi; load-use; nhánh đúng và sai dự đoán; lệnh sai đường không được ghi thanh ghi hoặc bộ nhớ.
- **Cache:** hit, cold miss, refill, truy cập cùng bank và khác bank, yêu cầu cùng dòng được gộp, MSHR đầy, phản hồi sai thứ tự, truy cập byte/halfword và word.
- **Load/store:** store-to-load forwarding theo từng byte-enable; load trước store cũ hơn có địa chỉ chưa phân giải; kiểm tra thứ tự phản hồi và thứ tự hoàn tất.
- **Tính chất giao thức:** mỗi yêu cầu được chấp nhận có đúng một phản hồi; mọi phản hồi khớp giao dịch còn tồn tại; không tái sử dụng MSHR trước khi giải phóng; trạng thái hàng đợi không vượt dung lượng.

Các thuộc tính “cuối cùng có phản hồi” cần giả định bộ nhớ phản hồi trong thời gian hữu hạn; nếu không, một mô phỏng bị treo không phân biệt được lỗi thiết kế với môi trường không phản hồi. Mỗi bài kiểm tra cần tự so sánh trạng thái kiến trúc dự kiến, thay vì chỉ in thông báo thành công sau thời gian chờ cố định.

## Đối chiếu mô hình với RTL {#sec-model-rtl}

Phép đối chiếu đã chạy trên bảy chuỗi có hướng, mỗi chuỗi 16 yêu cầu, tổng cộng 112 yêu cầu: năm kịch bản đăng ký trước và hai chuỗi đối chứng, mỗi đối chứng mang dự đoán ghi trong chính tệp trace trước khi chạy. Hai bên đọc cùng một tệp trace, phát một bản ghi cho mỗi yêu cầu và một sự kiện cho mỗi checkpoint, rồi được so ở hai lớp không trộn: tương đương chức năng, phải không có sai khác nào, và tương đương thời gian, báo cáo riêng và không bao giờ đổi thành kết luận chức năng. RTL được chạy ở hình học của mô hình (128 set, 4 way, 16 word mỗi dòng), vì hai máy khác hình học thì cùng một địa chỉ là hai dòng khác nhau và phép so vô nghĩa trước khi nói tới thời gian.

| Chuỗi | Kịch bản | Chức năng | Chu kỳ mô hình |
|---|---|---|---:|
| `exp002a` | miss đầu và miss thứ cấp, ánh xạ gộp | ĐẠT | 67 |
| `exp002b` | cạn MSHR và đường từ chối | SAI, trạng thái | 52 |
| `exp002c` | refill tranh tra cứu trên một cổng | SAI, trạng thái | 68 |
| `exp002d` | store rồi load trên cùng dòng | ĐẠT | 105 |
| `exp002e` | cấp phát và giải phóng trong cùng chu kỳ | SAI, trạng thái | 90 |
| `exp002f` | đối chứng: một fill, không stall | ĐẠT | 62 |
| `exp002g` | đối chứng: gộp trong một fill | SAI, trạng thái | 60 |

Kiểm tra accounting (`accepted = completed + outstanding` mỗi chu kỳ, cuối chuỗi `outstanding = 0`), identity, thứ tự và phantom traffic đạt ở cả hai phía trong cả bảy chuỗi; kiểm tra dữ liệu đạt ở mọi nơi. Ba chuỗi đạt mọi kiểm tra chức năng; bốn chuỗi còn lại sai khác ở trạng thái: ở `exp002b` và `exp002e` RTL ghi nhận gộp trong khi mô hình ghi hit, còn ở `exp002c` và `exp002g` mô hình ghi nhận gộp trong khi RTL ghi hit [12]. Các sai khác tương quan với một số khác biệt cơ chế thấy qua đọc mã, nhưng chưa được xác minh bằng can thiệp; phần dưới trình bày các giả thuyết, không kết luận nhân quả.

**Băng thông refill, `exp002b` và `exp002e`.** Mô hình đặt thời điểm hoàn tất mỗi fill ở 20 chu kỳ sau miss và có thể tiến hành nhiều fill cùng lúc. RTL và testbench phát refill qua một kênh phản hồi, mỗi beat một word. Trong `exp002b`, các beat cuối của bốn fill đầu xuất hiện ở chu kỳ 21, 22, 23, 24 trong mô hình nhưng ở chu kỳ 22, 39, 56, 73 trong RTL, cách nhau 17 chu kỳ trong log RTL. Khác biệt này phù hợp với giả thuyết rằng mô hình không phản ánh cùng băng thông refill như RTL; chưa có can thiệp riêng để xác nhận đây là nguyên nhân của sai khác trạng thái.

**Thời điểm tra cứu và trạng thái refill từng word, `exp002c` và `exp002g`.** Khi refill và tra cứu cùng nhắm tới bank, mô hình hoãn fill một chu kỳ, còn RTL giữ bank bận trong burst và trì hoãn tra cứu. Ở `exp002c`, mô hình tra cứu yêu cầu 4 ở chu kỳ 42 khi fill chưa hoàn tất ở chu kỳ 44 và ghi nhận gộp; RTL tra cứu ở chu kỳ 49 sau khi fill hoàn tất ở chu kỳ 45 và ghi nhận hit. Ở `exp002g`, mô hình tra cứu hai yêu cầu thứ cấp ở chu kỳ 9 và 11, trước khi fill hoàn tất ở chu kỳ 21, nên ghi nhận gộp. RTL trì hoãn chúng tới chu kỳ 25 và 26; khi đó các word được yêu cầu đã hợp lệ theo bit `word_v` của cache pipeline, nên RTL ghi nhận hit.

Hai hiện thực biểu diễn refill khác nhau: `cache_model.py` chỉ đưa tag của cả dòng vào cache khi fill hoàn tất và không mô hình hóa valid từng word; cấu hình `early` thay đổi thời điểm phản hồi chứ không thêm trạng thái dữ liệu từng beat. `cache_pipeline` RTL dùng `word_v` để nhận biết word nào đã về. Vì thời điểm tra cứu trong mô hình và RTL cũng khác nhau, các bản ghi hiện có không tách được ảnh hưởng của bank busy khỏi khác biệt biểu diễn refill từng word. Do đó, `exp002g` không chứng minh quy tắc gộp sai hay xác lập riêng một lỗi early-restart trong mô hình; đây là một sai khác về thời điểm tra cứu và mô hình hóa refill cần được kiểm tra bằng can thiệp.

Hai chuỗi đối chứng được thêm sau khi thấy sai khác, với dự đoán ghi trong tệp trace trước khi chạy. `exp002f` dự đoán hai phía khớp khi bỏ các fill tranh nhau; 16/16 lần chấp nhận trùng nhau và các yêu cầu sau fill đều có trạng thái `ok` ở hai phía. `exp002g` dự đoán cả hai phía gộp hai yêu cầu giữa fill vào cùng primary; **dự đoán này không đúng**: mô hình ghi nhận gộp, RTL ghi nhận hit. Phần giải thích trên được hình thành sau khi xem kết quả và đọc mã, chưa được kiểm chứng bằng một can thiệp.

Tương đương thời gian không đạt. Cả 16 tra cứu đều lệch ở mọi chuỗi, và mọi lần hoàn tất cũng lệch trừ bốn lần trùng đúng chu kỳ ở `exp002d`. Ở `exp002d` và `exp002f`, nơi bộ điều khiển không stall, mỗi tra cứu chậm đúng một chu kỳ ở RTL. Nơi có stall, toàn bộ phần sau dịch theo stall và độ lệch ở một tra cứu muộn lên tới 10 chu kỳ ở `exp002a`, 29 ở `exp002b`, 12 ở `exp002c`, 30 ở `exp002e` và 16 ở `exp002g`, với độ lệch hoàn tất lớn nhất là 64 chu kỳ [12]. Các bản ghi phù hợp với khác biệt cấu trúc: mô hình đọc mảng trong chu kỳ chấp nhận yêu cầu, còn RTL đăng ký S1 rồi S2. Tuy nhiên, độ lệch một chu kỳ chưa được xác minh bằng một thí nghiệm can thiệp. Mô hình không chính xác theo chu kỳ so với RTL này; do đó không dùng tổng số chu kỳ của mô hình làm bằng chứng về số chu kỳ phần cứng.

Phép đối chiếu xác lập rằng ba trong bảy chuỗi khớp mọi kiểm tra chức năng, còn bốn chuỗi có sai khác trạng thái; không xác lập nguyên nhân nhân quả của các sai khác. Tính đúng đắn của RTL trên đường từ chối khi các fill chồng lấp cũng chưa được xác minh. Cần đồng bộ giả định băng thông bộ nhớ, thời điểm tra cứu và trạng thái refill từng word trước khi dùng mô hình để dự đoán số chu kỳ RTL.

Cách tái lập, cho mỗi chuỗi, theo đúng thứ tự vì bộ so đọc bản ghi của cả hai phía:

```text
python experiments/exp002_model.py trace/directed/exp002a.trace
powershell -NoProfile -File harness/exp002_rtl.ps1 trace/directed/exp002a.trace
python experiments/exp002_compare.py exp002a
```

Thay `a` bằng `b` tới `g` để chạy sáu chuỗi còn lại; kết quả nằm trong `results/compare/<chuỗi>/`, mỗi phía ghi bản ghi của mình và bộ so ghi `verdict.json`. Chạy lại một phía trên cùng trace cho ra tệp bản ghi giống hệt từng byte.

# Đánh giá hiệu năng {#sec-performance}

## Đại lượng và thiết kế thí nghiệm {#sec-measurement}

Đánh giá tích hợp cần đo CPI và IPC ở cấp CPU; số chu kỳ stall lộ ra theo nguyên nhân; hit latency và throughput của cache; số miss đồng thời, occupancy MSHR, tỷ lệ gộp miss; xung đột bank; cùng tần số/diện tích nếu có tổng hợp phần cứng. Thời gian phản hồi của một yêu cầu không thay thế cho throughput, và occupancy MSHR trung bình không cho biết CPU có tận dụng được các miss đó hay không.

Baseline nên lần lượt là: cache chặn; cache pipeline nhưng chặn; cache chia bank; cache không chặn với MSHR; cuối cùng là tích hợp hàng đợi load/store và phát lệnh độc lập. Mỗi lần so sánh chỉ thay một yếu tố. Workload cần có phụ thuộc load-use, stream độc lập, truy cập cùng bank/khác bank, miss cùng dòng để kiểm tra gộp, store-load forwarding và nhánh. Sau kiểm tra chức năng, mới mở rộng sang trace ứng dụng phù hợp với mục tiêu môn học.

## Bằng chứng sẵn có và ranh giới diễn giải {#sec-model-results}

Các số hiện có đến từ mô hình chu kỳ Python riêng, với chín trace tổng hợp, mỗi trace 256 yêu cầu; tám trace chỉ đọc và một trace trộn store/load. Trace ngẫu nhiên dùng seed cố định 2506; các kết quả là một lần chạy cho mỗi cấu hình, không có phép lặp để ước lượng phương sai. Mô hình dùng cache 128 set, 4 way, dòng 64 byte, độ trễ miss 20 chu kỳ và tốc độ phát tối đa một yêu cầu mỗi chu kỳ. MLP là số entry MSHR đang chiếm dụng trung bình trên toàn khoảng đo, kể cả chu kỳ không có miss đang chờ.

Trên trace `random`, sweep MSHR thay đổi dung lượng từ 1 đến 32 trong khi giữ các cấu hình khác theo thiết lập của script. Kết quả `cycles/request` và MLP là [12]:

| Số MSHR | Chu kỳ/yêu cầu | MLP |
|---:|---:|---:|
| 1 | 21,93 | 0,91 |
| 2 | 11,01 | 1,90 |
| 4 | 5,52 | 3,84 |
| 8 | 2,79 | 7,70 |
| 16 | 1,45 | 14,92 |
| 32 | 1,09 | 19,88 |

Ở sweep số bank, MSHR được giữ ở 4, merge và replay bật, còn số bank thay đổi từ 1 đến 8. Trên cùng trace `random`, kết quả là [12]:

| Số bank | Chu kỳ/yêu cầu | Xung đột bank |
|---:|---:|---:|
| 1 | 5,52 | 294 |
| 2 | 5,46 | 109 |
| 4 | 5,44 | 56 |
| 8 | 5,44 | 25 |

Hai bảng là các sweep riêng với thiết lập khác nhau; không nên so sánh trực tiếp giữa các bảng như một phép thử cùng baseline. Trong sweep MSHR, cấu hình 32 entry đạt MLP 19,88. Với tốc độ phát tối đa một yêu cầu mỗi chu kỳ và độ trễ miss 20 chu kỳ, mô hình có thể duy trì tối đa khoảng 20 miss đồng thời trong trạng thái bão hòa; kết quả này gần giới hạn do tốc độ phát và độ trễ quy định. Sweep không thử dung lượng MSHR lớn hơn 32.

Đây là kết quả của **mô hình cache**, không phải CPI của CPU, không phải kết quả của SystemVerilog tích hợp và không chứng minh cấu hình 4 MSHR là tối ưu [12].

## Ước lượng CPI từ chi phí cache đo được {#sec-cpi-evidence}

Báo cáo không có CPI đo được: chưa có mô phỏng tích hợp CPU-cache và chưa có workload lệnh. Tuy vậy, có thể ước lượng CPI bằng cách tách ba thành phần và chỉ lấy đúng một thành phần từ phép đo:

```text
CPI = 1 + f_nhánh × 2 + f_bộ_nhớ × (chu_kỳ/yêu_cầu − 1)
```

Ba số hạng có nguồn khác nhau và được ghi rõ để không bị đọc như một phép đo:

- `1` là CPI của lõi theo thứ tự lệnh khi không có hazard.
- `f_nhánh × 2` là phạt điều khiển. Nhánh được giải quyết ở EX theo chính sách chờ kết quả, nên IF/ID bị giữ hai chu kỳ; đây là giả định về vi điều khiển, không phải số đo.
- `f_bộ_nhớ × (chu_kỳ/yêu_cầu − 1)` là phần lộ ra của truy cập cache. Bộ điều khiển nhận một yêu cầu mỗi chu kỳ, nên `chu_kỳ/yêu_cầu − 1` là số chu kỳ trung bình một yêu cầu giữ máy bận thêm. Với cấu hình chặn, đó là gần như toàn bộ chi phí miss; với cấu hình có MSHR, đó là phần chồng lấp không che được. Chỉ số hạng này lấy từ mô hình.

Không có số hạng load-use riêng. Với hit latency 3 chu kỳ, stall load-use đã nằm trong chi phí mỗi yêu cầu khi truy cập trúng; cộng thêm một lần nữa là đếm trùng chu kỳ, đúng như cảnh báo ở đầu mục này.

`chu_kỳ/yêu_cầu` được đo trên trace `random`, nơi gần như mọi yêu cầu đều miss. `f_bộ_nhớ` và `f_nhánh` là giả định về thành phần lệnh; ba tổ hợp dưới đây bao một khoảng hợp lý cho mã tuần tự thông thường.

| Thành phần lệnh | `f_bộ_nhớ` | `f_nhánh` |
|---|---:|---:|
| cân bằng | 0,30 | 0,15 |
| nhiều load | 0,45 | 0,10 |
| nhiều nhánh | 0,25 | 0,25 |

Kết quả do `experiments/cpi.py` sinh ra, lưu ở `results/cpi.json`:

| Cấu hình | Chu kỳ/yêu cầu | Lộ ra mỗi truy cập | CPI cân bằng | CPI nhiều load | CPI nhiều nhánh |
|---|---:|---:|---:|---:|---:|
| C0 | 21,92 | 20,92 | 7,58 | 10,61 | 6,73 |
| C1 | 21,93 | 20,93 | 7,58 | 10,62 | 6,73 |
| C2 | 5,52 | 4,52 | 2,66 | 3,23 | 2,63 |
| C3 | 5,52 | 4,52 | 2,66 | 3,23 | 2,63 |
| C4 | 5,52 | 4,52 | 2,66 | 3,24 | 2,63 |
| C5 | 5,44 | 4,44 | 2,63 | 3,20 | 2,61 |

C0 là cache chặn; C1 thêm pipeline; C2 thêm bốn MSHR; C3 thêm gộp miss; C4 thêm replay; C5 thêm bốn bank và store buffer.

Ba điều bảng này nói được:

1. **Pipeline một mình không đổi CPI trên trace này.** C0 và C1 chênh 0,01 chu kỳ mỗi yêu cầu. Khi mọi yêu cầu đều miss và chỉ có một MSHR, không có yêu cầu nào để chồng lấp; pipeline chỉ tăng tốc độ nhận yêu cầu, không rút ngắn miss.
2. **Tăng MSHR từ 1 lên 4 là bước duy nhất làm CPI đổi mạnh**, từ 7,58 xuống 2,66 ở tổ hợp cân bằng. Đó là hệ quả trực tiếp của việc chồng lấp miss, đúng như lập luận ở Mục \ref{sec-cache-limits}.
3. **Merge, replay và bốn bank gần như không đổi CPI trên trace ngẫu nhiên** (2,66 xuống 2,63), vì trace này không lặp dòng và xung đột bank chỉ chiếm phần nhỏ. Trên trace có tái sử dụng, kết quả khác; bảng chỉ đúng cho `random`.

Ba giới hạn phải đọc cùng bảng: thành phần lệnh là giả định, không phải đo từ chương trình thật; phạt nhánh 2 chu kỳ ứng với chính sách chờ kết quả ở EX, còn bộ dự đoán nhánh sẽ hạ số hạng này; và phần lộ ra lấy từ mô hình cache, nên kế thừa mọi giới hạn ở Mục \ref{sec-model-results}, kể cả việc mô hình chưa tương đương theo chu kỳ với RTL. CPI ở đây là ước lượng có ghi giả định, không phải CPI của một bộ xử lý đã đo.

# Bàn luận và đánh đổi thiết kế {#sec-discussion}

Cache pipeline có thể tăng khả năng tiếp nhận yêu cầu hoặc giúp đạt chu kỳ clock ngắn hơn, nhưng cũng có thể kéo dài hit latency tính theo chu kỳ và làm load-use đắt hơn. Cải thiện thông lượng cache vì thế không đồng nghĩa tự động với cải thiện hiệu năng CPU. Cần đo cả số chu kỳ lẫn thời gian thực thi, và ghi rõ đường dữ liệu phụ thuộc có forwarding tại thời điểm nào.

Chia bank tăng khả năng truy cập song song khi địa chỉ phân tán, nhưng hiệu quả phụ thuộc ánh xạ địa chỉ và phân bố truy cập. Tăng số bank mà không kiểm soát xung đột có thể chỉ chuyển điểm nghẽn sang arbitration. Tăng số MSHR chỉ hữu ích nếu hệ thống có đủ độc lập để tạo miss đồng thời; MSHR lớn hơn còn tăng trạng thái, logic tra cứu và chi phí chứng minh giao thức.

Prefetch và thực thi ngoài thứ tự có tiềm năng che giấu độ trễ, nhưng là các bước sau baseline: prefetch có thể gây nhiễu cache/băng thông, còn lập lịch ngoài thứ tự đòi hỏi theo dõi phụ thuộc và hoàn tất chính xác. Thứ tự đánh giá được đề xuất là xác nhận tính đúng đắn và correspondence của cache, đo hit latency và bank conflicts, tăng MSHR theo từng mức, sau đó mới đánh giá load/store queue và prefetch. Đây là lựa chọn về trình tự kiểm chứng, không phải kết luận rằng một cơ chế cụ thể chắc chắn nhanh hơn.

# Đe dọa hiệu lực {#sec-validity}

- **Tính đại diện của workload:** trace tổng hợp ngắn và phần lớn chỉ đọc không đại diện cho chương trình thực, workload đa chương trình hay phân bố MLP của một CPU.
- **Độ trung thực của mô hình:** phép đối chiếu ở Mục \ref{sec-model-rtl} khớp mọi kiểm tra chức năng ở ba trong bảy chuỗi; bốn chuỗi có sai khác trạng thái. Khác biệt về băng thông refill, lịch tra cứu và biểu diễn trạng thái từng word là các giả thuyết từ đọc mã, chưa được xác minh bằng can thiệp. Mô hình cũng lệch thời gian so với RTL nên không được dùng để dự đoán số chu kỳ phần cứng.
- **Thiếu thiết kế tích hợp:** chưa có SystemVerilog end-to-end cho cache pipeline, MSHR, bank, load/store queue và lõi phát lệnh. Vì vậy chưa có kết quả CPI/IPC đo được. Ước lượng ở Mục \ref{sec-cpi-evidence} lấy chi phí cache từ mô hình và phần còn lại từ giả định về thành phần lệnh và phạt nhánh.
- **Thiếu kiểm chứng chức năng đầy đủ:** log smoke test hoặc success marker không thay thế kiểm tra kết quả kiến trúc, thứ tự phản hồi và đặc tính exactly-once.
- **Nhiều tham số chưa cố định:** cache hit latency, memory latency, write policy, số cổng bank, kích thước hàng đợi và cơ chế phát lệnh ảnh hưởng kết quả; kết luận phải nêu rõ cấu hình.
- **Khả năng quy kết:** một cấu hình thay đồng thời nhiều trường không cho phép quy kết thay đổi chỉ cho một cơ chế. Các sweep tiếp theo cần tách bank, store buffer, MSHR, merge và replay.
- **Phạm vi đơn lõi:** kết quả không chứng minh tính đúng đắn coherence hoặc thứ tự bộ nhớ giữa nhiều lõi.
- **Khả năng tổng hợp phần cứng:** mô phỏng chu kỳ không cho biết timing closure, diện tích hay năng lượng. Các đại lượng đó cần tổng hợp và ràng buộc công nghệ cụ thể.

# Kết luận và việc tiếp theo {#sec-conclusion}

Hazard của pipeline và giới hạn của cache có quan hệ với nhau nhưng không phải cùng một vấn đề. Forwarding, interlock và dự đoán nhánh xử lý phụ thuộc hoặc quyết định luồng lệnh; bank arbitration, MSHR và hàng đợi load/store xử lý tài nguyên cache, miss đang chờ và thứ tự truy cập bộ nhớ. Cache pipeline có thể đổi độ trễ lấy thông lượng, còn cache không chặn chỉ giúp CPU nếu lõi tạo được yêu cầu độc lập và giữ đúng quan hệ phụ thuộc.

Kiến trúc đề xuất kết hợp cache hai giai đoạn, bốn bank, MSHR, hàng đợi load/store và cơ chế phát lệnh độc lập, nhưng chưa được tích hợp. Demo SystemVerilog hiện có kiểm tra riêng cache controller và interlock load-use; các kết quả đó không phải hiệu năng CPU và không hoàn tất kiến trúc ở Mục \ref{sec-architecture}. Cache controller đã được đối chiếu với mô hình Python ở Mục \ref{sec-model-rtl}: ba trong bảy chuỗi đạt mọi kiểm tra chức năng, bốn chuỗi có sai khác trạng thái; các giải thích cho sai khác mới là giả thuyết từ đọc mã, chưa được xác minh bằng can thiệp. So sánh thời gian cũng cho thấy hai hiện thực chưa tương đương theo chu kỳ.

Ước lượng CPI ở Mục \ref{sec-cpi-evidence} cho thấy trên trace ngẫu nhiên, bước tăng MSHR từ một lên bốn là thay đổi duy nhất có ý nghĩa (7,58 xuống 2,66 theo tổ hợp lệnh cân bằng), còn bản thân pipeline hóa không cải thiện gì khi mọi yêu cầu đều miss. Đó là kết quả của một công thức có giả định về thành phần lệnh và phạt nhánh, không phải phép đo trên CPU.

Các bước tiếp theo:

1. Chốt giao thức request/response, quy tắc thứ tự bộ nhớ, chính sách ghi và giả định thời gian.
2. Mở rộng kiểm tra hazard sang forwarding, nhánh và lệnh sai đường; thêm test riêng cho bank conflict, MSHR đầy, thứ tự phản hồi và store-to-load forwarding.
3. Đồng bộ mô hình với RTL về băng thông refill, thời điểm tra cứu và trạng thái valid từng word; thiết kế can thiệp riêng để kiểm tra các giả thuyết từ `exp002b`–`exp002g`, rồi chạy lại các chuỗi sai. Bổ sung kiểm tra exactly-once và reset khi đang có giao dịch.
4. Cô lập từng cơ chế bằng sweep một trục trên trace đa dạng hơn; báo cáo CPI/IPC chỉ sau khi tích hợp được đường phát lệnh độc lập.
5. Đánh giá area/timing/power nếu công cụ và mục tiêu phần cứng được xác định.

# Tài liệu tham khảo {.unnumbered #references}

[1] D. A. Patterson and J. L. Hennessy, *Computer Organization and Design: The Hardware/Software Interface, RISC-V Edition*, 2nd ed. Morgan Kaufmann, 2020. Các chương về processor pipeline và memory hierarchy.

[2] J. E. Smith, “A Study of Branch Prediction Strategies,” in *Proceedings of the 8th Annual Symposium on Computer Architecture (ISCA ’81)*, 1981, pp. 135–148.

[3] R. M. Tomasulo, “An Efficient Algorithm for Exploiting Multiple Arithmetic Units,” *IBM Journal of Research and Development*, vol. 11, no. 1, pp. 25–33, Jan. 1967, doi: [10.1147/rd.111.0025](https://doi.org/10.1147/rd.111.0025).

[4] D. Kroft, “Lockup-Free Instruction Fetch/Prefetch Cache Organization,” in *Proceedings of the 8th Annual Symposium on Computer Architecture (ISCA ’81)*, Minneapolis, MN, 1981, pp. 81–87. Available: [ACM Digital Library record (legacy catalog identifier, not a registered DOI)](https://dl.acm.org/doi/10.5555/800052.801868).

[5] J. Tuck, L. Ceze, and J. Torrellas, “Scalable Cache Miss Handling for High Memory-Level Parallelism,” in *Proceedings of the 39th Annual IEEE/ACM International Symposium on Microarchitecture (MICRO)*, 2006, pp. 409–422, doi: [10.1109/MICRO.2006.44](https://doi.org/10.1109/MICRO.2006.44).

[6] M. Asiatici and P. Ienne, “Request, Coalesce, Serve, and Forget: Miss-Optimized Memory Systems for Bandwidth-Bound Cache-Unfriendly Applications on FPGAs,” *ACM Transactions on Reconfigurable Technology and Systems*, vol. 15, no. 2, Art. no. 13, pp. 1–33, 2022, doi: [10.1145/3466823](https://doi.org/10.1145/3466823).

[7] N. P. Jouppi, “Improving Direct-Mapped Cache Performance by the Addition of a Small Fully-Associative Cache and Prefetch Buffers,” in *Proceedings of the 17th Annual International Symposium on Computer Architecture*, 1990, pp. 364–373, doi: [10.1109/ISCA.1990.134547](https://doi.org/10.1109/ISCA.1990.134547).

[8] I. Loi and L. Benini, “A Multi-Banked, Multi-Ported, Non-Blocking Shared L2 Cache for MPSoC Platforms,” in *Proceedings of the Design, Automation & Test in Europe Conference & Exhibition (DATE)*, 2014, pp. 1–6, doi: [10.7873/DATE.2014.093](https://doi.org/10.7873/DATE.2014.093).

[9] S. Xu, S. Lu, Z. Shao, X. Liao, and H. Jin, “MiCache: An MSHR-Inclusive Non-Blocking Cache Design for FPGAs,” in *Proceedings of the 2024 ACM/SIGDA International Symposium on Field-Programmable Gate Arrays (FPGA ’24)*, 2024, pp. 22–32, doi: [10.1145/3626202.3637571](https://doi.org/10.1145/3626202.3637571).

[10] G. Vavouliotis, G. Chacon, L. Alvarez, P. V. Gratz, D. A. Jimenez, and M. Casas, “Page Size Aware Cache Prefetching,” in *Proceedings of the 55th IEEE/ACM International Symposium on Microarchitecture (MICRO)*, 2022, pp. 956–974, doi: [10.1109/MICRO56248.2022.00070](https://doi.org/10.1109/MICRO56248.2022.00070).

[11] S. Wu, X. Zhang, Y. Xu, Y. Zhao, T. Lu, and M. Chen, “S-MSHR: A Scalable MSHR Architecture Using Cache Tag Data-Ready Bits and Index Queues,” in *Proceedings of the 2026 IEEE 26th International Symposium on Cluster, Cloud and Internet Computing (CCGrid)*, 2026, pp. 462–471, doi: [10.1109/CCGrid68966.2026.00055](https://doi.org/10.1109/CCGrid68966.2026.00055).

[12] Mã nguồn mô hình cache, sweep MSHR/bank và các bản ghi so sánh mô hình-RTL của dự án. Nguồn repository nội bộ, không phải ấn phẩm độc lập.

# Phụ lục A. Kế hoạch làm việc của nhóm {.unnumbered #appendix-plan}

Kế hoạch được trình bày theo thứ tự công việc và đầu ra vì tài liệu phân công giữa kỳ không nêu ngày hoàn thành.

| Giai đoạn | Công việc và đầu ra | Phụ trách theo kế hoạch |
|---|---|---|
| 1. Nền tảng và thuật ngữ | Thống nhất ví dụ pipeline, các loại hazard và thuật ngữ dùng trong báo cáo. | Đăng |
| 2. Giải pháp phía lõi | Mô tả forwarding, stall/interlock, dự đoán nhánh và giới hạn của pipeline đơn giản. | Vũ Anh |
| 3. Cache pipeline | Mô tả tổ chức cache, phân bank, MSHR và các giả định thiết kế. | Huy, Thái |
| 4. Thực nghiệm và phân tích | Chạy sweep mô hình, kiểm tra demo RTL, đối chiếu hai hiện thực và ghi rõ giới hạn kết quả. | Nhóm dự án |
| 5. Biên tập và hoàn thiện | Ghép các phần, kiểm tra lập luận và trích dẫn, chuẩn hóa định dạng, chuẩn bị bản nộp. | Minh điều phối; cả nhóm rà soát |
| 6. Thuyết trình và trình diễn | Trình bày bối cảnh, bài toán, giải pháp và mô phỏng/demo theo hướng dẫn môn học. | Cả nhóm |

Rủi ro chính và cách xử lý:

| Rủi ro | Ảnh hưởng | Cách xử lý đã áp dụng |
|---|---|---|
| Mô hình chưa tương đương theo chu kỳ với RTL | Không dùng được số chu kỳ của mô hình để dự đoán phần cứng | Tách hai lớp đối chiếu: chức năng bắt buộc, thời gian chỉ báo cáo; nêu rõ độ lệch và nguyên nhân giả thuyết |
| Thiếu mô phỏng CPU-cache tích hợp | Không có CPI đo được | Chỉ công bố ước lượng CPI với giả định ghi rõ; không gán kết quả của cache cho lõi |
| Thời gian kiểm chứng hữu hạn | Chưa phủ hết đường từ chối, reset khi đang có giao dịch, phản hồi sai thứ tự | Đưa các trường hợp này vào kế hoạch kiểm chứng và mục việc tiếp theo |
| Phụ thuộc công cụ | Kết quả khó tái lập trên máy khác | Ghi phiên bản Icarus và hash của mô hình trong `results/manifest.json`; script tự dò đường dẫn công cụ |
