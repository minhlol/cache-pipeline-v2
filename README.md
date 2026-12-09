# cache-pipeline-v2

Code and slides for the report `bao-cao-cache-pipeline-hoan-chinh.pdf`, plus the
runnable experiment demo behind the 51-slide deck
`Bao_Cao_KTMT_Nhom05_ChuanHoa_51Slides_Animations.pptx`.

## Slide experiment demo

[slide-demo/](slide-demo) runs every experiment quoted on the 51-slide deck: the
64-case functional suite (30 cache, 26 CPU, 8 oracle negative), the 11 benchmark
configurations, forwarding ON/OFF on three CPU programs, the MSHR and bank sweeps on
128 independent lines, early restart, and overlapped versus serial request sources.

```
cd slide-demo
powershell -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1 -Install -Run
```

`setup.ps1 -Install -Run` installs any missing prerequisite (Python via
`winget`, Icarus Verilog from bleyer.org), verifies the toolchain, runs the
64-case suite and all 11 benchmark configurations, and prints the slide tables.
Use `run.ps1` for later runs once the tools are installed.

Requirements: Python 3.10+ and Icarus Verilog 13.0+ (`iverilog` and `vvp` on
`PATH`); no third-party Python packages. Check with `python -X utf8 run.py
doctor` from `slide-demo`. See [slide-demo/README.md](slide-demo/README.md) for
install steps and the full requirements table.

It prints a table for each research question, checks every slide conclusion, and
writes `slide-demo/results/slide_report.md` and `slide_report.json`. Read
[slide-demo/README.md](slide-demo/README.md) for the slide-to-artifact map.

## Cache-only package

[cache-pipeline/](cache-pipeline) is a separate, self-contained package for the cache
on its own: its own RTL, timing model, testbenches, checkers and Beamer deck, with no
dependency on anything outside it. It does not contain a CPU, so the CPU forwarding
experiments and the 64-case suite live in [slide-demo/](slide-demo) instead.

```
cd cache-pipeline
powershell -NoProfile -ExecutionPolicy Bypass -File .\run.ps1 all
powershell -NoProfile -ExecutionPolicy Bypass -File .\build_slides.ps1
```

The first command runs seven stages and stops at the first failure: lint, Yosys structural
check, model, demos A to G, eight trace runs, mutation suite, number check. The second
rebuilds `cache-pipeline/slides/slides.pdf` from the artifacts those stages produce.

Read [cache-pipeline/README.md](cache-pipeline/README.md) for the module map, geometry,
toolchain substitutions and exit codes, and
[cache-pipeline/results/NUMBERS.md](cache-pipeline/results/NUMBERS.md) for the source of
every number the slides show.

Planning notes for this build are in [docs/PLAN-CODE-VA-SLIDE.md](docs/PLAN-CODE-VA-SLIDE.md).

The experiment tree that produced the 51-slide deck was removed in commit `b60a27d`.
[slide-demo/](slide-demo) restores that tree from git history and wraps it in one
runner, so the deck's numbers stay reproducible.
