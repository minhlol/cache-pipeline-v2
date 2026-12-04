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
---

# Phân công công việc theo kế hoạch giữa kỳ {#contributions .unnumbered}

Bảng dưới đây ghi lại phân công dự kiến trong kế hoạch giữa kỳ; đây không phải thứ hạng đóng góp thực tế đã hoàn thành.

| Thành viên (theo bản kế hoạch) | Phần việc được phân công giữa kỳ |
|---|---|
| Đăng | Trình bày nguyên lý pipeline và các loại hazard. |
| Vũ Anh | Trình bày các kỹ thuật phòng tránh hazard trong pipeline lõi. |
| Huy | Trình bày kiến thức cache cơ bản và cache pipeline. |
| Thái | Trình bày cache không chặn, hazard bộ nhớ và prefetching. |
| Minh | Tích hợp nội dung; chuẩn hóa định dạng; phụ trách phần mở đầu, phân tích CPI, so sánh, kết luận, tài liệu tham khảo và ghép bản cuối. |

\newpage

# Tóm tắt {#abstract .unnumbered}

Pipeline tăng thông lượng lệnh bằng cách cho nhiều lệnh cùng tồn tại ở các giai đoạn khác nhau, nhưng hazard cấu trúc, dữ liệu và điều khiển có thể buộc pipeline chờ hoặc hủy công việc đã nạp. Hệ thống nhớ tạo thêm giới hạn về độ trễ cache, xung đột bank, số miss đang chờ và thứ tự load/store. Báo cáo tổng hợp các cơ chế xử lý những giới hạn này và đề xuất một thiết kế gồm cache dữ liệu hai giai đoạn, bốn bank, MSHR, hàng đợi load/store và đường chuyển tiếp dữ liệu. Các cấu hình này là điểm khởi đầu để đánh giá, không phải kết quả tối ưu. Kết quả định lượng từ các sweep mô hình Python được trình bày riêng với kiểm tra chức năng của hai demo SystemVerilog; chưa có kiến trúc CPU-cache tích hợp hoặc kết quả CPI, tần số, diện tích và năng lượng. Phép đối chiếu mô hình-RTL trên bảy chuỗi (112 yêu cầu) khớp mọi kiểm tra chức năng ở ba chuỗi và có sai khác trạng thái ở bốn chuỗi; các giải thích từ đọc mã chưa được xác minh bằng can thiệp.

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

Ba nhóm hazard cơ bản là:

- **Cấu trúc:** nhiều lệnh cùng cần một tài nguyên trong một chu kỳ, chẳng hạn IF và MEM cùng dùng một bộ nhớ một cổng.
- **Dữ liệu:** một lệnh cần kết quả của lệnh trước. Trong pipeline đơn giản thực thi theo thứ tự lệnh, phụ thuộc đọc sau ghi (RAW) là phụ thuộc dữ liệu cần xử lý trực tiếp. Phụ thuộc ghi sau đọc (WAR) và ghi sau ghi (WAW) thường trở thành vấn đề khi cho phép thực thi ngoài thứ tự.
- **Điều khiển:** nhánh hoặc lệnh nhảy làm thay đổi PC; trước khi biết kết quả, pipeline có thể nạp các lệnh sai đường.

Ví dụ dùng xuyên suốt:

```text
lw   x1, 0(x2)
add  x3, x1, x4
sub  x5, x3, x6
beq  x5, x0, L
```

`add` phụ thuộc vào dữ liệu do `lw` nạp; `sub` phụ thuộc vào `add`; `beq` cần kết quả của `sub` để quyết định nhánh. Ví dụ này cho thấy phụ thuộc dữ liệu và điều khiển có thể nối tiếp nhau. Số chu kỳ cụ thể phụ thuộc vào vị trí giải quyết nhánh, thời điểm dữ liệu cache sẵn sàng, đường chuyển tiếp và chính sách stall; không nên gán một con số cố định nếu chưa xác định các giả định đó [1].

## Xử lý hazard trong lõi {#sec-core-hazards}

**Stall và bubble** giữ các lệnh chưa thể chạy ở IF/ID và đưa một thao tác rỗng vào tầng thích hợp, trong khi các lệnh cũ hơn tiếp tục hoàn tất. Cách này tương đối đơn giản nhưng tiêu tốn chu kỳ.

