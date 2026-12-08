#!/usr/bin/env python3
"""Read-only number checker for the cache-pipeline package.

Inputs are artifacts only: ``results/model/model.json`` and every
``results/rtl/*.csv``. Nothing here re-runs the model or the RTL.

What it does:

* refuses stale results, by comparing the newest source file under
  ``model/``, ``rtl/``, ``demo/`` and ``tests/`` against the oldest file under
  ``results/``;
* recomputes every derived number instead of trusting it: speedup as
  ``before/after``, percent change as ``(before-after)/before*100``, cycles per
  request as ``cycles/requests``;
* checks the identities that must hold: ``L_response == W + L_service``,
  responses equal requests, 256 responses per main trace, zero duplicate and
  zero lost responses, one memory request for hot-word.

Exit codes: 0 every check ran and passed, 1 a check failed, 3 an input artifact
is missing, which blocks the stage rather than passing it.

``--self-test`` builds throwaway packages in the system temp directory, outside any git
checkout, and proves the checker rejects a stale artifact, rejects a broken identity,
rejects an RTL row whose responses do not match its requests, and still accepts a clean
set. It needs no real model output.
"""

import argparse
import csv
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

MAIN_TRACE_REQUESTS = 256

# Compared values may be rounded when they are printed, so a relative slack of
# 5e-4 is allowed. Real mistakes, such as a missing term or a swapped ratio,
# are orders of magnitude larger than that.
REL_TOL = 5e-4

# Artifacts that the staleness gate ignores. results/yosys.log belongs to the
# `yosys` target, which rewrites it on every run, and `all` does not run that
# target, so counting it here would fail `all` for a reason it cannot fix.
STALENESS_IGNORED = ('yosys.log',)

SOURCE_GLOBS = ('model/*.py', 'rtl/*.sv', 'demo/**/*', 'tests/**/*')

CHECK_NAMES = (
    'model-schema',
    'model-traces',
    'rtl-csv',
    'staleness',
    'cycles-per-request',
    'speedup',
    'percent-change',
    'response-identity',
    'responses-equal-requests',
    'main-trace-256',
    'duplicate-zero',
    'lost-zero',
    'hot-word-memory-requests',
)

KEY_ALIASES = {
    'requests': ('requests', 'request', 'req', 'n_requests', 'requests_total', 'req_count'),
    'responses': ('responses', 'response', 'rsp', 'rsps', 'n_responses', 'responses_total', 'rsp_count'),
    'memory_requests': ('memory_requests', 'mem_requests', 'mem_req', 'memory_request', 'mem_reqs',
                        'n_mem_requests', 'memory_requests_total'),
    'mem_reads': ('mem_reads', 'memory_reads', 'mem_read'),
    'mem_writes': ('mem_writes', 'memory_writes', 'mem_write'),
    'duplicate': ('duplicate', 'duplicates', 'dup', 'dups', 'duplicate_responses', 'dup_count'),
    'lost': ('lost', 'lost_responses', 'missing', 'missing_responses', 'lost_count'),
    'cycles': ('cycles', 'total_cycles', 'n_cycles', 'cycle_count'),
    'cycles_per_request': ('cycles_per_request', 'cycles_request', 'cycles_per_req', 'cycle_per_request', 'cpr'),
    'hits': ('hits', 'hit'),
    'misses': ('misses', 'miss'),
    'mean_wait': ('mean_wait', 'wait', 'w', 'l_wait', 'latency_wait', 'avg_wait'),
    'mean_service': ('mean_service', 'service', 'l_service', 'latency_service', 'avg_service'),
    'mean_response': ('mean_response', 'l_response', 'latency_response', 'avg_response', 'response_latency'),
    'before': ('before', 'base_cycles', 'before_cycles'),
    'after': ('after', 'new_cycles', 'after_cycles'),
    'speedup': ('speedup', 'speed_up', 'speedup_x'),
    'percent_change': ('percent_change', 'pct_change', 'percent', 'pct', 'change_pct', 'delta_pct'),
}

