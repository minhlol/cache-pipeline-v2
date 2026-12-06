"""Tổng chu kỳ của mỗi chuỗi EXP-002, đọc từ artefact của hai phía.

Mô hình ghi tổng cửa sổ vào `summary_model.json` (`cycles`). Phía RTL không có
tệp tổng hợp tương ứng, nên tổng được lấy từ sự kiện cuối cùng trong
`events_rtl.jsonl` cộng một: chỉ số chu kỳ là 0-based, còn `cycles` của mô hình
đếm số chu kỳ đã trôi qua. Cùng một quy ước cho cả hai cột thì mới so được.

Chạy từ thư mục gốc kho:

    python experiments/exp002_cycles.py
"""

import json
import sys
from pathlib import Path

sys.stdout.reconfigure(encoding="utf-8", errors="replace")

SEQUENCES = "abcdefg"
COMPARE_DIR = Path("results/compare")
OUT = COMPARE_DIR / "cycles.json"


def last_cycle(path):
    cycle = -1
    with path.open(encoding="utf-8") as handle:
        for line in handle:
            record = json.loads(line)
            cycle = max(cycle, record.get("cycle", -1))
    return cycle


def main():
    rows = []
    for suffix in SEQUENCES:
        seq = "exp002" + suffix
        directory = COMPARE_DIR / seq
        model = json.loads((directory / "summary_model.json").read_text(encoding="utf-8"))
        rtl_cycles = last_cycle(directory / "events_rtl.jsonl") + 1
        model_cycles = model["cycles"]
        rows.append(
            {
                "sequence": seq,
                "model_cycles": model_cycles,
                "rtl_cycles": rtl_cycles,
                "delta": rtl_cycles - model_cycles,
                "requests": model["requests"],
                "model_cycles_per_request": round(model_cycles / model["requests"], 3),
                "rtl_cycles_per_request": round(rtl_cycles / model["requests"], 3),
            }
        )

    OUT.write_text(json.dumps({"convention": "rtl_cycles = last event cycle + 1", "rows": rows}, indent=2) + "\n", encoding="utf-8")

    print("chuỗi      yêu cầu  chu kỳ mô hình  chu kỳ RTL  lệch")
    for row in rows:
        print(f"{row['sequence']:10} {row['requests']:8} {row['model_cycles']:15} {row['rtl_cycles']:10} {row['delta']:+5}")
    print(f"đã ghi {OUT}")


if __name__ == "__main__":
    main()