**Forwarding** đưa kết quả từ các thanh ghi pipeline phía sau về đầu vào cần dữ liệu, thay vì chờ ghi rồi đọc lại tập thanh ghi. Forwarding thường loại bỏ stall cho phụ thuộc ALU-to-ALU. Nó không thể cung cấp dữ liệu load trước khi cache trả dữ liệu; phụ thuộc load-use vẫn cần chờ cho tới thời điểm kết quả thực sự sẵn sàng [1].

**Sắp xếp lệnh tĩnh** có thể đặt lệnh độc lập giữa load và lệnh phụ thuộc để che một phần thời gian chờ. Hiệu quả phụ thuộc vào số lệnh độc lập có sẵn và các ràng buộc bảo toàn ngữ nghĩa.

**Dự đoán nhánh** cho phép nạp lệnh trước khi biết kết quả rẽ nhánh. Dự đoán không rẽ là phương án đơn giản; dự đoán động dùng trạng thái lịch sử để lựa chọn hướng. Dự đoán sai cần hủy các lệnh sai đường và nạp lại từ đích đúng. Tăng độ sâu pipeline có thể làm tăng lượng công việc phải hủy, vì vậy độ chính xác dự đoán cần được xem cùng chi phí phục hồi [1].

**Lập lịch động** cho phép lệnh độc lập tiếp tục tiến triển khi lệnh khác đang chờ toán hạng. Tomasulo mô tả một thuật toán khai thác nhiều đơn vị số học; các thiết kế hiện đại thường kết hợp lập lịch, đổi tên thanh ghi và hoàn tất theo thứ tự để duy trì trạng thái kiến trúc chính xác [1], [2]. Những cơ chế này giảm một số giới hạn của lõi phát lệnh theo thứ tự nhưng làm tăng trạng thái, điều khiển và chi phí kiểm chứng.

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

## AMAT, cache pipeline và cache không chặn {#sec-amat}

Thời gian truy cập bộ nhớ trung bình (AMAT) ở mô hình một cấp được viết:

```text
AMAT = hit time + miss rate × miss penalty
```

Nếu thời gian hit là 1 chu kỳ, tỷ lệ miss là 2% và miss penalty là 20 chu kỳ, AMAT minh họa bằng 1,4 chu kỳ mỗi truy cập. Nó không tự mô tả CPI của CPU, vì CPI còn phụ thuộc số truy cập bộ nhớ trên mỗi lệnh, số chu kỳ miss thật sự làm dừng lõi và mức chồng lấp giữa các sự kiện [1].

Cache pipeline chia một lần truy cập thành nhiều giai đoạn để có thể tăng tần số hoặc bắt đầu một truy cập mới trước khi truy cập trước hoàn tất. Đổi lại, độ trễ hit tính theo chu kỳ có thể tăng. **Độ trễ** của một yêu cầu và **thông lượng** của nhiều yêu cầu là hai đại lượng khác nhau: một cache có thể nhận yêu cầu thường xuyên hơn nhưng trả kết quả của từng load muộn hơn. Điều đó có thể làm tăng thời gian chờ load-use nếu lõi không có đủ lệnh độc lập để che giấu độ trễ [1].

Cache không chặn có thể tiếp tục phục vụ hit trong lúc một miss đang xử lý (**hit under miss**) và phát thêm miss khi còn tài nguyên (**miss under miss**). MSHR lưu trạng thái mỗi dòng đang chờ dữ liệu; các yêu cầu cùng dòng có thể được gộp [3]–[5]. Khi bảng MSHR đầy, thiết kế phải tạo back-pressure hoặc từ chối yêu cầu theo giao thức đã định; một yêu cầu đã được chấp nhận không được bị mất. Đây là yêu cầu của thiết kế đang xét.

MSHR không thay thế hàng đợi load/store. MSHR theo dõi miss của cache; hàng đợi load/store theo dõi các thao tác bộ nhớ chưa hoàn tất, phụ thuộc địa chỉ và thứ tự chương trình. Một load có thể cần nhận dữ liệu từ store cũ hơn cùng địa chỉ thay vì đọc giá trị cũ trong cache. Nạp trước có thể che giấu độ trễ với mẫu truy cập phù hợp, nhưng cũng có thể chiếm băng thông hoặc đẩy dòng hữu ích ra khỏi cache [1], [6].

# Công trình liên quan và các hướng giải pháp {#sec-related}

