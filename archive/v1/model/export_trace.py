"""Xuất trace của mô hình ra file để RTL chạy lại đúng từng địa chỉ.

Mỗi dòng: addr(hex) we(0/1) wdata(hex). Dùng chung nguồn với cache_model.traces()
nên hai bên không thể lệch trace.

    python model/export_trace.py            # ghi demo/traces/*.txt
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cache_model as M                     # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "demo", "traces")

KEEP = ["hot-word", "sequential", "random", "line-burst", "same-bank",
        "store-load", "mshr-sat", "dep-limited", "independent"]

# Trace thứ tám, không thuộc bộ bảy trace của mô hình: nó tồn tại để đẩy line ra
# khỏi cache rồi hỏi lại, thứ mà bảy trace kia không làm. Vì vậy nó được sinh
# riêng thay vì nằm trong traces() -- thêm vào đó sẽ đổi bảng 7.5 và nhiệt đồ.
EXTRA = {"reuse": lambda: M.eviction_trace()}


def main():
    os.makedirs(OUT, exist_ok=True)
    tr = M.traces()
    for name in KEEP:
        path = os.path.join(OUT, name + ".txt")
        with open(path, "w", encoding="ascii", newline="\n") as f:
            for r in tr[name]:
                f.write("%08x %d %08x\n" % (r.addr, 1 if r.is_store else 0,
                                            0x1000 + r.rid))
        print("wrote %-28s %d dòng" % (os.path.relpath(path, ROOT), len(tr[name])))
    for name, make in EXTRA.items():
        rows = make()
        path = os.path.join(OUT, name + ".txt")
        with open(path, "w", encoding="ascii", newline="\n") as f:
            for r in rows:
                f.write("%08x %d %08x\n" % (r.addr, 0, 0))
        print("wrote %-28s %d dòng (eviction)" % (os.path.relpath(path, ROOT), len(rows)))


if __name__ == "__main__":
    main()
