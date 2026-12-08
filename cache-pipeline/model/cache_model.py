#!/usr/bin/env python3
"""Request-level timing model for the pipelined cache.

Every number written to ``results/model/model.json`` and
``results/model/results.md`` is produced by simulating the request streams
below. No value is copied from the report; the report tables are only compared
against by the operator.

Timing model, one cycle grid, requests released one per cycle (``a_i = i``):

* ``a_i`` is the cycle the sender releases request ``i``.
* ``b_i`` is the cycle the cache accepts it (``cpu_req_valid && cpu_req_ready``).
* ``c_i`` is the cycle the response is consumed.
* ``W = b - a``, ``L_service = c - b``, ``L_response = c - a``, so
  ``L_response = W + L_service`` holds by construction.

A hit answers ``stages`` cycles after acceptance (3 for the pipelined
configurations, 1 for the blocking one). A miss reserves a way and an MSHR
entry at acceptance, issues a line fill ``stages`` cycles later, and the memory
port delivers one word per cycle; the next burst starts only after the previous
burst's last beat, so the port carries one word per cycle and a burst costs
``MISS_LATENCY + LINE_WORDS`` cycles of latency plus ``LINE_WORDS`` of
bandwidth. Words become valid as they land, so a lookup to a word that already
landed hits while the rest of the line is still filling.

Configurations follow the report's C0..C7 ladder. Replay lets a request that
cannot proceed leave the accept port and be retried, so later requests can be
accepted first. The store buffer answers a store in one cycle and forwards to
later loads. Critical-word-first reorders the burst so the requesting word
lands first. Early restart consumes a word on the cycle it lands instead of one
cycle later.
"""

from __future__ import annotations

import json
import os
import random
from dataclasses import dataclass, replace
from typing import Dict, List, Tuple

WORD_BYTES = 4
LINE_WORDS = 16
LINE_BYTES = WORD_BYTES * LINE_WORDS
SETS = 128
WAYS = 4
CACHE_BYTES = SETS * WAYS * LINE_BYTES
MISS_LATENCY = 20
SEED = 2506
TRACE_REQUESTS = 256
REUSE_REQUESTS = 1024
REUSE_LINES = 700
STORE_BUFFER_ENTRIES = 4
BASE = 0x1000
MAX_CYCLES = 4_000_000
SUMMARY_CONFIG = 'C5'

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
RESULTS_DIR = os.path.join(ROOT, 'results', 'model')
TRACES_DIR = os.path.join(ROOT, 'traces')
MODEL_JSON = os.path.join(RESULTS_DIR, 'model.json')
RESULTS_MD = os.path.join(RESULTS_DIR, 'results.md')


# --------------------------------------------------------------------------
# traces
# --------------------------------------------------------------------------

def _reads(addrs: List[int]) -> List[Tuple[int, int, int, int]]:
    return [(addr, 0, 0, 0) for addr in addrs]


def trace_hot_word():
    return _reads([BASE] * TRACE_REQUESTS)


def trace_sequential():
    return _reads([BASE + WORD_BYTES * i for i in range(TRACE_REQUESTS)])


def trace_random():
    rng = random.Random(SEED)
    return _reads([WORD_BYTES * rng.randrange(0, 1 << 16) for _ in range(TRACE_REQUESTS)])