Các hướng giải pháp khác nhau ở nơi chúng đặt trạng thái và loại giới hạn mà chúng xử lý. Giáo trình Patterson và Hennessy trình bày nền tảng pipeline, forwarding, dự đoán nhánh, phân cấp nhớ và đánh đổi giữa độ trễ với thông lượng [1]. Đây là cơ sở để phân loại cơ chế; các kết quả từ một bộ xử lý hay workload trong tài liệu không được chuyển thành dự đoán cho thiết kế đang đề xuất.

| Hướng | Vấn đề chính | Lợi ích dự kiến | Chi phí hoặc giới hạn |
|---|---|---|---|
| Stall, bubble, interlock | Toán hạng hoặc tài nguyên chưa sẵn sàng | Bảo toàn thực thi đúng bằng cơ chế điều khiển trực tiếp | Mất chu kỳ; stall toàn pipeline có thể chặn cả lệnh độc lập |
| Forwarding | RAW khi kết quả đã có ở một tầng sau | Giảm thời gian chờ ghi rồi đọc thanh ghi | Cần đường dữ liệu và ưu tiên nguồn mới nhất; không giải quyết load trước khi dữ liệu đến |
| Sắp xếp lệnh | Khoảng trống sau load hoặc trước nhánh | Che một phần stall bằng công việc độc lập | Phụ thuộc chương trình và ràng buộc trình biên dịch |
| Dự đoán nhánh | Chưa biết PC tiếp theo | Duy trì nạp lệnh trước khi nhánh được giải quyết | Dự đoán sai gây flush; độ sâu pipeline ảnh hưởng chi phí phục hồi |
| Lập lịch động và đổi tên | Lệnh độc lập bị chặn bởi lệnh đang chờ; WAR/WAW khi thực thi ngoài thứ tự | Tăng khả năng khai thác song song lệnh | Tăng cấu trúc hàng đợi, logic phụ thuộc, đổi tên và kiểm chứng [1], [2] |
| MSHR và cache không chặn | Một miss chặn mọi yêu cầu cache | Theo dõi nhiều miss và gộp miss cùng dòng | Tăng trạng thái; MSHR hữu hạn; lợi ích phụ thuộc khả năng phát yêu cầu độc lập [3]–[5] |
| Chia bank | Tranh chấp cổng truy cập cache | Cho phép truy cập đồng thời tới các bank khác nhau | Truy cập cùng bank vẫn phải chờ; cần arbitration và bố trí dữ liệu thích hợp [7] |
| Victim cache, prefetch buffer | Miss do xung đột hoặc miss có thể dự đoán | Có thể giảm một số miss hoặc che một phần độ trễ | Tốn dung lượng/băng thông; phụ thuộc locality và độ chính xác prefetch [6] |

Tomasulo là nguồn gốc quan trọng cho thảo luận lập lịch động, nhưng không phải bằng chứng rằng đổi tên thanh ghi hoặc thực thi ngoài thứ tự là lựa chọn phù hợp với mọi lõi [2]. Jouppi khảo sát victim cache và prefetch buffer trong bối cảnh cache ánh xạ trực tiếp; kết quả của cấu hình nghiên cứu đó không xác định kích thước hay chính sách tốt nhất cho thiết kế này [6]. Kroft mô tả tổ chức cache lockup-free với trạng thái theo dõi các miss đang xử lý [3]. Các nghiên cứu về MSHR và bảng miss cho thấy tổ chức và khả năng mở rộng của trạng thái miss là câu hỏi thiết kế riêng, không thể rút gọn thành “càng nhiều MSHR càng tốt” [4], [5]. Loi và Benini khảo sát cache L2 chia bank, trong đó các bank tăng băng thông nhưng tranh chấp vẫn cần arbitration; phạm vi của nghiên cứu là một hệ thống MPSoC cụ thể [7]. Xu và cộng sự mô tả MiCache, một thiết kế cache không chặn có MSHR cho hệ thống FPGA; Vavouliotis và cộng sự nghiên cứu prefetching nhận biết kích thước trang; Wu và cộng sự mô tả kiến trúc MSHR dùng bit data-ready trong tag cache và hàng đợi chỉ mục [8]–[10]. Đây là các hướng nghiên cứu liên quan, không phải kết quả đo của mô hình hoặc RTL trong dự án; các con số hiệu năng từ bài báo không được chuyển sang dự án.

