"""Build an offline, dependency-free replay UI from verified RTL traces."""

from pathlib import Path
import json
from provenance import ROOT, source_fingerprint


def main():
    out = ROOT / "results" / "verified"
    read = lambda name: json.loads((out / name).read_text(encoding="utf-8"))
    validation = read("validation.json")
    benchmark = read("benchmarks.json")
    fingerprint = source_fingerprint()
    if (
        not validation["all_passed"]
        or validation["source"] != fingerprint
        or benchmark["fingerprint"] != fingerprint
    ):
        raise RuntimeError(
            "Results do not match current sources. Run: python run.py all"
        )
    cpu = read("cpu-test-summary.json")
    cache = read("test-summary.json")
    programs = {}
    for row in cpu["tests"]:
        if "-fwd-" in row["name"]:
            name = row["name"]
            programs[name] = dict(
                summary=row,
                timeline=[
                    json.loads(x)
                    for x in (out / (name + ".timeline.jsonl"))
                    .read_text(encoding="utf-8")
                    .splitlines()
                ],
                commits=[
                    json.loads(x)
                    for x in (out / (name + ".commits.jsonl"))
                    .read_text(encoding="utf-8")
                    .splitlines()
                ],
            )
    data = dict(
        validation=validation,
        benchmark=benchmark,
        cache=cache,
        cpu=cpu,
        programs=programs,
    )
    template = (ROOT / "demo" / "template.html").read_text(encoding="utf-8")
    payload = json.dumps(data, ensure_ascii=False, separators=(",", ":")).replace(
        "<", "\\u003c"
    )
    target = ROOT / "demo" / "index.html"
    target.write_text(
        template.replace("__VERIFIED_DATA__", payload), encoding="utf-8", newline="\n"
    )
    print(
        "Built demo/index.html from verified RTL traces. Open it directly in a browser."
    )


if __name__ == "__main__":
    main()
