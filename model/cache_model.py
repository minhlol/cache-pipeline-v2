"""
Request-level cycle model of a 3-stage L1 data cache controller.

Why this exists: chapter 7 of the report needs numbers and this machine has
neither an RTL simulator nor a CPU core model. The model reproduces only the
controller behaviour the report reasons about: pipelined acceptance, MSHR
capacity and merging, replay versus head-of-line stall, banked arrays and a
store buffer. It is not a CPU simulator; no IPC, no branch prediction.

Timing, matched to chapter 2 of the report:
  hit latency  = 3 cycles pipelined (array read, tag compare, word select); the C0
                 blocking baseline charges 2 cycles per request
  miss penalty = MISS_LATENCY cycles of memory time after miss detection
  C0 baseline  = one request at a time, one array access per cycle

Address map: 32 KiB, 4-way, 64 B line -> 128 sets, 6 offset bits, 7 index bits.

Metrics are per request, counted on the first lookup only. Retries caused by a
full MSHR are counted separately in retries/retry_hits and never inflate the hit
rate. The hit rate returned by `hit_rate()` counts hits plus merged secondary misses, so
it varies with the merge and early-restart configuration rather than being geometry-invariant.
"""

import random
from collections import deque
from dataclasses import dataclass

SETS = 128
WAYS = 4
MISS_LATENCY = 20

# Memory pattern for the correspondence experiment (EXP-002). The RTL testbench uses the
# same function, so a read that misses must return this value on both sides. The pattern
# is per word address, not per line, so "correct line, wrong word" is visible.
MEM_XOR = 0xA5A5A5E5


def mem_word(addr):
    return addr ^ MEM_XOR


@dataclass
class Req:
    rid: int
    addr: int
    is_store: bool = False
    arrival: int = 0
    start: int = 0          # cycle the request entered stage 1
    wdata: int = 0          # store payload, read only when is_store


@dataclass
class Cfg:
    name: str
    pipelined: bool = True
    mshr: int = 1
    merge: bool = False
    replay: bool = False
    banks: int = 1
    store_buf: bool = False
    # Preload: số line đầu tiên (theo thứ tự xuất hiện trong trace) được nạp sẵn trước khi đo.
    # 0 = cold start, mặc định, giữ nguyên mọi số cũ. Đây là chính sách trạng thái ban đầu,
    # tách khỏi chính sách cửa sổ đo: preload không thay đổi mốc bắt đầu interval.
    preload_lines: int = 0
    # Critical-word-first: word mà request miss hỏi được trả ngay khi beat đầu
    # về, không chờ ghép đủ cả line. Chỉ đúng MỘT waiter mỗi entry -- người đã
    # khởi phát request bộ nhớ, vì địa chỉ fill là địa chỉ của họ.
    cwf: bool = False
    # Early restart: CPU tiếp tục ngay khi word của nó đã về, không chờ cả line.
    # Cần trạng thái "word nào đã về", tức một bit valid mỗi word -- và RTL có đúng
    # cơ chế đó (cache_pipeline.sv giữ word_v), nên early=True là cấu hình mô tả RTL,
    # không phải một thiết kế giả định.
    early: bool = False


@dataclass
class Result:
    cycles: int = 0
    served: int = 0
    latency: int = 0        # arrival -> response, includes queueing
    svc: int = 0            # accept -> response, the cache access latency
    hits: int = 0
    misses: int = 0
    merges: int = 0
    mshr_full: int = 0
    stall_cycles: int = 0
    retries: int = 0
    retry_hits: int = 0
    conflicts: int = 0
    mlp: float = 0.0

    def hit_rate(self, n):
        """Requests served without a fresh memory request: array hits plus
        merged secondary misses. Comparable across configurations."""
        return 100.0 * (self.hits + self.merges) / max(1, n)

    def cyc_per_req(self, n):
        return self.cycles / max(1, n)

    def avg_lat(self):
        return self.latency / max(1, self.served)

    def avg_svc(self):
        return self.svc / max(1, self.served)