Vì vậy, báo cáo chọn hướng kiểm chứng theo từng lớp: trước hết làm rõ chính xác các hazard và giao thức; sau đó đánh giá cache pipeline và bank; cuối cùng mới bật MSHR, hàng đợi load/store và prefetch. Không bật đồng thời nhiều cơ chế trong một thí nghiệm ban đầu, vì khi đó khó xác định thành phần nào tạo ra thay đổi.

# Phân tích vấn đề: xung đột trong pipeline và trong cache {#sec-problem}

## Hazard trong pipeline lệnh {#sec-hazard-pipeline}

Với ví dụ bốn lệnh ở Mục \ref{sec-background}, `add` cần dữ liệu từ `lw`. Nếu load trả dữ liệu sau khi `add` cần toán hạng, pipeline phải giữ lệnh phụ thuộc hoặc đưa bubble vào. Forwarding có thể giảm thời gian chờ cho kết quả ALU của `add` trước khi `sub` cần nó. Khi nhánh `beq` được giải quyết, các lệnh đã nạp theo hướng dự đoán sai phải bị loại bỏ.

Hazard cấu trúc không chỉ là tên gọi cho mọi lần chờ. Nếu IF và MEM dùng chung một cổng bộ nhớ thì đó là tranh chấp tài nguyên; dùng I-cache và D-cache riêng có thể loại bỏ tranh chấp cụ thể này nhưng không loại bỏ xung đột bank trong cache dữ liệu. Tương tự, forwarding giải quyết một số phụ thuộc thanh ghi, không giải quyết phụ thuộc địa chỉ giữa store và load.

## Hazard và giới hạn phía cache {#sec-cache-limits}

Cache pipeline làm tăng số điểm mà yêu cầu có thể bị giữ: tra cứu tag/dữ liệu, chọn way, căn chỉnh byte, bank arbitration và trả lời. Một bank đơn cổng vẫn chỉ nhận được số truy cập giới hạn trong một chu kỳ. Nhiều bank giúp khi yêu cầu phân tán, nhưng không loại bỏ tranh chấp nếu chúng rơi vào cùng bank.

MSHR đầy tạo giới hạn khác: cache không còn chỗ ghi nhận miss mới. Gộp yêu cầu cùng dòng tiết kiệm lần truy cập tới bộ nhớ nhưng cần lưu đủ thông tin cho mọi waiter và trả lời đúng từng yêu cầu. Nếu phản hồi về không theo thứ tự, mỗi phản hồi phải được ghép với đúng giao dịch và đúng lệnh load. Lỗi ghép phản hồi có thể cho ra dữ liệu sai dù tổng số phản hồi trông hợp lý.

Ở phía bộ xử lý, một cache có MSHR không tự động tạo ra nhiều miss đồng thời. Nếu CPU đóng băng toàn bộ pipeline khi load ở MEM bị miss, các lệnh trẻ hơn không thể phát yêu cầu. Muốn tận dụng miss-under-miss cần giữ các lệnh đang chờ, phát được lệnh độc lập, xử lý phụ thuộc dữ liệu và bảo toàn thứ tự hoàn tất kiến trúc. Đây là vấn đề tích hợp bộ xử lý với cache, không chỉ là tăng kích thước bảng MSHR [1], [3], [4].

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

Kiểm tra accounting (`accepted = completed + outstanding` mỗi chu kỳ, cuối chuỗi `outstanding = 0`), identity, thứ tự và phantom traffic đạt ở cả hai phía trong cả bảy chuỗi; kiểm tra dữ liệu đạt ở mọi nơi. Ba chuỗi đạt mọi kiểm tra chức năng; bốn chuỗi còn lại sai khác ở trạng thái: ở `exp002b` và `exp002e` RTL ghi nhận gộp trong khi mô hình ghi hit, còn ở `exp002c` và `exp002g` mô hình ghi nhận gộp trong khi RTL ghi hit [11]. Các sai khác tương quan với một số khác biệt cơ chế thấy qua đọc mã, nhưng chưa được xác minh bằng can thiệp; phần dưới trình bày các giả thuyết, không kết luận nhân quả.