ALIAS_TO_CANON = {}
for _canon, _aliases in KEY_ALIASES.items():
    for _alias in _aliases:
        ALIAS_TO_CANON[_alias] = _canon


class Blocked(Exception):
    """An input artifact is missing, so the stage cannot run."""


class CheckFailure(Exception):
    """A required key or column is missing, or an artifact cannot be parsed."""


def norm(text):
    """Lowercase a key and collapse every run of non-alphanumerics to one _."""
    chars = []
    for char in str(text).strip().lower():
        chars.append(char if (char.isalnum() or char == '_') else '_')
    collapsed = '_'.join(part for part in ''.join(chars).split('_') if part)
    return collapsed


def canon_keys(header):
    """Map canonical names to the raw column or key names that carry them."""
    found = {}
    for raw in header:
        canonical = ALIAS_TO_CANON.get(norm(raw))
        if canonical and canonical not in found:
            found[canonical] = raw
    return found


def canon(values):
    """Map a raw key -> value mapping onto canonical names."""
    found = {}
    for raw in values:
        canonical = ALIAS_TO_CANON.get(norm(raw))
        if canonical and canonical not in found:
            found[canonical] = values[raw]
    return found


def number(value):
    """Return a float for a numeric artifact value, or None."""
    if isinstance(value, bool) or value is None:
        return None
    if isinstance(value, (int, float)):
        return float(value)
    if isinstance(value, str):
        text = value.strip().replace('_', '')
        if not text:
            return None
        try:
            return float(text)
        except ValueError:
            return None
    return None


def close(left, right):
    scale = max(1.0, abs(left), abs(right))
    return abs(left - right) <= REL_TOL * scale


def rel_path(root, path):
    try:
        return Path(path).resolve().relative_to(Path(root).resolve()).as_posix()
    except (ValueError, OSError):
        return Path(path).as_posix()


def source_files(root):
    found = []
    for pattern in SOURCE_GLOBS:
        for path in Path(root).glob(pattern):
            if path.is_file():
                found.append(path)
    return found


def artifact_files(results):
    results = Path(results)
    if not results.is_dir():
        return []
    return [path for path in results.rglob('*')
            if path.is_file() and path.name not in STALENESS_IGNORED]


class Report:
    def __init__(self):
        self.lines = []
        self.ok = 0
        self.failed = 0

    def emit(self, text):
        self.lines.append(text)
        print(text, flush=True)

    def passed(self, name, detail=''):
        self.ok += 1
        suffix = ' ({0})'.format(detail) if detail else ''
        self.emit('CHECK {0} ok{1}'.format(name, suffix))

    def failed_check(self, name, message):
        self.failed += 1
        self.emit('FAIL {0}: {1}'.format(name, message))


def verdict(report, name, recomputed, compared, problems, detail=''):
    if problems:
        more = '' if len(problems) == 1 else ' (+{0} more)'.format(len(problems) - 1)
        report.failed_check(name, problems[0] + more)
        return
    text = '{0} recomputed'.format(recomputed)
    if compared:
        text += ', {0} compared with the reported value'.format(compared)
    if detail:
        text += ', ' + detail
    report.passed(name, text)


def load_json(root, path):
    path = Path(path)
    if not path.is_file():
        raise Blocked('missing ' + rel_path(root, path))
    try:
        data = json.loads(path.read_text(encoding='utf-8'))
    except (json.JSONDecodeError, OSError, UnicodeDecodeError) as exc:
        raise CheckFailure('{0}: unreadable JSON ({1})'.format(rel_path(root, path), exc))
    if not isinstance(data, dict):
        raise CheckFailure('{0}: top level must be a JSON object'.format(rel_path(root, path)))
    return data


