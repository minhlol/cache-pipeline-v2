# Kiến trúc và giao thức của bản hiện tại

## 1. Hai đường thí nghiệm

**Đường CPU:** ROM lệnh → CPU IF/ID/EX/MEM/WB → cache → bộ nhớ mô phỏng. CPU đơn phát, in-order, dừng các tầng phía trước khi MEM đang chờ. Cơ chế này minh họa RAW, load-use, forwarding và control hazard, không tạo nhiều load outstanding từ CPU.

**Đường cache:** nguồn trace → cache → bộ nhớ mô phỏng. Nguồn có thể phát liên tiếp khi ready cho phép, nên quan sát được nhiều MSHR, gộp miss và tranh bank. Dữ liệu được kiểm tra theo thứ tự nhận request, response cũng trả theo thứ tự đó.

Hai module RTL hiện hành là `rtl/cache_top.sv` và `rtl/rv32_pipeline.sv`. Các module cũ nằm trong `archive/v1/rtl/`, không được compile chung.

## 2. CPU năm tầng

| Tầng | Việc làm | Trường hợp giữ/hủy |
|---|---|---|
| IF | Đọc ROM tổ hợp bằng PC | Giữ khi phụ thuộc hoặc MEM chờ; hủy khi đổi hướng |
| ID | Giải mã, đọc 32 thanh ghi, tạo immediate | Giữ khi interlock; WB→ID bypass bảo đảm đọc giá trị vừa ghi |
| EX | ALU, so nhánh, tính địa chỉ/đích jump | Forward EX/MEM ưu tiên hơn MEM/WB; giữ khi MEM chờ |
| MEM | Phát một request và đợi response cache | Giữ payload đến handshake, chỉ phát một lần |
| WB | Commit và ghi thanh ghi khác x0 | Lệnh bị lỗi/EBREAK không được tính là retired |

`FORWARDING=1`: bypass cho toán hạng thực sự được dùng. Load-use gây một bubble trước khi consumer vào EX; thời gian chờ cache tại MEM được đếm riêng. `FORWARDING=0`: RAW bị giữ đến khi có giá trị an toàn; WB→ID vẫn thể hiện ngữ nghĩa register file ghi-trước-đọc. Khi cache giữ EX lâu, giá trị được WB ghi phải được chốt vào toán hạng EX, tránh mất nguồn forwarding ở chu kỳ sau.

Nhánh dự đoán tĩnh không lấy, giải quyết ở EX. Nhánh lấy/JAL/JALR hủy hai lệnh trẻ hơn. Store sai nhánh chưa được phép đi vào MEM. Nếu data port báo lỗi, lệnh lỗi không commit và các lệnh trẻ hơn bị hủy.

Hỗ trợ số nguyên RV32I: ALU register/immediate, shift, so sánh có/không dấu, LUI/AUIPC, JAL/JALR, sáu điều kiện branch, LB/LH/LW/LBU/LHU và SB/SH/SW. FENCE là no-op trong môi trường một lõi vốn đã giữ thứ tự bộ nhớ. EBREAK dùng làm kết thúc demo. Không hỗ trợ ECALL, CSR, interrupt, privilege, M/A/C/F/D, TLB/MMU.

`halt_cause` là **mã quy ước của demo**, không phải thanh ghi `mcause`: 0 = EBREAK, 1 = đích lệnh không căn chỉnh, 2 = lệnh không hỗ trợ, 4 = dữ liệu không căn chỉnh/lỗi data port. Không khẳng định tuân thủ toàn bộ cơ chế ngoại lệ RISC-V. Testbench báo lỗi nếu vượt bộ nhớ của môi trường.

## 3. Tổ chức cache

Mặc định: SETS=8, WAYS=2, LINE_WORDS=4, DATA_W=32 → **256 byte dữ liệu**, line 16 byte. Bốn MSHR, bốn bank, queue 32 request. Benchmark dùng SETS=128, WAYS=4, LINE_WORDS=16 → **32 KiB**, line 64 byte. Đây là hai cấu hình khác nhau có ghi rõ ở kết quả.

