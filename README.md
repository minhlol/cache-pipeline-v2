# cache-pipeline-v2

Code and slides for the report `bao-cao-cache-pipeline-hoan-chinh.pdf`.

Everything lives in [cache-pipeline/](cache-pipeline). That folder is self-contained: its
own RTL, timing model, testbenches, checkers and Beamer deck, with no dependency on
anything outside it.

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

The tree that produced an earlier version of the report was removed in a later commit and
remains reachable in git history.