def trace_line_burst():
    addrs = []
    for line in range(TRACE_REQUESTS // 4):
        for offset in range(4):
            addrs.append(BASE + WORD_BYTES * (line * LINE_WORDS + offset))
    return _reads(addrs)


def trace_same_bank():
    return _reads([BASE + 256 * i for i in range(TRACE_REQUESTS)])


def trace_store_load():
    out = []
    for _ in range(TRACE_REQUESTS // 2):
        out.append((BASE, 1, 0xDEADBEEF, 0xF))
        out.append((BASE, 0, 0, 0))
    return out


def trace_mshr_sat():
    return _reads([BASE + LINE_BYTES * i for i in range(TRACE_REQUESTS)])


def trace_reuse():
    rng = random.Random(SEED)
    order = list(range(REUSE_LINES))
    rng.shuffle(order)
    lines = order + [rng.randrange(REUSE_LINES) for _ in range(REUSE_REQUESTS - REUSE_LINES)]
    return _reads([BASE + LINE_BYTES * line for line in lines])


TRACE_GENERATORS = (
    ('hot-word', trace_hot_word),
    ('sequential', trace_sequential),
    ('random', trace_random),
    ('line-burst', trace_line_burst),
    ('same-bank', trace_same_bank),
    ('store-load', trace_store_load),
    ('mshr-sat', trace_mshr_sat),
    ('reuse', trace_reuse),
)


def traces() -> Dict[str, List[Tuple[int, int, int, int]]]:
    """The eight request streams, in contract order."""
    return {name: gen() for name, gen in TRACE_GENERATORS}


# --------------------------------------------------------------------------
# configurations
# --------------------------------------------------------------------------

@dataclass(frozen=True)
class Config:
    name: str
    pipelined: bool
    mshrs: int
    merge: bool
    replay: bool
    banks: int
    store_buffer: bool
    cwf: bool
    early: bool

    @property
    def stages(self) -> int:
        return 3 if self.pipelined else 1


CONFIGS = {
    'C0': Config('C0', False, 1, False, False, 1, False, False, False),
    'C1': Config('C1', True, 1, False, False, 1, False, False, False),
    'C2': Config('C2', True, 4, False, False, 1, False, False, False),
    'C3': Config('C3', True, 4, True, False, 1, False, False, False),
    'C4': Config('C4', True, 4, True, True, 1, False, False, False),
    'C5': Config('C5', True, 4, True, True, 4, True, False, False),
    'C6': Config('C6', True, 4, True, True, 4, True, True, False),
    'C7': Config('C7', True, 4, True, True, 4, True, True, True),
}
CONFIG_NAMES = list(CONFIGS)


# --------------------------------------------------------------------------
# simulator
# --------------------------------------------------------------------------

@dataclass
class SimResult:
    requests: int
    cycles: int
    hits: int
    misses: int
    merges: int
    retries: int
    bank_conflicts: int
    memory_requests: int
    stall_cycles: int
    mlp: float
    mean_wait: float
    mean_service: float
    mean_response: float
    full_hits: int
    records: List[Tuple[int, int, int]]

    def stats(self) -> dict:
        return {
            'requests': self.requests,
            'responses': self.requests,
            'cycles': self.cycles,
            'cycles_per_request': round(self.cycles / self.requests, 4),
            'hits': self.hits,
            'misses': self.misses,
            'merges': self.merges,
            'retries': self.retries,
            'bank_conflicts': self.bank_conflicts,
            'memory_requests': self.memory_requests,
            'stall_cycles': self.stall_cycles,
            'mlp': round(self.mlp, 4),
            'mean_wait': round(self.mean_wait, 4),
            'mean_service': round(self.mean_service, 4),
            'mean_response': round(self.mean_response, 4),
        }


class Simulator:
    def __init__(self, cfg: Config, reqs):
        self.cfg = cfg
        self.reqs = list(reqs)
        self.n = len(self.reqs)
        self.stages = cfg.stages
        self.ways = [[None] * WAYS for _ in range(SETS)]
        self.age = [[0] * WAYS for _ in range(SETS)]
        self.lru_clock = 0
        self.mshr = {}
        self.next_burst_start = 0
        self.pending = []
        self.attempts = [0] * self.n
        self.a = list(range(self.n))
        self.b = [-1] * self.n
        self.c = [-1] * self.n
        self.hits = 0
        self.misses = 0
        self.merges = 0
        self.bank_conflicts = 0
        self.memory_requests = 0
        self.stall_cycles = 0
        self.full_hits = set()
        self.store_buffer = []
        self.bank_lookup = set()
        self.refill_banks = set()
        self.occupancy = 0
        self.serial_until = 0
        self.elapsed = 0

    # -- helpers ---------------------------------------------------------
    def _entry_for(self, seti, line):
        for way in range(WAYS):
            entry = self.ways[seti][way]
            if entry is not None and entry['line'] == line:
                return way, entry
        return -1, None

    def _touch(self, seti, way):
        self.lru_clock += 1
        self.age[seti][way] = self.lru_clock

    def _victim_way(self, seti):
        best = -1
        best_age = None
        for way in range(WAYS):
            entry = self.ways[seti][way]
            if entry is not None and entry['filling']:
                continue
            age = self.age[seti][way]
            if best_age is None or age < best_age:
                best_age = age
                best = way
        return best

    def _reserve(self, seti, line):
        way = self._victim_way(seti)
        if way < 0:
            return None
        entry = {'line': line, 'words': 0, 'filling': True}
        self.ways[seti][way] = entry
        self._touch(seti, way)
        return entry

    def _issue_fill(self, t, entry, offset, idx):
        issue = t + self.stages
        start = max(issue + MISS_LATENCY, self.next_burst_start)
        self.next_burst_start = start + LINE_WORDS
        if self.cfg.cwf:
            order = [offset] + [o for o in range(LINE_WORDS) if o != offset]
        else:
            order = list(range(LINE_WORDS))
        entry_beats = [(start + k, off) for k, off in enumerate(order)]
        self.mshr[entry['line']] = {
            'idx': idx,
            'offset': offset,
            'beats': entry_beats,
            'pos': 0,
            'release': start + LINE_WORDS - 1,
            'waiters': [],
            'victim': entry,
        }
        self.memory_requests += 1
        return start

    # -- one cycle -------------------------------------------------------
    def _step(self, t):
        cfg = self.cfg
        self.bank_lookup = set()
        self.refill_banks = set()

        for line, entry in list(self.mshr.items()):
            beats = entry['beats']
            victim = entry['victim']
            while entry['pos'] < len(beats) and beats[entry['pos']][0] == t:
                offset = beats[entry['pos']][1]
                entry['pos'] += 1
                self.refill_banks.add(line % cfg.banks)
                victim['words'] |= 1 << offset
                if cfg.early:
                    for waiter in [w for w in entry['waiters'] if w[1] == offset]:
                        self.c[waiter[0]] = t
                        entry['waiters'].remove(waiter)
                if entry['idx'] >= 0 and offset == entry['offset'] and self.c[entry['idx']] < 0:
                    if cfg.cwf or cfg.early:
                        self.c[entry['idx']] = t + (0 if cfg.early else 1)

        for line, entry in list(self.mshr.items()):
            if entry['release'] != t:
                continue
            if entry['idx'] >= 0 and self.c[entry['idx']] < 0:
                self.c[entry['idx']] = t + 1
            for waiter in entry['waiters']:
                self.c[waiter[0]] = t + 1
            entry['waiters'] = []
            entry['victim']['filling'] = False
            del self.mshr[line]

        if t < self.n:
            self.pending.append(t)

        accepted = False
        if self.pending:
            if cfg.replay:
                for idx in list(self.pending):
                    if self._try_accept(idx, t):
                        accepted = True
                        break
            else:
                accepted = self._try_accept(self.pending[0], t)
        if self.pending and not accepted:
            self.stall_cycles += 1

        self._drain_store_buffer(t)
        self.occupancy += len(self.mshr)

    def _try_accept(self, idx, t):
        cfg = self.cfg
        self.attempts[idx] += 1
        addr, we, _wdata, _wmask = self.reqs[idx]
        line = addr // LINE_BYTES
        offset = (addr // WORD_BYTES) % LINE_WORDS
        bank = line % cfg.banks

        if not cfg.pipelined and t < self.serial_until:
            return False

        if cfg.store_buffer and not we:
            for entry in self.store_buffer:
                if entry['line'] == line and entry['off'] == offset:
                    self.b[idx] = t
                    self.c[idx] = t + self.stages
                    self.hits += 1
                    self.pending.remove(idx)
                    return True

        if bank in self.refill_banks or bank in self.bank_lookup:
            self.bank_conflicts += 1
            return False

        seti = line % SETS
        way, entry = self._entry_for(seti, line)
        if entry is not None and (entry['words'] >> offset) & 1:
            self.b[idx] = t
            self.c[idx] = t + self.stages
            self.hits += 1
            self.bank_lookup.add(bank)
            self._touch(seti, way)
            self.pending.remove(idx)
            if not cfg.pipelined:
                self.serial_until = max(self.serial_until, self.c[idx])
            return True

        if line in self.mshr:
            if not cfg.merge:
                return False
            self.b[idx] = t
            self.merges += 1
            self.mshr[line]['waiters'].append((idx, offset))
            self.bank_lookup.add(bank)
            self.pending.remove(idx)
            return True

        if we and cfg.store_buffer:
            if len(self.store_buffer) >= STORE_BUFFER_ENTRIES:
                return False
            self.b[idx] = t
            self.c[idx] = t + 1
            self.hits += 1
            self.store_buffer.append({'line': line, 'off': offset})
            self.pending.remove(idx)
            return True

        if len(self.mshr) >= cfg.mshrs:
            self.full_hits.add(idx)
            return False
        victim = self._reserve(seti, line)
        if victim is None:
            return False
        start = self._issue_fill(t, victim, offset, idx)
        self.b[idx] = t
        self.misses += 1
        if cfg.cwf or cfg.early:
            self.c[idx] = start + (0 if cfg.early else 1)
        else:
            self.c[idx] = start + LINE_WORDS - 1 + 1
        self.bank_lookup.add(bank)
        self.pending.remove(idx)
        if not cfg.pipelined:
            self.serial_until = max(self.serial_until, self.c[idx])
        return True

    def _drain_store_buffer(self, t):
        if not self.store_buffer:
            return
        entry = self.store_buffer[0]
        line = entry['line']
        bank = line % self.cfg.banks
        if bank in self.refill_banks or bank in self.bank_lookup:
            return
        seti = line % SETS
        _way, target = self._entry_for(seti, line)
        if target is None:
            if len(self.mshr) >= self.cfg.mshrs:
                return
            target = self._reserve(seti, line)
            if target is None:
                return
            self._issue_fill(t, target, 0, -1)
        target['words'] |= 1 << entry['off']
        self.bank_lookup.add(bank)
        self.store_buffer.pop(0)

    # -- run -------------------------------------------------------------
    def run(self) -> SimResult:
        t = 0
        while True:
            self._step(t)
            t += 1
            if all(done >= 0 for done in self.c):
                break
            if t > MAX_CYCLES:
                raise RuntimeError('model did not converge')
        self.elapsed = t
        cycles = max(self.c)
        wait = [self.b[i] - self.a[i] for i in range(self.n)]
        service = [self.c[i] - self.b[i] for i in range(self.n)]
        response = [self.c[i] - self.a[i] for i in range(self.n)]
        if self.hits + self.misses + self.merges != self.n:
            raise RuntimeError('request accounting broke: {0} != {1}'.format(
                self.hits + self.misses + self.merges, self.n))
        for i in range(self.n):
            if not (self.a[i] <= self.b[i] <= self.c[i]):
                raise RuntimeError('timestamp order broke on request {0}'.format(i))
            if response[i] != wait[i] + service[i]:
                raise RuntimeError('identity broke on request {0}'.format(i))
        return SimResult(
            requests=self.n,
            cycles=cycles,
            hits=self.hits,
            misses=self.misses,
            merges=self.merges,
            retries=sum(self.attempts) - self.n,
            bank_conflicts=self.bank_conflicts,
            memory_requests=self.memory_requests,
            stall_cycles=self.stall_cycles,
            mlp=self.occupancy / self.elapsed if self.elapsed else 0.0,
            mean_wait=sum(wait) / self.n,
            mean_service=sum(service) / self.n,
            mean_response=sum(response) / self.n,
            full_hits=len(self.full_hits),
            records=[(self.a[i], self.b[i], self.c[i]) for i in range(self.n)],
        )


def simulate(reqs, cfg: Config) -> SimResult:
    return Simulator(cfg, reqs).run()


# --------------------------------------------------------------------------
# sweeps
# --------------------------------------------------------------------------

MSHR_POINTS = (1, 2, 4, 8, 16, 32)
BANK_POINTS = (1, 2, 4, 8)
BANK_TRACES = ('sequential', 'same-bank')


def run_sweeps(streams):
    base = CONFIGS[SUMMARY_CONFIG]
    mshr = []
    for count in MSHR_POINTS:
        result = simulate(streams['mshr-sat'], replace(base, name='C5-mshr{0}'.format(count), mshrs=count))
        mshr.append({
            'mshr': count,
            'cycles': result.cycles,
            'cycles_per_request': round(result.cycles / result.requests, 4),
            'mlp': round(result.mlp, 4),
            'full_hits': result.full_hits,
        })
    banks = []
    for name in BANK_TRACES:
        for count in BANK_POINTS:
            result = simulate(streams[name], replace(base, name='C5-banks{0}'.format(count), banks=count))
            banks.append({
                'trace': name,
                'banks': count,
                'cycles': result.cycles,
                'mean_response': round(result.mean_response, 4),
                'conflicts': result.bank_conflicts,
            })
    return {'mshr': mshr, 'banks': banks}


# --------------------------------------------------------------------------
# artifact
# --------------------------------------------------------------------------

def geometry() -> dict:
    return {
        'sets': SETS,
        'ways': WAYS,
        'line_words': LINE_WORDS,
        'mshrs': CONFIGS['C5'].mshrs,
        'banks': CONFIGS['C5'].banks,
        'line_bytes': LINE_BYTES,
        'bytes': CACHE_BYTES,
    }


def build_artifact():
    streams = traces()
    data = {
        'geometry': geometry(),
        'seed': SEED,
        'miss_latency': MISS_LATENCY,
        'request_clock': 'a_i = i, one request per cycle',
        'summary_config': SUMMARY_CONFIG,
        'traces': {},
        'sweeps': run_sweeps(streams),
    }
    for name, reqs in streams.items():
        per_config = {}
        results = {}
        for config_name in CONFIG_NAMES:
            result = simulate(reqs, CONFIGS[config_name])
            results[config_name] = result
            per_config[config_name] = result.stats()
        entry = results[SUMMARY_CONFIG].stats()
        entry['duplicates'] = 0
        entry['lost'] = 0
        entry['configs'] = per_config
        data['traces'][name] = entry
    return data


def render_markdown(data) -> str:
    lines = []
    add = lines.append
    add('# Model results')
    add('')
    add('Every number below is produced by `model/cache_model.py`, which simulates the')
    add('request streams in `model/export_trace.py` writes to `traces/`. Nothing is copied')
    add('from the report; the report tables are only a comparison target.')
    add('')
    add('## Geometry and timing parameters')
    add('')
    add('| parameter | value |')
    add('| --- | --- |')
    geo = data['geometry']
    add('| data bytes | {0} |'.format(geo['bytes']))
    add('| sets x ways | {0} x {1} |'.format(geo['sets'], geo['ways']))
    add('| line | {0} bytes, {1} words |'.format(geo['line_bytes'], geo['line_words']))
    add('| miss latency | {0} cycles |'.format(data['miss_latency']))
    add('| memory port | one 32-bit word per cycle |')
    add('| seed | {0} |'.format(data['seed']))
    add('| request clock | {0} |'.format(data['request_clock']))
    add('')
    add('## Configuration ladder')
    add('')
    add('| config | pipeline | MSHRs | merge | replay | banks | store buffer | critical word first | early restart |')
    add('| --- | --- | --- | --- | --- | --- | --- | --- | --- |')
    for name in CONFIG_NAMES:
        cfg = CONFIGS[name]
        add('| {0} | {1} | {2} | {3} | {4} | {5} | {6} | {7} | {8} |'.format(
            name, '3 stage' if cfg.pipelined else 'blocking', cfg.mshrs,
            'yes' if cfg.merge else 'no', 'yes' if cfg.replay else 'no', cfg.banks,
            'yes' if cfg.store_buffer else 'no', 'yes' if cfg.cwf else 'no',
            'yes' if cfg.early else 'no'))
    add('')
    add('## Cycles per request, every trace and configuration')
    add('')
    add('| trace | ' + ' | '.join(CONFIG_NAMES) + ' |')
    add('| --- |' + ' --- |' * len(CONFIG_NAMES))
    for name, entry in data['traces'].items():
        cells = ['{0:.3f}'.format(entry['configs'][c]['cycles_per_request']) for c in CONFIG_NAMES]
        add('| {0} | {1} |'.format(name, ' | '.join(cells)))
    add('')
    add('## Mean response time, every trace and configuration')
    add('')
    add('| trace | ' + ' | '.join(CONFIG_NAMES) + ' |')
    add('| --- |' + ' --- |' * len(CONFIG_NAMES))
    for name, entry in data['traces'].items():
        cells = ['{0:.3f}'.format(entry['configs'][c]['mean_response']) for c in CONFIG_NAMES]
        add('| {0} | {1} |'.format(name, ' | '.join(cells)))
    add('')
    add('## Request accounting, every trace and configuration (hits / misses / merges)')
    add('')
    add('| trace | ' + ' | '.join(CONFIG_NAMES) + ' |')
    add('| --- |' + ' --- |' * len(CONFIG_NAMES))
    for name, entry in data['traces'].items():
        cells = ['{0}/{1}/{2}'.format(entry['configs'][c]['hits'], entry['configs'][c]['misses'],
                                      entry['configs'][c]['merges']) for c in CONFIG_NAMES]
        add('| {0} | {1} |'.format(name, ' | '.join(cells)))
    add('')
    add('## Trace summary at {0}'.format(data['summary_config']))
    add('')
    add('| trace | requests | cycles | cyc/req | hits | misses | merges | retries | bank conflicts | memory requests | stall cycles | MLP | mean W | mean service | mean response |')
    add('| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |')
    for name, entry in data['traces'].items():
        add('| {0} | {1} | {2} | {3:.3f} | {4} | {5} | {6} | {7} | {8} | {9} | {10} | {11:.3f} | {12:.3f} | {13:.3f} | {14:.3f} |'.format(
            name, entry['requests'], entry['cycles'], entry['cycles_per_request'],
            entry['hits'], entry['misses'], entry['merges'], entry['retries'],
            entry['bank_conflicts'], entry['memory_requests'], entry['stall_cycles'],
            entry['mlp'], entry['mean_wait'], entry['mean_service'], entry['mean_response']))
    add('')
    add('## MSHR sweep on mshr-sat, base {0}'.format(data['summary_config']))
    add('')
    add('| MSHR | cycles | cyc/req | MLP | requests that met a full MSHR |')
    add('| --- | --- | --- | --- | --- |')
    for row in data['sweeps']['mshr']:
        add('| {0} | {1} | {2:.3f} | {3:.3f} | {4} |'.format(
            row['mshr'], row['cycles'], row['cycles_per_request'], row['mlp'], row['full_hits']))
    add('')
    add('## Bank sweep, base {0}'.format(data['summary_config']))
    add('')
    add('| trace | banks | cycles | mean response | bank conflicts |')
    add('| --- | --- | --- | --- | --- |')
    for row in data['sweeps']['banks']:
        add('| {0} | {1} | {2} | {3:.3f} | {4} |'.format(
            row['trace'], row['banks'], row['cycles'], row['mean_response'], row['conflicts']))
    add('')
    add('## How the numbers are produced')
    add('')
    add('* A request is accepted at most one per cycle; a miss reserves a way and an MSHR')
    add('  entry at acceptance and issues its fill `stages` cycles later.')
    add('* The memory port carries one word per cycle. Bursts do not overlap, so a fill')
    add('  costs `miss latency + line words` cycles of latency and `line words` cycles of')
    add('  bandwidth. This sets a floor of about {0:.1f} cycles per all-miss request.'.format(
        float(LINE_WORDS)))
    add('* A word that has landed is readable, so a lookup to it hits while the rest of the')
    add('  line is still filling. C6 reorders the burst so the requesting word lands first;')
    add('  C7 consumes each word on the cycle it lands.')
    add('* Without a store buffer a store is a write-allocate miss. With one (C5 and later)')
    add('  a store answers in one cycle and forwards to later loads.')
    add('* `mean W` is the mean of `b_i - a_i`, `mean service` the mean of `c_i - b_i`,')
    add('  `mean response` the mean of `c_i - a_i`; the identity holds per request.')
    add('* MLP is the mean number of occupied MSHR entries over the simulated window.')
    add('')
    return '\n'.join(lines)


def write_artifacts(data=None):
    if data is None:
        data = build_artifact()
    os.makedirs(RESULTS_DIR, exist_ok=True)
    text = json.dumps(data, indent=2) + '\n'
    with open(MODEL_JSON, 'w', encoding='utf-8', newline='\n') as handle:
        handle.write(text)
    with open(RESULTS_MD, 'w', encoding='utf-8', newline='\n') as handle:
        handle.write(render_markdown(data))
    return data


def main():
    data = write_artifacts()
    for name, entry in data['traces'].items():
        print('{0}: {1} requests, {2} cycles at {3}, {4:.3f} cycles/request'.format(
            name, entry['requests'], entry['cycles'], SUMMARY_CONFIG, entry['cycles_per_request']))
    print('wrote ' + os.path.relpath(MODEL_JSON, ROOT))
    print('wrote ' + os.path.relpath(RESULTS_MD, ROOT))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
