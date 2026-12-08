#!/usr/bin/env python3
"""Self-checks for the timing model.

Run from the package root with no arguments::

    python -X utf8 tests/test_model.py

Each check prints one ``PASS <check>`` line, a failure prints ``FAIL <check>``
with the reason, and the last line counts the checks. The exit code is 0 only
when every check passes.
"""

from __future__ import annotations

import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
MODEL_DIR = os.path.join(ROOT, 'model')
MODEL_SCRIPT = os.path.join(MODEL_DIR, 'cache_model.py')
if MODEL_DIR not in sys.path:
    sys.path.insert(0, MODEL_DIR)

import cache_model as cm  # noqa: E402  (path is set up above)

CHECKS = []
SIMULATIONS = {}


def check(name):
    def register(fn):
        CHECKS.append((name, fn))
        return fn
    return register


def artifact():
    with open(cm.MODEL_JSON, encoding='utf-8') as handle:
        return json.load(handle)


def simulation(name, config):
    key = (name, config)
    if key not in SIMULATIONS:
        SIMULATIONS[key] = cm.simulate(cm.traces()[name], cm.CONFIGS[config])
    return SIMULATIONS[key]


@check('traces-in-artifact')
def traces_in_artifact():
    data = artifact()
    streams = cm.traces()
    assert len(streams) == 8, 'model has {0} traces, expected 8'.format(len(streams))
    assert sorted(data['traces']) == sorted(streams), (
        'artifact traces {0} differ from model traces {1}'.format(
            sorted(data['traces']), sorted(streams)))
    for name, reqs in streams.items():
        entry = data['traces'][name]
        expected = cm.REUSE_REQUESTS if name == 'reuse' else cm.TRACE_REQUESTS
        assert len(reqs) == expected, '{0}: {1} requests in the model, expected {2}'.format(
            name, len(reqs), expected)
        assert entry['requests'] == expected, '{0}: artifact says {1} requests, expected {2}'.format(
            name, entry['requests'], expected)


@check('reuse-covers-700-lines')
def reuse_covers_700_lines():
    reqs = cm.traces()['reuse']
    lines = {addr // cm.LINE_BYTES for addr, _we, _wdata, _wmask in reqs}
    assert len(reqs) == 1024, 'reuse has {0} requests, expected 1024'.format(len(reqs))
    assert len(lines) == cm.REUSE_LINES == 700, (
        'reuse touches {0} distinct lines, expected 700'.format(len(lines)))


@check('timestamps-ordered')
def timestamps_ordered():
    for name in cm.traces():
        for config in cm.CONFIG_NAMES:
            result = simulation(name, config)
            for idx, (a, b, c) in enumerate(result.records):
                assert a <= b <= c, (
                    '{0}/{1}: request {2} has a={3} b={4} c={5}'.format(name, config, idx, a, b, c))


@check('response-identity')
def response_identity():
    for name in cm.traces():
        for config in cm.CONFIG_NAMES:
            result = simulation(name, config)
            for idx, (a, b, c) in enumerate(result.records):
                assert c - a == (b - a) + (c - b), (
                    '{0}/{1}: request {2} breaks L_response = W + L_service'.format(name, config, idx))


@check('sweeps-complete')
def sweeps_complete():
    sweeps = artifact()['sweeps']
    mshr_points = [row['mshr'] for row in sweeps['mshr']]
    assert tuple(mshr_points) == cm.MSHR_POINTS, (
        'mshr sweep points {0}, expected {1}'.format(mshr_points, cm.MSHR_POINTS))
    assert min(mshr_points) == 1 and max(mshr_points) == 32, (
        'mshr sweep must span 1..32, got {0}..{1}'.format(min(mshr_points), max(mshr_points)))
    rows = sweeps['banks']
    assert sorted({row['trace'] for row in rows}) == sorted(cm.BANK_TRACES), (
        'bank sweep traces {0}, expected {1}'.format(
            sorted({row['trace'] for row in rows}), sorted(cm.BANK_TRACES)))
    for trace in cm.BANK_TRACES:
        points = [row['banks'] for row in rows if row['trace'] == trace]
        assert tuple(points) == cm.BANK_POINTS, (
            'bank sweep on {0} has {1}, expected {2}'.format(trace, points, cm.BANK_POINTS))


def run_model():
    subprocess.run(
        [sys.executable, '-X', 'utf8', MODEL_SCRIPT],
        cwd=ROOT, check=True, stdout=subprocess.DEVNULL)
    with open(cm.MODEL_JSON, 'rb') as handle:
        return handle.read()


@check('model-deterministic')
def model_deterministic():
    first = run_model()
    second = run_model()
    assert first == second, (
        'two runs of cache_model.py produced different model.json '
        '({0} vs {1} bytes)'.format(len(first), len(second)))
    assert json.loads(first.decode('utf-8'))['traces'], 'model.json carries no traces'


@check('mshr-sweep-monotone')
def mshr_sweep_monotone():
    rows = artifact()['sweeps']['mshr']
    cycles = [row['cycles'] for row in rows]
    for earlier, later in zip(cycles, cycles[1:]):
        assert later <= earlier, 'mshr sweep is not non-increasing in cycles: {0}'.format(cycles)


@check('cycles-per-request-cell')
def cycles_per_request_cell():
    data = artifact()
    name = 'sequential'
    config = data['summary_config']
    entry = data['traces'][name]
    cell = entry['configs'][config]
    recomputed = round(cell['cycles'] / entry['requests'], 4)
    assert cell['cycles_per_request'] == recomputed, (
        '{0}/{1}: stored {2} cycles/request, cycles/requests = {3}'.format(
            name, config, cell['cycles_per_request'], recomputed))
    summary_recomputed = round(entry['cycles'] / entry['requests'], 4)
    assert entry['cycles_per_request'] == summary_recomputed, (
        '{0} summary: stored {1} cycles/request, cycles/requests = {2}'.format(
            name, entry['cycles_per_request'], summary_recomputed))


def main():
    failed = 0
    for name, fn in CHECKS:
        try:
            fn()
        except Exception as exc:  # noqa: BLE001  (a check failure is any exception)
            failed += 1
            print('FAIL {0}: {1}'.format(name, exc))
        else:
            print('PASS {0}'.format(name))
    print('{0}/{1} checks passed'.format(len(CHECKS) - failed, len(CHECKS)))
    return 1 if failed else 0


if __name__ == '__main__':
    raise SystemExit(main())