**Băng thông refill, `exp002b` và `exp002e`.** Mô hình đặt thời điểm hoàn tất mỗi fill ở 20 chu kỳ sau miss và có thể tiến hành nhiều fill cùng lúc. RTL và testbench phát refill qua một kênh phản hồi, mỗi beat một word. Trong `exp002b`, các beat cuối của bốn fill đầu xuất hiện ở chu kỳ 21, 22, 23, 24 trong mô hình nhưng ở chu kỳ 22, 39, 56, 73 trong RTL, cách nhau 17 chu kỳ trong log RTL. Khác biệt này phù hợp với giả thuyết rằng mô hình không phản ánh cùng băng thông refill như RTL; chưa có can thiệp riêng để xác nhận đây là nguyên nhân của sai khác trạng thái.

**Thời điểm tra cứu và trạng thái refill từng word, `exp002c` và `exp002g`.** Khi refill và tra cứu cùng nhắm tới bank, mô hình hoãn fill một chu kỳ, còn RTL giữ bank bận trong burst và trì hoãn tra cứu. Ở `exp002c`, mô hình tra cứu yêu cầu 4 ở chu kỳ 42 khi fill chưa hoàn tất ở chu kỳ 44 và ghi nhận gộp; RTL tra cứu ở chu kỳ 49 sau khi fill hoàn tất ở chu kỳ 45 và ghi nhận hit. Ở `exp002g`, mô hình tra cứu hai yêu cầu thứ cấp ở chu kỳ 9 và 11, trước khi fill hoàn tất ở chu kỳ 21, nên ghi nhận gộp. RTL trì hoãn chúng tới chu kỳ 25 và 26; khi đó các word được yêu cầu đã hợp lệ theo bit `word_v` của cache pipeline, nên RTL ghi nhận hit.

Hai hiện thực biểu diễn refill khác nhau: `cache_model.py` chỉ đưa tag của cả dòng vào cache khi fill hoàn tất và không mô hình hóa valid từng word; cấu hình `early` thay đổi thời điểm phản hồi chứ không thêm trạng thái dữ liệu từng beat. `cache_pipeline` RTL dùng `word_v` để nhận biết word nào đã về. Vì thời điểm tra cứu trong mô hình và RTL cũng khác nhau, các bản ghi hiện có không tách được ảnh hưởng của bank busy khỏi khác biệt biểu diễn refill từng word. Do đó, `exp002g` không chứng minh quy tắc gộp sai hay xác lập riêng một lỗi early-restart trong mô hình; đây là một sai khác về thời điểm tra cứu và mô hình hóa refill cần được kiểm tra bằng can thiệp.

Hai chuỗi đối chứng được thêm sau khi thấy sai khác, với dự đoán ghi trong tệp trace trước khi chạy. `exp002f` dự đoán hai phía khớp khi bỏ các fill tranh nhau; 16/16 lần chấp nhận trùng nhau và các yêu cầu sau fill đều có trạng thái `ok` ở hai phía. `exp002g` dự đoán cả hai phía gộp hai yêu cầu giữa fill vào cùng primary; **dự đoán này không đúng**: mô hình ghi nhận gộp, RTL ghi nhận hit. Phần giải thích trên được hình thành sau khi xem kết quả và đọc mã, chưa được kiểm chứng bằng một can thiệp.

Tương đương thời gian không đạt. Cả 16 tra cứu đều lệch ở mọi chuỗi, và mọi lần hoàn tất cũng lệch trừ bốn lần trùng đúng chu kỳ ở `exp002d`. Ở `exp002d` và `exp002f`, nơi bộ điều khiển không stall, mỗi tra cứu chậm đúng một chu kỳ ở RTL. Nơi có stall, toàn bộ phần sau dịch theo stall và độ lệch ở một tra cứu muộn lên tới 10 chu kỳ ở `exp002a`, 29 ở `exp002b`, 12 ở `exp002c`, 30 ở `exp002e` và 16 ở `exp002g`, với độ lệch hoàn tất lớn nhất là 64 chu kỳ [11]. Các bản ghi phù hợp với khác biệt cấu trúc: mô hình đọc mảng trong chu kỳ chấp nhận yêu cầu, còn RTL đăng ký S1 rồi S2. Tuy nhiên, độ lệch một chu kỳ chưa được xác minh bằng một thí nghiệm can thiệp. Mô hình không chính xác theo chu kỳ so với RTL này; do đó không dùng tổng số chu kỳ của mô hình làm bằng chứng về số chu kỳ phần cứng.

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

Trên trace `random`, sweep MSHR thay đổi dung lượng từ 1 đến 32 trong khi giữ các cấu hình khác theo thiết lập của script. Kết quả `cycles/request` và MLP là [11]:

| Số MSHR | Chu kỳ/yêu cầu | MLP |
|---:|---:|---:|
| 1 | 21,93 | 0,91 |
| 2 | 11,01 | 1,90 |
| 4 | 5,52 | 3,84 |
| 8 | 2,79 | 7,70 |
| 16 | 1,45 | 14,92 |
| 32 | 1,09 | 19,88 |

Ở sweep số bank, MSHR được giữ ở 4, merge và replay bật, còn số bank thay đổi từ 1 đến 8. Trên cùng trace `random`, kết quả là [11]:

| Số bank | Chu kỳ/yêu cầu | Xung đột bank |
|---:|---:|---:|
| 1 | 5,52 | 294 |
| 2 | 5,46 | 109 |
| 4 | 5,44 | 56 |
| 8 | 5,44 | 25 |

Hai bảng là các sweep riêng với thiết lập khác nhau; không nên so sánh trực tiếp giữa các bảng như một phép thử cùng baseline. Trong sweep MSHR, cấu hình 32 entry đạt MLP 19,88. Với tốc độ phát tối đa một yêu cầu mỗi chu kỳ và độ trễ miss 20 chu kỳ, mô hình có thể duy trì tối đa khoảng 20 miss đồng thời trong trạng thái bão hòa; kết quả này gần giới hạn do tốc độ phát và độ trễ quy định. Sweep không thử dung lượng MSHR lớn hơn 32.

Đây là kết quả của **mô hình cache**, không phải CPI của CPU, không phải kết quả của SystemVerilog tích hợp và không chứng minh cấu hình 4 MSHR là tối ưu [11].

## Phân tích CPI và giới hạn bằng chứng {#sec-cpi-evidence}

Một mô hình CPI cơ bản có thể ghi:

```text
CPI = CPI_base + C_data + C_control + C_memory
```

Trong đó mỗi `C` phải là số chu kỳ stall **thực sự lộ ra trên mỗi lệnh**. Chỉ cộng trực tiếp được khi các phần đã được định nghĩa sao cho không đếm trùng chu kỳ chồng lấp. Với cache không chặn, miss có thể tiến triển trong lúc CPU làm việc khác; do đó không thể thay `C_memory` bằng tổng độ trễ miss nhân số lần miss nếu chưa mô hình hóa phần độ trễ bị che giấu. Báo cáo không đưa ra CPI đo được vì chưa có mô phỏng tích hợp CPU-cache và chưa có workload CPU để đo các thành phần này.

# Bàn luận và đánh đổi thiết kế {#sec-discussion}

Cache pipeline có thể tăng khả năng tiếp nhận yêu cầu hoặc giúp đạt chu kỳ clock ngắn hơn, nhưng cũng có thể kéo dài hit latency tính theo chu kỳ và làm load-use đắt hơn. Cải thiện thông lượng cache vì thế không đồng nghĩa tự động với cải thiện hiệu năng CPU. Cần đo cả số chu kỳ lẫn thời gian thực thi, và ghi rõ đường dữ liệu phụ thuộc có forwarding tại thời điểm nào.

Chia bank tăng khả năng truy cập song song khi địa chỉ phân tán, nhưng hiệu quả phụ thuộc ánh xạ địa chỉ và phân bố truy cập. Tăng số bank mà không kiểm soát xung đột có thể chỉ chuyển điểm nghẽn sang arbitration. Tăng số MSHR chỉ hữu ích nếu hệ thống có đủ độc lập để tạo miss đồng thời; MSHR lớn hơn còn tăng trạng thái, logic tra cứu và chi phí chứng minh giao thức.

Prefetch và thực thi ngoài thứ tự có tiềm năng che giấu độ trễ, nhưng là các bước sau baseline: prefetch có thể gây nhiễu cache/băng thông, còn lập lịch ngoài thứ tự đòi hỏi theo dõi phụ thuộc và hoàn tất chính xác. Thứ tự đánh giá được đề xuất là xác nhận tính đúng đắn và correspondence của cache, đo hit latency và bank conflicts, tăng MSHR theo từng mức, sau đó mới đánh giá load/store queue và prefetch. Đây là lựa chọn về trình tự kiểm chứng, không phải kết luận rằng một cơ chế cụ thể chắc chắn nhanh hơn.

# Đe dọa hiệu lực {#sec-validity}