def load_csv(root, path):
    path = Path(path)
    text = path.read_text(encoding='utf-8-sig', errors='replace')
    lines = [line for line in text.splitlines() if line.strip() and not line.lstrip().startswith('#')]
    if not lines:
        raise CheckFailure('{0}: no data lines'.format(rel_path(root, path)))
    header = next(csv.reader([lines[0]]))
    known = canon_keys(header)
    # A trace CSV may report reads and writes separately; their sum is the number of
    # memory transactions, which is what the hot-word invariant is stated against.
    derive_mem = ('memory_requests' not in known and 'mem_reads' in known
                  and 'mem_writes' in known)
    for needed in ('requests', 'responses', 'duplicate', 'lost'):
        if needed not in known:
            raise CheckFailure('{0}: missing column {1} (header: {2})'.format(
                rel_path(root, path), needed, ', '.join(header)))
    if not derive_mem and 'memory_requests' not in known:
        raise CheckFailure('{0}: missing column memory_requests (header: {1})'.format(
            rel_path(root, path), ', '.join(header)))
    label_column = None
    for raw in header:
        if norm(raw) in ('trace', 'name', 'case', 'test'):
            label_column = raw
            break
    entries = []
    for row in csv.reader(lines[1:]):
        if not row or not any(cell.strip() for cell in row):
            continue
        record = {header[index]: row[index] for index in range(min(len(header), len(row)))}
        label = rel_path(root, path)
        if label_column and record.get(label_column, '').strip():
            label = '{0}:{1}'.format(label, record[label_column].strip())
        values = canon(record)
        if derive_mem:
            reads = number(values.get('mem_reads')) or 0
            writes = number(values.get('mem_writes')) or 0
            values['memory_requests'] = reads + writes
        # A blank or non-numeric cell would otherwise slip past the per-trace
        # checks by reading as None, so the row is refused here instead.
        blank = [key for key in ('requests', 'responses', 'memory_requests', 'duplicate', 'lost')
                 if number(values.get(key)) is None]
        if blank:
            raise CheckFailure('{0}: {1} is missing or not a number'.format(label, ', '.join(blank)))
        entries.append((label, values))
    if not entries:
        raise CheckFailure('{0}: no data rows'.format(rel_path(root, path)))
    return entries


def walk_objects(node, label='model.json'):
    """Yield (label, object) for every dict under node, including node."""
    stack = [(label, node)]
    while stack:
        current_label, current = stack.pop()
        if isinstance(current, dict):
            yield current_label, current
            for key, value in current.items():
                stack.append(('{0}.{1}'.format(current_label, key), value))
        elif isinstance(current, list):
            for index, value in enumerate(current):
                stack.append(('{0}[{1}]'.format(current_label, index), value))


def git_changed_paths(root):
    """Paths with uncommitted changes relative to HEAD, or None when git cannot answer.

    File times only order work inside one checkout. In a fresh clone every file gets the
    checkout time, so a committed artifact can look older than a committed source that
    was written after it. The commit, not mtime, is the guarantee there.
    """
    try:
        inside = subprocess.run(['git', '-C', str(root), 'rev-parse', '--is-inside-work-tree'],
                                capture_output=True, text=True)
        if inside.returncode != 0 or inside.stdout.strip() != 'true':
            return None
        status = subprocess.run(['git', '-C', str(root), 'status', '--porcelain',
                                 '--untracked-files=all', '--', '.'],
                                capture_output=True, text=True)
        if status.returncode != 0:
            return None
        changed = set()
        for line in status.stdout.splitlines():
            path = line[3:].strip()
            if ' -> ' in path:
                path = path.split(' -> ', 1)[1]
            changed.add(path.strip('"'))
        return changed
    except OSError:
        return None