class Cache:
    """Set-associative tag store, round-robin replacement inside a set."""

    def __init__(self):
        self.sets = {}
        self.next_way = {}
        # Word contents written by stores, keyed by byte address. A read takes the last
        # store to that address, otherwise the memory pattern. Exact for traces that
        # never evict a line; the correspondence traces touch at most eight lines of 512.
        self.data = {}

    @staticmethod
    def line(addr):
        return addr >> 6

    @staticmethod
    def setidx(addr):
        return (addr >> 6) & (SETS - 1)

    @staticmethod
    def tag(addr):
        return (addr >> 6) >> 7

    def probe(self, addr):
        ways = self.sets.get(self.setidx(addr))
        return bool(ways) and self.tag(addr) in ways

    def probe_way(self, addr):
        """Way index of the hit, or -1 on a miss."""
        ways = self.sets.get(self.setidx(addr)) or []
        if self.tag(addr) in ways:
            return ways.index(self.tag(addr))
        return -1

    def read_word(self, addr):
        return self.data.get(addr, mem_word(addr))

    def fill(self, addr):
        s = self.setidx(addr)
        ways = self.sets.setdefault(s, [])
        if self.tag(addr) in ways:
            return
        if len(ways) < WAYS:
            ways.append(self.tag(addr))
        else:
            ptr = self.next_way.get(s, 0) % WAYS
            ways[ptr] = self.tag(addr)
            self.next_way[s] = ptr + 1


def preload(cache, trace, n):
    """Nạp sẵn `n` line đầu tiên theo thứ tự xuất hiện trong trace, sạch và valid.

    Vì sao theo trace chứ không theo địa chỉ gốc: trace là thứ duy nhất cả hai phía cùng biết,
    nên "nạp sẵn n line mà trace sẽ chạm tới" là định nghĩa tái lập được. Nạp theo địa chỉ
    0..n-1 thì phụ thuộc vào việc trace nằm ở đâu trong không gian địa chỉ, và mọi phép so
    sánh sau đó sẽ so hai trạng thái ban đầu khác nhau mà không ai thấy.
    """
    seen = set()
    for req in trace:
        line = Cache.line(req.addr)
        if line in seen:
            continue
        seen.add(line)
        cache.fill(req.addr)
        if len(seen) >= n:
            return


