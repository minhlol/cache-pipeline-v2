#!/usr/bin/env python3
"""Export the model's request streams to ``traces/<name>.txt``.

The streams come from :func:`cache_model.traces`, the same function the
simulator runs, so a trace file cannot drift from the numbers the model
reports. The file format is the one fixed in ``CONTRACT.md``: one request per
line, address, write enable, write data and write mask in hex, preceded by a
``#`` header naming the trace, its request count and the cache geometry.
"""

from __future__ import annotations

import hashlib
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import cache_model  # noqa: E402  (path is set up above)


def geometry_tag() -> str:
    return '{0}x{1}x{2}'.format(cache_model.SETS, cache_model.WAYS, cache_model.LINE_WORDS)


def render(name: str, reqs) -> str:
    lines = ['# name={0} n={1} geometry={2} seed={3}'.format(
        name, len(reqs), geometry_tag(), cache_model.SEED)]
    for addr, we, wdata, wmask in reqs:
        lines.append('{0:08x} {1:d} {2:08x} {3:x}'.format(addr, we, wdata, wmask))
    return '\n'.join(lines) + '\n'


def export() -> int:
    os.makedirs(cache_model.TRACES_DIR, exist_ok=True)
    for name, reqs in cache_model.traces().items():
        path = os.path.join(cache_model.TRACES_DIR, name + '.txt')
        text = render(name, reqs)
        with open(path, 'w', encoding='utf-8', newline='\n') as handle:
            handle.write(text)
        digest = hashlib.sha256(text.encode('utf-8')).hexdigest()
        print('{0}: {1} requests sha256={2}'.format(name, len(reqs), digest))
    return 0


def main() -> int:
    return export()


if __name__ == '__main__':
    raise SystemExit(main())
