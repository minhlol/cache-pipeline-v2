"""One-factor experiments measured on the actual RTL, never on the historical model."""

import json
from provenance import source_fingerprint
from verify import Simulator, ROOT, OUT, BUILD, write_trace, cache_trace


def main():
    sim = Simulator()
    traces = {}
    fingerprint = source_fingerprint()
    (OUT / "benchmarks.json").unlink(missing_ok=True)
    for name, rows in {
        "independent": [(i * 64, 0, 0, i, 15) for i in range(128)],
        "hot": [(0, 0, 0, i, 15) for i in range(128)],
        "same-bank": [(i * 256, 0, 0, i, 15) for i in range(96)],
    }.items():
        path = BUILD / "traces" / f"bench-{name}.trace"
        write_trace(path, rows)
        traces[name] = path
    rows = []
    experiments = [("mshr", n, "independent", dict(MSHRS=n)) for n in [1, 2, 4, 8]]
    experiments += [("banks", n, "independent", dict(BANKS=n)) for n in [1, 2, 4]]
    experiments += [("early_restart", n, "hot", dict(EARLY=n)) for n in [0, 1]]
    experiments += [("source_serial", n, "hot", dict(SERIAL=n)) for n in [0, 1]]
    for axis, value, trace, changed in experiments:
        params = dict(
            SETS=128,
            WAYS=4,
            LINE_WORDS=16,
            MSHRS=4,
            QUEUE=32,
            BANKS=4,
            EARLY=1,
            MEM_LAT=20,
            BACKPRESSURE=0,
            INTERLEAVE=0,
            SERIAL=0,
        )
        params.update(changed)
        name = f"bench-{axis}-{value}"
        image = sim.compile(
            "tb_cache_trace",
            ["rtl/cache_top.sv", "tests/tb_cache_trace.sv"],
            name,
            params,
        )
        r = cache_trace(sim, image, name, traces[trace])
        r.update(axis=axis, value=value, trace=trace, parameters=params)
        r["cycles_per_request"] = r["response_cycles"] / r["requests"]
        r["mean_mshr_occupancy"] = r["mshr_occupied_cycles"] / r["drain_cycles"]
        rows.append(r)
        print(
            f'{axis}={value}: {r["response_cycles"]} cycles, max MSHR {r["max_mshr"]}',
            flush=True,
        )
    assert fingerprint == source_fingerprint(), "Sources changed during benchmark"
    (OUT / "benchmarks.json").write_text(
        json.dumps(
            dict(
                simulator=sim.version,
                source="measured RTL",
                fingerprint=fingerprint,
                tests=rows,
            ),
            indent=2,
        )
        + "\n",
        newline="\n",
    )


if __name__ == "__main__":
    main()