Một request được chốt toàn bộ `{id, addr, we, byte_enable, wdata}` trong queue rồi qua **S1 chọn → S2 lookup → vùng giữ response**. Vì có thêm ingress queue và handshake đầu ra, không gọi đây là cache hit cố định ba chu kỳ. Sau khi pipeline đầy, giới hạn lookup là một request/chu kỳ khi không có stall; không đồng nghĩa đáp ứng cuối luôn đạt một request/chu kỳ trong mọi workload.

Trạng thái slot: FREE → NEW → PIPE → WAIT_FILL hoặc WRITE hoặc DONE → FREE. Retry chuyển PIPE về NEW, giữ nguyên payload. Con trỏ quét round-robin tránh một miss hết MSHR giữ mãi các load có thể tiến ở phía sau. Queue hữu hạn gây backpressure ở đầu vào.

## 4. Giao thức CPU ↔ cache

- Một giao dịch được nhận đúng tại cạnh lên có `cpu_req_valid && cpu_req_ready`.
- Bên phát giữ valid và toàn bộ payload khi ready=0. ID 16 bit phải duy nhất trong các request còn outstanding.
- Cache chốt kết quả và giữ `cpu_rsp_valid`, ID, địa chỉ, dữ liệu, hit/error/status đến khi `cpu_rsp_ready=1`.
- Mỗi request được nhận có đúng một response, trừ request bị hủy theo reset chung. Response theo thứ tự nhận; xử lý load bên trong có thể vượt nhau, nhưng không retire response vượt đầu queue.
- Cache nhận địa chỉ **word-aligned**; sai căn chỉnh trả `error=1`, dữ liệu 0, không tác động bộ nhớ. CPU tự align địa chỉ và dịch byte enable/data cho LB/LH/SB/SH.
- Store trả response data=0. Mặt nạ be=0 hợp lệ và không đổi byte nào.

`cpu_rsp_status`: 0 = trực tiếp hit, 1 = cấp MSHR mới, 2 = gộp vào miss đang có, 3 = đã retry. Với truy cập sai căn chỉnh phải đọc `error` trước, không diễn giải status là hit. `cpu_rsp_hit` chỉ đánh dấu trường hợp được ghi nhận như direct hit; các bộ đếm hits/misses/merges/retries mô tả sự kiện nội bộ, không tự cộng thành một công thức hit rate chung. Không dùng nhãn status cũ của EXP-002 để đối chiếu bản này.

## 5. Miss, refill, bank và store

Mỗi MSHR giữ line address, vị trí victim, cờ request đã gửi và bitmap các word đã nhận. Victim được khóa ngay khi cấp MSHR, không bị miss khác chọn lại khi chưa refill xong. Ưu tiên way trống rồi thay thế round-robin; không gọi chính sách này là LRU.

Load miss cùng line dùng chung MSHR. Mỗi word có valid bit. Early restart cho phép trả requested word khi beat đó về; các request mới chỉ được hit word đã valid. Khi tắt early restart, phải đợi line đầy. Dù đã trả critical word, MSHR chỉ được giải phóng sau khi đủ tất cả word. Dữ liệu response được chép vào queue, không đọc lại line có thể đã bị thay thế.

Bank được tính `(addr / LINE_BYTES) % BANKS`. Refill ưu tiên lookup nếu cùng bank; khác bank cho phép cả hai tiến. Mô hình dùng mảng RTL và arbitration chức năng, chưa ánh xạ physical SRAM bank hoặc tổng hợp timing. Không có bốn cổng CPU độc lập.

**Write-through + write-allocate:** store miss phải nạp đầy line, cập nhật các byte được chọn, rồi phát write-through. Chỉ trả response sau handshake write với bộ nhớ. Không có dirty line và không cần writeback khi eviction.

**Store là rào thứ tự:** chỉ xử lý store khi nó ở đầu queue, các request trước đã trả response và các refill cũ đã hoàn tất. Load/store phía sau bị giữ đến khi store hoàn tất. Cách này bảo đảm load sau store thấy dữ liệu đúng mà không cần LSQ suy đoán hay store-to-load forwarding. Đổi lại, workload nhiều store có ít chồng lấp; đây là đánh đổi thiết kế, không che bằng số liệu load-only.

## 6. Giao thức cache ↔ bộ nhớ

Đường `mem_req` dùng chung read/write, payload giữ nguyên dưới backpressure.

