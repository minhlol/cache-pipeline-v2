# Slide experiment demo

Runnable evidence for every experiment printed on
`Bao_Cao_KTMT_Nhom05_ChuanHoa_51Slides_Animations.pptx`.

The package in `../cache-pipeline/` measures the cache alone and does not contain a
CPU, so it cannot answer Q1 (forwarding), Q2 (MSHR and bank sweeps on 128
independent lines), Q3 (early restart and source overlap), or the 64-case suite and
11 benchmark configurations claimed on slide 41. This folder restores that
experiment tree from git history and adds one command that runs all of it.

## One-command setup

Install anything missing, verify the toolchain and run every experiment:

```powershell
cd slide-demo
powershell -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1 -Install -Run
```

- `-Install` installs Python 3.14 with `winget` when Python is missing, and
  downloads/runs the official Icarus Verilog 14.0 installer when `iverilog` or
  `vvp` is missing. Windows may ask for administrator approval for Icarus.
- `-Run` runs `run.py all` after the check and writes
  `results/slide_report.md`.
- Without `-Install`, the script only checks and exits 3 when a tool is missing.
- Without `-Run`, it stops after the readiness check.
- Exit codes: 0 ready, 1 install/check/demo failure, 3 missing prerequisite.

If you already have both tools, the shorter command is:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\run.ps1
```

## Requirements

| Requirement | Minimum | Tested here | Check |
| --- | --- | --- | --- |
| Python | 3.10 | 3.14.0 | `python --version` |
| Icarus Verilog | 13.0 | 14.0 | `iverilog -V` |
| Icarus runtime | same install | 14.0 | `vvp -V` |
| PowerShell | 5.1 | 5.1 | `$PSVersionTable.PSVersion` |
| External Python packages | none | none | the suite is stdlib only |

Both `iverilog` and `vvp` must be usable. The suite never imports a third-party
package, so there is no `pip install` step and no virtual environment to create.

On Windows, the Icarus installer normally places both tools in `C:\iverilog\bin`.
Add that directory to `PATH`, then reopen the terminal:

```powershell
$env:Path -split ';' | Select-String 'iverilog'
iverilog -V
vvp -V
```

`scripts/verify.py` also falls back to `C:/iverilog/bin/iverilog.exe` when the
tools are installed in the default location but not on `PATH`. Run the readiness
check before the full demo:

```powershell
python -X utf8 run.py doctor
```

It prints the Python version, the resolved simulator version and the exact
`iverilog` / `vvp` paths. If it prints `Simulator:`, the toolchain is ready.

If Python is missing, install it from
[python.org](https://www.python.org/downloads/) and enable **Add python.exe to
PATH**. If Icarus is missing, install it from
[bleyer.org/icarus](https://bleyer.org/icarus/), add `C:\iverilog\bin` to
`PATH`, and reopen the terminal.

## Run

```powershell
cd slide-demo
powershell -NoProfile -ExecutionPolicy Bypass -File .\run.ps1
```

Or directly:

```powershell
python -X utf8 scripts\slide_experiments.py
```

The runner executes two stages:

1. `python run.py test` - 30 cache RTL runs, 26 CPU program runs and 8 negative
   oracle checks.
2. `python run.py bench` - 11 one-factor configurations: MSHR 1/2/4/8, banks
   1/2/4, early restart 0/1, serial source 0/1.

It then reads only `results/verified/` artifacts, checks every slide conclusion,
prints the tables, and writes `results/slide_report.md` and
`results/slide_report.json`. Exit code 0 means every stage ran and every check
passed.

Individual experiments are also available:

```powershell
python run.py test
python run.py bench
python run.py program programs\chuoi-hazard.s --forwarding 0
python run.py program programs\chuoi-hazard.s --forwarding 1
```

## What each slide maps to

| Slide | Experiment | Artifact |
| --- | --- | --- |
| 41 | 64 functional cases and 11 benchmark configurations | `results/verified/validation.json`, `test-summary.json`, `cpu-test-summary.json`, `benchmarks.json` |
| 42, 43, 48, 49 | Q1: forwarding ON/OFF on `chuoi-hazard`, `ghi-tung-byte`, `tong-mang` | `results/verified/<program>-fwd-{0,1}.cpu.json` |
| 44, 50 | Q2: 1/2/4/8 MSHR entries on 128 independent lines (`i * 64`) | `results/verified/bench-mshr-*.summary.json` |
| 45, 50 | Q2: 1/2/4 banks with 4 MSHRs, same trace | `results/verified/bench-banks-*.summary.json` |
| 46 | Q3: early restart OFF/ON on 128 reads of address 0 | `results/verified/bench-early_restart-*.summary.json` |
| 47 | Q3: overlapped vs serial request source | `results/verified/bench-source_serial-*.summary.json` |
| 52 | Q1-Q4 conclusions | `results/slide_report.md` |

## Measurements used

Cycle counts on the slides are `measurement_cycles` = the cycle of the last retired
instruction + 1. The raw `cycles` field also counts the cycle in which the core
observes EBREAK, so it is exactly one larger on `chuoi-hazard`, `ghi-tung-byte` and
`tong-mang`.

No absolute number is hardcoded. The runner asserts the conclusions (forwarding
lowers cycles, 4 MSHRs saturate at 8, 2 banks beat 1, early restart lowers both mean
and final response, serial source is much slower) and reports the freshly measured
values. On this machine the values are:

| Experiment | Fresh value |
| --- | --- |
| Q1 `chuoi-hazard` cycles OFF -> ON | 72 -> 64 (-11.11%) |
| Q1 `ghi-tung-byte` cycles OFF -> ON | 98 -> 86 (-12.24%) |
| Q1 `tong-mang` cycles OFF -> ON | 336 -> 296 (-11.90%) |
| Q2 MSHR 1 -> 2 -> 4 -> 8 | 4858 -> 2504 -> 2060 -> 2060 |
| Q2 banks 1 -> 2 -> 4 | 2750 -> 2060 -> 2060 |
| Q3 early restart OFF -> ON mean response | 42.00 -> 27.00 |
| Q3 early restart final response | 170 -> 155 |
| Q3 serial / overlapped final response | 674 / 155 (4.35x) |

## Tested toolchain

The numbers in this README were produced with Python 3.14.0 and Icarus Verilog
14.0 on Windows. The original report also used Icarus 13.0; the RTL and
testbenches are unchanged, so any Icarus 13.0+ install should reproduce the same
relations, and normally the same cycle counts. `python -X utf8 run.py doctor`
prints the tool versions and paths actually used by your run.