def check_staleness(root, results, report):
    sources = source_files(root)
    artifacts = artifact_files(results)
    if not sources:
        report.failed_check('staleness', 'no source files under model/, rtl/, demo/ or tests/')
        return
    if not artifacts:
        report.failed_check('staleness', 'no artifacts under results/')
        return

    changed = git_changed_paths(root)
    if changed is not None:
        touched = [path for path in sources if rel_path(root, path) in changed]
        if not touched:
            report.passed('staleness', 'no source changed since the commit: {0} artifacts and '
                                       '{1} sources belong together'.format(len(artifacts), len(sources)))
            return

    newest = max(sources, key=lambda path: path.stat().st_mtime)
    oldest = min(artifacts, key=lambda path: path.stat().st_mtime)
    if newest.stat().st_mtime > oldest.stat().st_mtime + 1e-6:
        report.failed_check('staleness', 'STALE {0} older than {1}'.format(
            rel_path(root, oldest), rel_path(root, newest)))
        return
    reason = 'edited sources' if changed is not None else 'no git repository'
    report.passed('staleness', '{0} artifacts newer than {1} sources ({2})'.format(
        len(artifacts), len(sources), reason))


def check_cycles_per_request(entries, report):
    recomputed = 0
    compared = 0
    problems = []
    for label, entry in entries:
        cycles = number(entry.get('cycles'))
        requests = number(entry.get('requests'))
        if cycles is None or not requests:
            continue
        expected = cycles / requests
        recomputed += 1
        reported = number(entry.get('cycles_per_request'))
        if reported is None:
            continue
        compared += 1
        if not close(reported, expected):
            problems.append('{0}: cycles_per_request {1:g} != cycles/requests {2:g}'.format(
                label, reported, expected))
    verdict(report, 'cycles-per-request', recomputed, compared, problems)


def check_speedup(entries, report):
    recomputed = 0
    compared = 0
    problems = []
    for label, entry in entries:
        before = number(entry.get('before'))
        after = number(entry.get('after'))
        if before is None or after is None or after == 0:
            continue
        expected = before / after
        recomputed += 1
        reported = number(entry.get('speedup'))
        if reported is None:
            continue
        compared += 1
        if not close(reported, expected):
            problems.append('{0}: speedup {1:g} != before/after {2:g}'.format(label, reported, expected))
    verdict(report, 'speedup', recomputed, compared, problems)


def check_percent_change(entries, report):
    recomputed = 0
    compared = 0
    problems = []
    for label, entry in entries:
        before = number(entry.get('before'))
        after = number(entry.get('after'))
        if before is None or after is None or before == 0:
            continue
        expected = (before - after) / before * 100.0
        recomputed += 1
        reported = number(entry.get('percent_change'))
        if reported is None:
            continue
        compared += 1
        if not close(reported, expected):
            problems.append('{0}: percent change {1:g} != (before-after)/before*100 {2:g}'.format(
                label, reported, expected))
    verdict(report, 'percent-change', recomputed, compared, problems)


def check_response_identity(entries, report):
    recomputed = 0
    problems = []
    for label, entry in entries:
        wait = number(entry.get('mean_wait'))
        service = number(entry.get('mean_service'))
        response = number(entry.get('mean_response'))
        if wait is None or service is None or response is None:
            continue
        recomputed += 1
        if not close(response, wait + service):
            problems.append('{0}: L_response {1:g} != W {2:g} + L_service {3:g} (sum {4:g})'.format(
                label, response, wait, service, wait + service))
    verdict(report, 'response-identity', recomputed, 0, problems)


def check_responses_equal_requests(entries, report):
    recomputed = 0
    problems = []
    for label, entry in entries:
        requests = number(entry.get('requests'))
        responses = number(entry.get('responses'))
        if requests is None or responses is None:
            continue
        recomputed += 1
        if requests != responses:
            problems.append('{0}: responses {1:g} != requests {2:g}'.format(label, responses, requests))
    if recomputed == 0:
        report.failed_check('responses-equal-requests', 'no artifact carries both requests and responses')
        return
    verdict(report, 'responses-equal-requests', recomputed, 0, problems)