- Read: `we=0`, địa chỉ đầu line; sau handshake bộ nhớ trả đúng LINE_WORDS beat có địa chỉ word, không lặp và không thiếu. Có thể xen kẽ các line đang outstanding. Cache luôn ready nhận khi không reset.
- Write: `we=1`, địa chỉ word, dữ liệu và byte enable. **Write được coi là hoàn tất tại handshake request**; không có kênh write acknowledgement hay memory error từ backing model. Muốn nối bus thực cần adapter và sửa contract theo bus đó.
- Không trả read response ngay trong cùng cạnh nhận request: response chỉ hợp lệ từ các cạnh sau. Bộ nhớ demo trễ 20 chu kỳ trước khi đủ điều kiện phát, cộng arbitration và chu kỳ trả từng beat.
- Reset phải dùng chung cho cache và bộ nhớ/adapter; hủy mọi read đang pending. Không đưa refill của epoch trước vào cache sau reset. Dữ liệu backing đã ghi được giữ lại, hàng đợi outstanding bị hủy.

`tests/memory_model.sv` dùng bộ nhớ 64 KiB cho CPU/reset. `tests/tb_cache_trace.sv` dùng 1 MiB cho trace. Dữ liệu ban đầu của word tại địa chỉ a là `a XOR 0xa5a5a5e5`, little-endian. Mẫu này giúp nhận ra nhầm địa chỉ/word offset.

## 7. Kiểm chứng và đo

Oracle cache là mô hình byte-memory tuần tự, không dùng thuật toán MSHR của RTL. Testbench còn so toàn bộ backing memory sau drain. Oracle CPU thực thi từng lệnh tuần tự; script so mọi commit cùng trạng thái kiến trúc cuối. Test encoding đã có các hằng lệnh biết trước, cùng các chữ ký kết quả thủ công, giảm nguy cơ hai bộ giải mã cùng sai.

64 test là số **ca/lượt chạy**, không phải phần trăm coverage. Gồm 30 cache (10 hồi quy, 1 reset, 7 trace cũ, 8 workload mới, 4 geometry), 26 CPU (6 chạy demo, 7 directed, 12 random, 1 data fault), 8 oracle. Random dùng seed cố định để tái hiện. Chưa có formal proof, coverage closure hay thử trên FPGA.

| Đại lượng | Định nghĩa |
|---|---|
| Thời gian chờ nhận | accept − arrival |
| Thời gian phục vụ | complete − accept |
| Thời gian đáp ứng | complete − arrival = chờ nhận + phục vụ |
| response_cycles | Từ gốc thời gian test đến phản hồi cuối, tính cả chu kỳ cuối |
| drain_cycles | Đến lúc request, response và toàn bộ refill đều xong |
| MSHR occupancy | Tổng số MSHR đang dùng ở từng chu kỳ / drain_cycles |
| measurement_cycles CPU | last_commit_cycle + 1; từ fetch đầu đến commit cuối |
| CPI CPU | measurement_cycles / retired; bao gồm startup, không tính EBREAK |

Không dùng Little's Law trên các cửa sổ/định nghĩa khác nhau, không coi lượt source_serial là thiết kế cache khác, không đổi cycle sang ns khi chưa có clock frequency được tổng hợp.

## 8. Đọc mã theo thứ tự

1. `programs/chuoi-hazard.s`: xác định kết quả đúng bằng tay.
2. `model/rv32_reference.py`: xem assembler và ý nghĩa kiến trúc từng opcode.
3. `rtl/rv32_pipeline.sv`: decode → forwarding/ALU/hazard → handshake → cập nhật thanh ghi pipeline.
4. `rtl/cache_top.sv`: queue → chọn request → lookup → refill/store → response.
5. `tests/tb_cache_trace.sv`: cách drive handshake, oracle và final drain.
6. `scripts/verify.py`, `scripts/verify_cpu.py`: tiêu chí PASS/FAIL.
7. `scripts/benchmark.py`: tham số được thay từng lượt.
8. `scripts/build_demo.py`: đọc JSON đã xác minh hash và nhúng vào giao diện.

Nguồn ISA: [RISC-V Unprivileged Specification](https://docs.riscv.org/reference/isa/_attachments/riscv-unprivileged.pdf). Đây là tài liệu định nghĩa tập lệnh, không phải chứng nhận rằng lõi demo đã vượt bộ test tuân thủ chính thức.