def run(cfg, trace, max_cycles=2_000_000, obs=None):
    r = Result()
    n = len(trace)

    # ---------------- C0: no pipeline, one request end to end --------------
    if not cfg.pipelined:
        if obs is not None:
            # There is no pipeline to observe and inventing one would be a second
            # machine, not a measurement of this one. EXP-002 runs pipelined.
            raise NotImplementedError("the blocking baseline has no checkpoint stream")
        cache = Cache()
        if cfg.preload_lines:
            preload(cache, trace, cfg.preload_lines)
        t = 0
        for req in trace:
            # A serial machine still cannot start a request that does not exist yet.
            # Without this, the blocking baseline silently ignores each request's issue
            # time and looks 3x faster than the pipelined one on a dependency chain.
            t = max(t, req.arrival)
            if cache.probe(req.addr):
                r.hits += 1
                cost = 2
            else:
                r.misses += 1
                cache.fill(req.addr)
                cost = 2 + MISS_LATENCY
            t += cost
            r.served += 1
            r.latency += cost
            r.svc += cost
        r.cycles = t
        return r

    cache = Cache()
    if cfg.preload_lines:
        preload(cache, trace, cfg.preload_lines)
    inbox = deque(trace)
    replay_q = deque()          # (req, reason)
    s1 = {}                     # cycle -> (req, bank)   array read
    resp = []                   # (cycle, req)
    mshr = {}                   # eid -> entry
    mshr_of_line = {}
    next_eid = 0
    free = cfg.mshr
    held = None                 # request pinned in stall-all mode
    store_pending = {}
    writes = []                 # deferred store-buffer writes
    checked = set()             # rids already classified at first lookup
    stall = 0
    mlp_sum = 0
    t = 0

    # EXP-002 observation state. Every hook below only appends to a record; none of it
    # feeds back into a decision, which is what keeps the 54 ladder cells unchanged.
    arrivals = deque(trace)
    txn_of = {}
    merged_owner = {}
    replayed = set()
    accept_order = 0
    complete_order = 0

    def emit_events():
        while arrivals:
            areq = arrivals[0]
            if areq.arrival > t:
                return
            arrivals.popleft()
            obs.event(areq.arrival, areq.rid, "arrival", "workload",
                      {"queue_depth": len(inbox)})

    def open_txn(req, cycle, bank):
        nonlocal accept_order
        rec = txn_of.get(req.rid)
        if rec is None:
            accept_order += 1
            rec = txn_of[req.rid] = {
                "request_id": req.rid, "address": req.addr,
                "operation": "write" if req.is_store else "read",
                "write_data": req.wdata if req.is_store else None,
                "response_data": None, "response_status": "ok",
                "accept_cycle": cycle, "complete_cycle": None,
                "mshr_primary": req.rid, "accept_order": accept_order,
                "complete_order": None,
            }
        else:
            # a replayed request re-enters stage 1; its position in the acceptance
            # sequence was fixed the first time
            rec["accept_cycle"] = cycle
        obs.event(cycle, req.rid, "accept", "s1", {"bank": bank})

    def bank_of(line):
        return line % cfg.banks

    while r.served < n:
        if t > max_cycles:
            raise RuntimeError(f"{cfg.name}: does not drain")

        if obs is not None:
            emit_events()

        # ---- stage 1: accept one request ---------------------------------
        launched = None
        if held is not None:
            # stall-all mode: nothing new enters until an MSHR entry frees
            if free > 0:
                launched, held = held, None
                r.retries += 1
            else:
                stall += 1
        else:
            if replay_q:
                req, reason = replay_q[0]
                busy = {b for (_, b) in s1.get(t, [])}
                if (reason == "mshr" and free > 0) or \
                   (reason == "bank" and bank_of(Cache.line(req.addr)) not in busy):
                    replay_q.popleft()
                    r.retries += 1
                    replayed.add(req.rid)
                    launched = req
            if launched is None and inbox and inbox[0].arrival <= t:
                launched = inbox.popleft()
        if launched is not None:
            launched.start = t
            s1.setdefault(t, []).append(
                (launched, bank_of(Cache.line(launched.addr))))
            if obs is not None:
                open_txn(launched, t, bank_of(Cache.line(launched.addr)))

        # ---- refills and deferred writes contend for the array ports -----
        busy = {b for (_, b) in s1.get(t, [])}
        for w in [w for w in writes if w["ready"] == t]:
            if w["bank"] in busy and w["delay"] < 2:
                w["delay"] += 1
                w["ready"] = t + 1
                r.conflicts += 1
            else:
                writes.remove(w)

        for eid in [e for e, v in mshr.items() if v["done"] == t]:
            e = mshr[eid]
            if e["bank"] in busy and e["delay"] < 2:
                e["delay"] += 1
                e["done"] = t + 1
                r.conflicts += 1
                continue
            del mshr[eid]
            if mshr_of_line.get(e["line"]) == eid:
                del mshr_of_line[e["line"]]
            free += 1
            cache.fill(e["addr"])
            if obs is not None:
                # The model has one fill event per line, not a beat stream: beat = WORDS
                # means "the last beat". Intermediate beats are not modelled and the
                # comparator must not read their absence as a mismatch.
                obs.event(t, e["owner"], "refill", "mem",
                          {"line": e["line"], "beat": WORDS, "of": WORDS})
            for w in e["waiters"]:
                # Thường: phải ghép đủ line rồi mới chọn word -> +3. Có CWF thì
                # word của chính người khởi phát về ngay với beat đầu -> +1.
                crit = cfg.cwf and (w.addr >> 6) == (e["addr"] >> 6) and \
                       ((w.addr & 63) == (e["addr"] & 63))
                resp.append((t + (1 if crit else 3), w))

        # ---- stage 2: tag compare for the read issued last cycle ---------
        for req, _ in s1.get(t - 1, []):
            first = req.rid not in checked
            checked.add(req.rid)

            if (not req.is_store) and cfg.store_buf and req.addr in store_pending:
                if first:
                    r.hits += 1
                else:
                    r.retry_hits += 1
                if obs is not None:
                    obs.event(t, req.rid, "lookup", "s2",
                              {"hit": True, "set": Cache.setidx(req.addr), "way": -1})
                resp.append((t + 1, req))
                continue

            way = cache.probe_way(req.addr)
            if obs is not None:
                obs.event(t, req.rid, "lookup", "s2",
                          {"hit": way >= 0, "set": Cache.setidx(req.addr), "way": way})
            if way >= 0:
                if first:
                    r.hits += 1
                else:
                    r.retry_hits += 1
                if req.is_store:
                    store_pending[req.addr] = t
                    if cfg.store_buf:
                        writes.append({"bank": bank_of(Cache.line(req.addr)),
                                       "ready": t + 1, "delay": 0})
                        resp.append((t + 1, req))
                    else:
                        resp.append((t + 2, req))    # store writes in stage 3
                else:
                    resp.append((t + 1, req))
            else:
                if first:
                    r.misses += 1
                line = Cache.line(req.addr)
                eid = mshr_of_line.get(line) if cfg.merge else None
                if first and eid is not None and eid in mshr:
                    r.merges += 1
                # Word thứ k của line về ở beat thứ k; early restart cho request
                # đã có word của nó đi tiếp ngay, không chờ beat cuối.
                w_off = (req.addr >> 2) % WORDS
                if eid is not None and eid in mshr:
                    if obs is not None:
                        owner = mshr[eid]["owner"]
                        merged_owner[req.rid] = owner
                        obs.event(t, req.rid, "mshr", "mshr",
                                  {"action": "merge", "entry": eid, "primary": owner})
                    if cfg.early:
                        # Beat cuối về đúng lúc `done`; beat của word w về sớm
                        # hơn (WORDS-1-w) chu kỳ. Nếu tính từ `start` thì lần
                        # nạp bị dài gấp đôi và early restart trông như làm
                        # chậm đi -- đúng lỗi tôi mắc ở lần chạy đầu.
                        avail = mshr[eid]["done"] - (WORDS - 1) + w_off
                        resp.append((max(t + 1, avail + 1), req))
                    else:
                        mshr[eid]["waiters"].append(req)     # secondary miss
                elif free > 0:
                    free -= 1
                    mshr[next_eid] = {"line": line, "addr": req.addr,
                                      "done": t + MISS_LATENCY,
                                      "bank": bank_of(line),
                                      "start": t,
                                      "owner": req.rid,
                                      "waiters": [] if cfg.early else [req],
                                      "delay": 0}
                    if obs is not None:
                        obs.event(t, req.rid, "mshr", "mshr",
                                  {"action": "allocate", "entry": next_eid,
                                   "primary": req.rid})
                        obs.event(t, req.rid, "mem_issue", "mem", {"line": line})
                    if cfg.early:
                        avail = (t + MISS_LATENCY) - (WORDS - 1) + w_off
                        resp.append((max(t + 1, avail + 1), req))
                    mshr_of_line[line] = next_eid
                    next_eid += 1
                else:
                    if first:
                        r.mshr_full += 1
                    if obs is not None:
                        obs.event(t, req.rid, "mshr", "mshr",
                                  {"action": "refuse", "entry": -1, "primary": -1})
                    if cfg.replay:
                        replay_q.append((req, "mshr"))
                    elif held is None:
                        held = req                  # stall the whole pipeline
                    else:
                        replay_q.append((req, "mshr"))

        # ---- stage 3 / response ------------------------------------------
        for item in [x for x in resp if x[0] == t]:
            resp.remove(item)
            r.served += 1
            r.latency += t - item[1].arrival + 1
            r.svc += t - item[1].start + 1
            if obs is not None:
                done = item[1]
                status = ("merged_into" if done.rid in merged_owner
                          else "replayed" if done.rid in replayed else "ok")
                payload = None
                if done.is_store:
                    cache.data[done.addr] = done.wdata
                else:
                    payload = cache.read_word(done.addr)
                complete_order += 1
                rec = txn_of[done.rid]
                rec["response_data"] = payload
                rec["response_status"] = status
                rec["complete_cycle"] = t
                rec["complete_order"] = complete_order
                rec["mshr_primary"] = merged_owner.get(done.rid, done.rid)
                obs.event(t, done.rid, "complete", "s3", {"status": status})
                obs.txn(rec)

        if mshr:
            mlp_sum += len(mshr)
        t += 1

    r.cycles = t
    r.stall_cycles = stall
    r.mlp = mlp_sum / max(1, t)
    return r