def check_main_trace(entries, report):
    seen = 0
    compared = 0
    problems = []
    for label, entry in entries:
        requests = number(entry.get('requests'))
        if requests is None or requests != MAIN_TRACE_REQUESTS:
            continue
        seen += 1
        responses = number(entry.get('responses'))
        if responses is None:
            continue
        compared += 1
        if responses != MAIN_TRACE_REQUESTS:
            problems.append('{0}: {1:g} responses for {2:g} requests, expected {3}'.format(
                label, responses, requests, MAIN_TRACE_REQUESTS))
    if seen == 0:
        report.failed_check('main-trace-256', 'no main-trace artifact with {0} requests'.format(
            MAIN_TRACE_REQUESTS))
        return
    if problems:
        verdict(report, 'main-trace-256', seen, compared, problems)
        return
    report.passed('main-trace-256', '{0} main-trace artifacts carry {1} responses'.format(
        compared, MAIN_TRACE_REQUESTS))


def check_zero(entries, report, name, key, description):
    checked = 0
    problems = []
    for label, entry in entries:
        value = number(entry.get(key))
        if value is None:
            continue
        checked += 1
        if value != 0:
            problems.append('{0}: {1} = {2:g}'.format(label, description, value))
    if checked == 0:
        report.failed_check(name, 'no artifact reports {0}'.format(description))
        return
    verdict(report, name, checked, 0, problems)


def check_hot_word(entries, report):
    candidates = [(label, entry) for label, entry in entries if 'hot' in norm(label)]
    if not candidates:
        report.failed_check('hot-word-memory-requests', 'no hot-word trace in the artifacts')
        return
    checked = 0
    problems = []
    for label, entry in candidates:
        memory = number(entry.get('memory_requests'))
        if memory is None:
            problems.append('{0}: no memory_requests value'.format(label))
            continue
        checked += 1
        if memory != 1:
            problems.append('{0}: memory_requests {1:g}, expected 1'.format(label, memory))
    if problems:
        verdict(report, 'hot-word-memory-requests', checked, 0, problems)
        return
    report.passed('hot-word-memory-requests', '{0} hot-word artifacts request memory once'.format(checked))


def run_checks(root, results, report):
    results = Path(results)
    model = load_json(root, results / 'model' / 'model.json')

    required = ('geometry', 'seed', 'traces', 'sweeps')
    for key in required:
        if key not in model:
            raise CheckFailure('{0}: missing required key {1}'.format(
                rel_path(root, results / 'model' / 'model.json'), key))
    traces = model['traces']
    if not isinstance(traces, dict) or not traces:
        raise CheckFailure('{0}: traces must be a non-empty object'.format(
            rel_path(root, results / 'model' / 'model.json')))
    report.passed('model-schema', '{0}; {1} traces'.format(', '.join(required), len(traces)))

    trace_required = ('requests', 'cycles', 'cycles_per_request', 'memory_requests',
                      'mean_service', 'mean_response')
    trace_entries = []
    for name, entry in traces.items():
        if not isinstance(entry, dict):
            raise CheckFailure('traces.{0}: must be an object'.format(name))
        values = canon(entry)
        for key in trace_required:
            if key not in values:
                raise CheckFailure('traces.{0}: missing required key {1}'.format(name, key))
        trace_entries.append((name, values))
    report.passed('model-traces', '{0} traces carry {1}'.format(
        len(trace_entries), ', '.join(trace_required)))

    csv_dir = results / 'rtl'
    csv_files = sorted(csv_dir.glob('*.csv')) if csv_dir.is_dir() else []
    if not csv_files:
        raise Blocked('missing results/rtl/*.csv')
    csv_entries = []
    for path in csv_files:
        csv_entries.extend(load_csv(root, path))
    report.passed('rtl-csv', '{0} files, {1} rows'.format(len(csv_files), len(csv_entries)))

    check_staleness(root, results, report)

    entries = trace_entries + csv_entries
    derived = [(label, canon(entry)) for label, entry in walk_objects(model)]

    check_cycles_per_request(entries, report)
    check_speedup(derived, report)
    check_percent_change(derived, report)
    check_response_identity(entries, report)
    check_responses_equal_requests(entries, report)
    check_main_trace(entries, report)
    check_zero(entries, report, 'duplicate-zero', 'duplicate', 'duplicate responses')
    check_zero(entries, report, 'lost-zero', 'lost', 'lost responses')
    check_hot_word(entries, report)

    emitted = set()
    for line in report.lines:
        head = line.split()
        if len(head) >= 2 and head[0] in ('CHECK', 'FAIL'):
            emitted.add(head[1].rstrip(':'))
    absent = [name for name in CHECK_NAMES if name not in emitted]
    if absent:
        report.failed_check('coverage', 'check never ran: ' + ', '.join(absent))