- **Tính đại diện của workload:** trace tổng hợp ngắn và phần lớn chỉ đọc không đại diện cho chương trình thực, workload đa chương trình hay phân bố MLP của một CPU.
- **Độ trung thực của mô hình:** phép đối chiếu ở Mục \ref{sec-model-rtl} khớp mọi kiểm tra chức năng ở ba trong bảy chuỗi; bốn chuỗi có sai khác trạng thái. Khác biệt về băng thông refill, lịch tra cứu và biểu diễn trạng thái từng word là các giả thuyết từ đọc mã, chưa được xác minh bằng can thiệp. Mô hình cũng lệch thời gian so với RTL nên không được dùng để dự đoán số chu kỳ phần cứng.
- **Thiếu thiết kế tích hợp:** chưa có SystemVerilog end-to-end cho cache pipeline, MSHR, bank, load/store queue và lõi phát lệnh. Vì vậy chưa có kết quả CPI/IPC tích hợp.
- **Thiếu kiểm chứng chức năng đầy đủ:** log smoke test hoặc success marker không thay thế kiểm tra kết quả kiến trúc, thứ tự phản hồi và đặc tính exactly-once.
- **Nhiều tham số chưa cố định:** cache hit latency, memory latency, write policy, số cổng bank, kích thước hàng đợi và cơ chế phát lệnh ảnh hưởng kết quả; kết luận phải nêu rõ cấu hình.
- **Khả năng quy kết:** một cấu hình thay đồng thời nhiều trường không cho phép quy kết thay đổi chỉ cho một cơ chế. Các sweep tiếp theo cần tách bank, store buffer, MSHR, merge và replay.
- **Phạm vi đơn lõi:** kết quả không chứng minh tính đúng đắn coherence hoặc thứ tự bộ nhớ giữa nhiều lõi.
- **Khả năng tổng hợp phần cứng:** mô phỏng chu kỳ không cho biết timing closure, diện tích hay năng lượng. Các đại lượng đó cần tổng hợp và ràng buộc công nghệ cụ thể.

# Kết luận và việc tiếp theo {#sec-conclusion}

Hazard của pipeline và giới hạn của cache có quan hệ với nhau nhưng không phải cùng một vấn đề. Forwarding, interlock và dự đoán nhánh xử lý phụ thuộc hoặc quyết định luồng lệnh; bank arbitration, MSHR và hàng đợi load/store xử lý tài nguyên cache, miss đang chờ và thứ tự truy cập bộ nhớ. Cache pipeline có thể đổi độ trễ lấy thông lượng, còn cache không chặn chỉ giúp CPU nếu lõi tạo được yêu cầu độc lập và giữ đúng quan hệ phụ thuộc.

Kiến trúc đề xuất kết hợp cache hai giai đoạn, bốn bank, MSHR, hàng đợi load/store và cơ chế phát lệnh độc lập, nhưng chưa được tích hợp. Demo SystemVerilog hiện có kiểm tra riêng cache controller và interlock load-use; các kết quả đó không phải hiệu năng CPU và không hoàn tất kiến trúc ở Mục \ref{sec-architecture}. Cache controller đã được đối chiếu với mô hình Python ở Mục \ref{sec-model-rtl}: ba trong bảy chuỗi đạt mọi kiểm tra chức năng, bốn chuỗi có sai khác trạng thái; các giải thích cho sai khác mới là giả thuyết từ đọc mã, chưa được xác minh bằng can thiệp. So sánh thời gian cũng cho thấy hai hiện thực chưa tương đương theo chu kỳ.

Các bước tiếp theo:

1. Chốt giao thức request/response, quy tắc thứ tự bộ nhớ, chính sách ghi và giả định thời gian.
2. Mở rộng kiểm tra hazard sang forwarding, nhánh và lệnh sai đường; thêm test riêng cho bank conflict, MSHR đầy, thứ tự phản hồi và store-to-load forwarding.
3. Đồng bộ mô hình với RTL về băng thông refill, thời điểm tra cứu và trạng thái valid từng word; thiết kế can thiệp riêng để kiểm tra các giả thuyết từ `exp002b`–`exp002g`, rồi chạy lại các chuỗi sai. Bổ sung kiểm tra exactly-once và reset khi đang có giao dịch.
4. Cô lập từng cơ chế bằng sweep một trục trên trace đa dạng hơn; báo cáo CPI/IPC chỉ sau khi tích hợp được đường phát lệnh độc lập.
5. Đánh giá area/timing/power nếu công cụ và mục tiêu phần cứng được xác định.