def traces(n=256):
    """Eight synthetic streams plus two that exist to bound the MLP argument.

    `dep-limited` issues one request every MISS_LATENCY+3 cycles: the shape of a chain of
    loads where each address depends on the previous value. Achieved MLP must stay near 1
    no matter how many MSHRs exist, which makes it the control for any MSHR claim.
    `independent` makes all requests available at cycle 0: the opposite extreme.

    `arrival` is the cycle a request becomes available to the controller, and the model
    must not accept a request before that cycle. Every stream is a deterministic function
    of the seed 2506, so the same trace is reproduced by any run on any machine.
    """
    rnd = random.Random(2506)
    seq = [Req(i, 0x01000 + i * 4) for i in range(n)]
    rndm = [Req(i, rnd.randrange(0, SETS * WAYS * 64 * 32) & ~3) for i in range(n)]
    burst = [Req(i, 0x04000 + (i // 4) * 64 + (i % 4) * 4) for i in range(n)]
    samebank = [Req(i, 0x08000 + (i // 4) * 256 + (i % 4) * 4) for i in range(n)]
    mixed = []
    for i in range(n // 2):
        a = 0x20000 + (i % 64) * 64
        mixed.append(Req(2 * i, a, is_store=True))
        mixed.append(Req(2 * i + 1, a, is_store=False))
    sat = [Req(i, 0x9000 + i * 256) for i in range(n)]
    hot = [Req(i, 0x01000) for i in range(n)]          # pure hit stream
    dep = [Req(i, 0x30000 + (i % 64) * 64) for i in range(n)]
    ind = [Req(i, 0x40000 + (i % 64) * 64) for i in range(n)]
    out = {"hot-word": hot, "sequential": seq, "random": rndm, "line-burst": burst,
           "same-bank": samebank, "store-load": mixed, "mshr-sat": sat,
           "dep-limited": dep, "independent": ind}
    for name, lst in out.items():
        gap = 1
        if name == "dep-limited":
            gap = MISS_LATENCY + 3
        elif name == "independent":
            gap = 0
        for r in lst:
            r.arrival = r.rid * gap
    return out


def eviction_trace(n=1024, span=700, base=0x20000):
    """Trace cố tình vượt dung lượng: quét `span` line (mặc định 700) hơn một vòng.

    Cache của mô hình và của RTL đều 128 set x 4 way = 512 line. Với 700 line làm
    việc, vòng thứ hai vừa gặp lại line còn sống (hit) vừa gặp lại line đã bị đẩy
    ra (miss nạp lại) -- cả hai nhánh của đường victim đều được chạm. Đây là trace
    duy nhất làm việc đó; bảy trace kia mỗi line chỉ hỏi một lần.
    """
    out = []
    for i in range(n):
        out.append(Req(i, base + (i % span) * 64))
    return out


CONFIGS = [
    Cfg("C0 blocking", pipelined=False),
    Cfg("C1 pipelined", mshr=1),
    Cfg("C2 +MSHR4", mshr=4),
    Cfg("C3 +merge", mshr=4, merge=True),
    Cfg("C4 +replay", mshr=4, merge=True, replay=True),
    Cfg("C5 +4banks", mshr=4, merge=True, replay=True, banks=4, store_buf=True),
]

# Critical-word-first chỉ đổi đường response của miss, không đổi số miss, số
# request bộ nhớ hay số chu kỳ, nên nó không thuộc bảng sáu cấu hình: so riêng
# C5 (bản đầy đủ) với C6 (C5 + CWF) trên cùng bảy trace.
C5 = CONFIGS[5]
C6 = Cfg("C6 +critical-word", mshr=4, merge=True, replay=True, banks=4,
         store_buf=True, cwf=True)
C7 = Cfg("C7 +early restart", mshr=4, merge=True, replay=True, banks=4,
         store_buf=True, cwf=True, early=True)
# Số word mỗi line ở hình học của mô hình (64 B / 4 B).
WORDS = 16

HEAD = ["trace", "cycles", "cyc/req", "svc", "resp", "no-mem-req%",
        "merges", "mshrfull", "stall", "retry", "bconf", "MLP"]


def row(name, res, n):
    return [name, res.cycles, f"{res.cyc_per_req(n):.2f}", f"{res.avg_svc():.1f}",
            f"{res.avg_lat():.1f}", f"{res.hit_rate(n):.1f}", res.merges,
            res.mshr_full, res.stall_cycles, res.retries, res.conflicts,
            f"{res.mlp:.2f}"]


def main():
    tr = traces()
    md = []
    hit_by_trace = {}
    for cfg in CONFIGS:
        print(f"\n=== {cfg.name} ===")
        print("".join(f"{h:>10}" for h in HEAD))
        md.append(f"\n### {cfg.name}\n")
        md.append("| " + " | ".join(HEAD) + " |")
        md.append("|" + "|".join(["---"] * len(HEAD)) + "|")
        for name, trace in tr.items():
            res = run(cfg, trace)
            n = len(trace)
            cells = row(name, res, n)
            print("".join(f"{str(c):>10}" for c in cells))
            md.append("| " + " | ".join(str(c) for c in cells) + " |")
            hit_by_trace.setdefault(name, []).append(res.hits)
        md.append(f"\n(MSHR={cfg.mshr}, merge={cfg.merge}, replay={cfg.replay}, "
                  f"banks={cfg.banks}, store_buf={cfg.store_buf})")

    # ---- sweep 0: critical-word-first (C5 vs C6) --------------------------
    print("\n=== sweep: critical-word-first, C5 vs C6 ===")
    md.append("\n### sweep: critical-word-first (C5 vs C6)\n")
    head0 = ["trace", "resp C5", "resp C6", "giam", "svc C5", "svc C6", "miss"]
    print("".join(f"{h:>12}" for h in head0))
    md.append("| " + " | ".join(head0) + " |")
    md.append("|" + "|".join(["---"] * len(head0)) + "|")
    for name, trace in tr.items():
        a = run(C5, trace)
        b = run(C6, trace)
        n = len(trace)
        cells = [f"`{name}`", f"{a.avg_lat():.1f}", f"{b.avg_lat():.1f}",
                 f"{a.avg_lat() - b.avg_lat():.1f}",
                 f"{a.avg_svc():.1f}", f"{b.avg_svc():.1f}", a.misses]
        print("".join(f"{str(c):>12}" for c in cells))
        md.append("| " + " | ".join(str(c) for c in cells) + " |")

    # ---- sweep 1: MSHR count on the saturation trace ----------------------
    print("\n=== sweep: MSHR entries, trace mshr-sat (256 independent misses) ===")
    md.append("\n### sweep: MSHR entries on `mshr-sat` (merge and replay on, four banks; distinct from the merge-off sweep in `results/sweep_mshr.json`)\n")
    head2 = ["MSHR", "cycles", "cyc/req", "avg lat", "MLP", "mshrfull"]
    print("".join(f"{h:>10}" for h in head2))
    md.append("| " + " | ".join(head2) + " |")
    md.append("|" + "|".join(["---"] * len(head2)) + "|")
    for m in (1, 2, 4, 8, 16, 32):
        cfg = Cfg(f"mshr{m}", mshr=m, merge=True, replay=True, banks=4)
        res = run(cfg, tr["mshr-sat"])
        n = len(tr["mshr-sat"])
        cells = [m, res.cycles, f"{res.cyc_per_req(n):.2f}", f"{res.avg_lat():.1f}",
                 f"{res.mlp:.2f}", res.mshr_full]
        print("".join(f"{str(c):>10}" for c in cells))
        md.append("| " + " | ".join(str(c) for c in cells) + " |")

    # ---- sweep: early restart (C6 vs C7) ---------------------------------
    print("\n=== sweep: early restart, C6 vs C7 ===")
    md.append("\n### sweep: early restart (C6 vs C7)\n")
    head0b = ["trace", "resp C6", "resp C7", "giam %", "svc C6", "svc C7", "cycles C7"]
    md.append("| " + " | ".join(head0b) + " |")
    md.append("|" + "|".join(["---"] * len(head0b)) + "|")
    print("".join(f"{h:>12}" for h in head0b))
    for name, trace in tr.items():
        a = run(C6, trace)
        b = run(C7, trace)
        pct = 100.0 * (a.avg_lat() - b.avg_lat()) / max(1e-9, a.avg_lat())
        cells = [f"`{name}`", f"{a.avg_lat():.1f}", f"{b.avg_lat():.1f}", f"{pct:.0f}",
                 f"{a.avg_svc():.1f}", f"{b.avg_svc():.1f}", b.cycles]
        print("".join(f"{str(c):>12}" for c in cells))
        md.append("| " + " | ".join(str(c) for c in cells) + " |")

    # ---- sweep 2: banks on sequential and same-bank traces ---------------
    print("\n=== sweep: banks, traces sequential and same-bank ===")
    md.append("\n### sweep: number of banks on `sequential` and `same-bank`\n")
    head3 = ["banks", "cycles", "cyc/req", "avg lat", "bconf", "MLP"]
    print("".join(f"{h:>10}" for h in head3))
    for trace_name in ("sequential", "same-bank"):
        print(f"\n-- trace {trace_name} --")
        md.append(f"\n`{trace_name}`\n")
        md.append("| banks | cycles | cyc/req | avg lat | bconf | MLP |")
        md.append("|---|---|---|---|---|---|")
        for b in (1, 2, 4, 8):
            cfg = Cfg(f"banks{b}", mshr=4, merge=True, replay=True, banks=b)
            res = run(cfg, tr[trace_name])
            n = len(tr[trace_name])
            cells = [b, res.cycles, f"{res.cyc_per_req(n):.2f}", f"{res.avg_lat():.1f}",
                     res.conflicts, f"{res.mlp:.2f}"]
            print("".join(f"{str(c):>10}" for c in cells))
            md.append("| " + " | ".join(str(c) for c in cells) + " |")

    with open("results.md", "w", encoding="utf-8") as f:
        f.write("\n".join(md))
    print("\nwrote results.md")


if __name__ == "__main__":
    main()