def check(root, results):
    """Run every check. Returns (exit code, report)."""
    report = Report()
    try:
        run_checks(root, results, report)
    except Blocked as exc:
        report.emit('BLOCKED numbers: {0}'.format(exc))
        return 3, report
    except CheckFailure as exc:
        report.failed_check('artifact', str(exc))
    report.emit('CHECK summary: {0} ok, {1} failed'.format(report.ok, report.failed))
    if report.failed or report.ok == 0:
        return 1, report
    return 0, report


def _fixture_trace(requests, cycles, memory_requests, hits, misses, wait, service, response):
    return {
        'requests': requests,
        'cycles': cycles,
        'cycles_per_request': cycles / requests,
        'hits': hits,
        'misses': misses,
        'merges': 0,
        'retries': 0,
        'bank_conflicts': 0,
        'memory_requests': memory_requests,
        'stall_cycles': 0,
        'mean_service': service,
        'mean_response': response,
        'mean_wait': wait,
        'configs': {'C0': {}},
    }


def _build_fixture(root, broken_identity=False, broken_rtl=False):
    """Write a small but complete artifact set under root."""
    root = Path(root)
    for sub in ('model', 'rtl', 'demo', 'tests', 'results/model', 'results/rtl'):
        (root / sub).mkdir(parents=True, exist_ok=True)
    (root / 'model' / 'cache_model.py').write_text('# fixture source\n', encoding='utf-8')
    (root / 'rtl' / 'cache_pipeline.sv').write_text('// fixture source\n', encoding='utf-8')
    (root / 'demo' / 'tb_cache_top.sv').write_text('// fixture source\n', encoding='utf-8')
    (root / 'tests' / 'test_model.py').write_text('# fixture source\n', encoding='utf-8')

    wait = 18.0
    service = 12.0
    good = wait + service
    broken = good + 5.0
    response = broken if broken_identity else good

    traces = {
        'hot-word': _fixture_trace(256, 1024, 1, 255, 1, wait, service, response),
        'sequential': _fixture_trace(256, 4096, 16, 240, 16, wait, service, response),
        'reuse': _fixture_trace(1024, 3072, 828, 196, 828, wait, service, response),
    }
    model = {
        'geometry': {'sets': 8, 'ways': 2, 'line_words': 4, 'mshrs': 4, 'banks': 4,
                     'line_bytes': 16, 'bytes': 256},
        'seed': 2506,
        'traces': traces,
        'sweeps': {
            'mshr': [{'mshr': 1, 'cycles': 2048, 'cycles_per_request': 8.0, 'mlp': 1.0,
                      'full_hits': 0}],
            'banks': [{'trace': 'same-bank', 'banks': 1, 'cycles': 4096, 'mean_response': 30.0,
                       'conflicts': 12}],
        },
        'comparisons': [{'name': 'mshr 4 versus 1', 'before': 2048, 'after': 1024,
                         'speedup': 2.0, 'percent_change': 50.0}],
    }
    (root / 'results' / 'model' / 'model.json').write_text(
        json.dumps(model, indent=2) + '\n', encoding='utf-8')

    header = ('trace,requests,responses,memory_requests,duplicate,lost,cycles,'
              'cycles_per_request,hits,misses,mean_wait,mean_service,mean_response')
    rows = [
        'hot-word,256,256,1,0,0,1024,4.0,255,1,{0},{1},{2}'.format(wait, service, good),
        'sequential,256,256,16,0,0,4096,16.0,240,16,{0},{1},{2}'.format(wait, service, good),
    ]
    if broken_rtl:
        # The RTL row keeps a whole number of requests but drops one response,
        # which is a lost response the model trace does not show.
        rows[1] = 'sequential,256,255,16,0,0,4096,16.0,240,16,{0},{1},{2}'.format(
            wait, service, good)
    (root / 'results' / 'rtl' / 'hot-word.csv').write_text(
        header + '\n' + rows[0] + '\n', encoding='utf-8')
    (root / 'results' / 'rtl' / 'sequential.csv').write_text(
        header + '\n' + rows[1] + '\n', encoding='utf-8')