# Tài liệu tham khảo {.unnumbered #references}

[1] D. A. Patterson and J. L. Hennessy, *Computer Organization and Design: The Hardware/Software Interface, RISC-V Edition*, 2nd ed. Morgan Kaufmann, 2020. ISBN: 9780128203316. Các chương về processor pipeline và memory hierarchy.

[2] R. M. Tomasulo, “An Efficient Algorithm for Exploiting Multiple Arithmetic Units,” *IBM Journal of Research and Development*, vol. 11, no. 1, pp. 25–33, Jan. 1967, doi: [10.1147/rd.111.0025](https://doi.org/10.1147/rd.111.0025).

[3] D. Kroft, “Lockup-Free Instruction Fetch/Prefetch Cache Organization,” in *Proceedings of the 8th Annual Symposium on Computer Architecture (ISCA ’81)*, Minneapolis, MN, 1981, pp. 81–87. Available: [ACM Digital Library record (legacy catalog identifier, not a registered DOI)](https://dl.acm.org/doi/10.5555/800052.801868).

[4] J. Tuck, L. Ceze, and J. Torrellas, “Scalable Cache Miss Handling for High Memory-Level Parallelism,” in *Proceedings of the 39th Annual IEEE/ACM International Symposium on Microarchitecture (MICRO)*, 2006, pp. 409–422, doi: [10.1109/MICRO.2006.44](https://doi.org/10.1109/MICRO.2006.44).

[5] M. Asiatici and P. Ienne, “Request, Coalesce, Serve, and Forget: Miss-Optimized Memory Systems for Bandwidth-Bound Cache-Unfriendly Applications on FPGAs,” *ACM Transactions on Reconfigurable Technology and Systems*, vol. 15, no. 2, Art. no. 13, pp. 1–33, 2022, doi: [10.1145/3466823](https://doi.org/10.1145/3466823).

[6] N. P. Jouppi, “Improving Direct-Mapped Cache Performance by the Addition of a Small Fully-Associative Cache and Prefetch Buffers,” in *Proceedings of the 17th Annual International Symposium on Computer Architecture*, 1990, pp. 364–373, doi: [10.1109/ISCA.1990.134547](https://doi.org/10.1109/ISCA.1990.134547).

[7] I. Loi and L. Benini, “A Multi-Banked, Multi-Ported, Non-Blocking Shared L2 Cache for MPSoC Platforms,” in *Proceedings of the Design, Automation & Test in Europe Conference & Exhibition (DATE)*, 2014, pp. 1–6, doi: [10.7873/DATE.2014.093](https://doi.org/10.7873/DATE.2014.093).

[8] S. Xu, S. Lu, Z. Shao, X. Liao, and H. Jin, “MiCache: An MSHR-Inclusive Non-Blocking Cache Design for FPGAs,” in *Proceedings of the 2024 ACM/SIGDA International Symposium on Field-Programmable Gate Arrays (FPGA ’24)*, 2024, pp. 22–32, doi: [10.1145/3626202.3637571](https://doi.org/10.1145/3626202.3637571).

[9] G. Vavouliotis, G. Chacon, L. Alvarez, P. V. Gratz, D. A. Jimenez, and M. Casas, “Page Size Aware Cache Prefetching,” in *Proceedings of the 55th IEEE/ACM International Symposium on Microarchitecture (MICRO)*, 2022, pp. 956–974, doi: [10.1109/MICRO56248.2022.00070](https://doi.org/10.1109/MICRO56248.2022.00070).

[10] S. Wu, X. Zhang, Y. Xu, Y. Zhao, T. Lu, and M. Chen, “S-MSHR: A Scalable MSHR Architecture Using Cache Tag Data-Ready Bits and Index Queues,” in *Proceedings of the 2026 IEEE 26th International Symposium on Cluster, Cloud and Internet Computing (CCGrid)*, 2026, pp. 462–471, doi: [10.1109/CCGrid68966.2026.00055](https://doi.org/10.1109/CCGrid68966.2026.00055).

[11] Mã nguồn mô hình cache, sweep MSHR/bank và các bản ghi so sánh mô hình-RTL của dự án. Nguồn repository nội bộ, không phải ấn phẩm độc lập.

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