def _stamp(root, stale=False):
    """Force a deterministic age on sources and artifacts."""
    root = Path(root)
    now = time.time()
    source_age = now - 60 if stale else now - 7200
    artifact_age = now - 7200 if stale else now - 60
    for path in source_files(root):
        os.utime(str(path), (source_age, source_age))
    for path in artifact_files(root / 'results'):
        os.utime(str(path), (artifact_age, artifact_age))


def self_test():
    package = Path(__file__).resolve().parent.parent
    build = package / 'build'
    build.mkdir(parents=True, exist_ok=True)
    cases = (
        ('clean', {}, 0, None),
        ('stale', {'stale': True}, 1, 'STALE'),
        ('broken-identity', {'broken_identity': True}, 1, 'response-identity'),
        ('broken-rtl', {'broken_rtl': True}, 1, 'sequential.csv'),
    )
    failures = []
    for name, options, expected_code, marker in cases:
        folder = Path(tempfile.mkdtemp(prefix='check_numbers_' + name + '_'))
        try:
            _build_fixture(folder,
                           broken_identity=options.get('broken_identity', False),
                           broken_rtl=options.get('broken_rtl', False))
            _stamp(folder, stale=options.get('stale', False))
            print('--- self-test {0}: {1}'.format(name, rel_path(package, folder)), flush=True)
            code, report = check(folder, folder / 'results')
            problems = []
            if expected_code == 0:
                if code != 0:
                    problems.append('expected exit 0, got {0}'.format(code))
            else:
                if code == 0:
                    problems.append('expected a non-zero exit, got 0')
                if marker and not any(marker in line for line in report.lines):
                    problems.append('no output line carries {0!r}'.format(marker))
            absent = [check_name for check_name in CHECK_NAMES
                      if not any(line.startswith('CHECK ' + check_name + ' ')
                                 or line.startswith('FAIL ' + check_name + ':')
                                 for line in report.lines)]
            if absent:
                problems.append('check never ran: ' + ', '.join(absent))
            if problems:
                failures.append('{0}: {1}'.format(name, '; '.join(problems)))
                print('--- self-test {0}: FAILED'.format(name), flush=True)
            else:
                print('--- self-test {0}: behaved as expected (exit {1})'.format(name, code), flush=True)
        finally:
            shutil.rmtree(str(folder), ignore_errors=True)

    if failures:
        for item in failures:
            print('SELFTEST FAIL ' + item)
        print('SELFTEST summary: {0} case(s) failed'.format(len(failures)))
        return 1
    print('SELFTEST summary: {0} cases passed'.format(len(cases)))
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser(
        description='Check the cache-pipeline artifacts and refuse stale results.')
    parser.add_argument('--root', help='package directory, default is the parent of verify/')
    parser.add_argument('--results', help='results directory, default is <root>/results')
    parser.add_argument('--self-test', action='store_true',
                        help='prove the checker rejects stale and broken artifacts')
    args = parser.parse_args(argv)
    if hasattr(sys.stdout, 'reconfigure'):
        sys.stdout.reconfigure(encoding='utf-8', errors='replace')
    if args.self_test:
        return self_test()
    package = Path(args.root).resolve() if args.root else Path(__file__).resolve().parent.parent
    results = Path(args.results).resolve() if args.results else package / 'results'
    code, _ = check(package, results)
    return code


if __name__ == '__main__':
    sys.exit(main())
