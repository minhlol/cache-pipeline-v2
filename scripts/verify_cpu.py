"""Compare every retired RTL instruction, registers and memory to a sequential oracle."""

from pathlib import Path
import sys, json, random
from verify import ROOT, BUILD, OUT, Simulator

sys.path.insert(0, str(ROOT / "model"))
from rv32_reference import assemble, execute


def run_program(sim, image, name, source, timeline=False):
    code, listing = assemble(source)
    if not code or len(code) > 4096:
        raise ValueError("CPU instruction ROM supports 1..4096 instructions")
    oracle = execute(code)
    hexfile = BUILD / (name + ".hex")
    hexfile.write_text(
        "".join(f"{ins:08x}\n" for ins in code), encoding="utf-8", newline="\n"
    )
    trace = OUT / (name + ".commits.jsonl")
    summary = OUT / (name + ".cpu.json")
    args = dict(PROGRAM=hexfile, COMMITS=trace, SUMMARY=summary)
    if timeline:
        args.update(
            TIMELINE=OUT / (name + ".timeline.jsonl"), WAVES=BUILD / (name + ".vcd")
        )
    sim.run(image, name, **args)
    actual = json.loads(summary.read_text(encoding="utf-8"))
    commits = [json.loads(s) for s in trace.read_text(encoding="utf-8").splitlines()]
    assert len(commits) == len(
        oracle["commits"]
    ), f'{name}: retire count mismatch {len(commits)} != {len(oracle["commits"])}'
    for i, (a, e) in enumerate(zip(commits, oracle["commits"])):
        for field in ["pc", "instruction", "write"]:
            assert a[field] == e[field], f"{name} retire {i} {field}: {a} != {e}"
        if e["write"]:
            for field in ["rd", "data"]:
                assert a[field] == e[field], f"{name} retire {i} {field}: {a} != {e}"
    for field in ["registers", "memory", "halt_cause"]:
        assert (
            actual[field] == oracle[field]
        ), f"{name}: final {field} differs: {actual[field]} != {oracle[field]}"
    assert actual["retired"] == len(commits)
    measurement_cycles = commits[-1]["cycle"] + 1 if commits else 0
    actual.update(
        name=name,
        passed=True,
        measurement_cycles=measurement_cycles,
        cpi=measurement_cycles / len(commits) if commits else None,
        listing=listing,
    )
    summary.write_text(
        json.dumps(actual, indent=2) + "\n", encoding="utf-8", newline="\n"
    )
    return actual


def main():
    sim = Simulator()
    sources = [
        "rtl/rv32_pipeline.sv",
        "rtl/cache_top.sv",
        "tests/memory_model.sv",
        "tests/tb_cpu.sv",
    ]
    images = {
        f: sim.compile("tb_cpu", sources, "cpu-fwd-" + str(f), {"FORWARDING": f})
        for f in [0, 1]
    }
    rows = []
    for p in sorted((ROOT / "programs").glob("*.s")):
        for f, image in images.items():
            r = run_program(
                sim,
                image,
                p.stem + "-fwd-" + str(f),
                p.read_text(encoding="utf-8"),
                timeline=True,
            )
            rows.append(r)
            print(
                f'PASS {r["name"]}: {r["retired"]} instructions / {r["cycles"]} cycles',
                flush=True,
            )
    directed = {
        "alu": """li x1,0x80000000\naddi x2,x0,-1\nslt x3,x1,x2\nsltu x4,x1,x2\nsrai x5,x1,31\nsrli x6,x1,31\nslli x7,x6,31\nxor x8,x5,x7\nori x9,x0,17\nandi x10,x8,255\nslti x11,x2,0\nsltiu x12,x2,-1\nsra x13,x1,x6\nsrl x14,x1,x6\nsll x15,x6,x6\nor x16,x1,x2\nand x17,x1,x2\nxori x18,x2,-1\naddi x0,x1,99\nebreak""",
        "jump": """addi x2,x0,8\njal x1,subroutine\naddi x3,x0,42\nj end\nsubroutine:\nauipc x4,0\njalr x0,0(x1)\nend:\nebreak""",
        "branches": """addi x1,x0,-1\naddi x2,x0,1\nblt x1,x2,a\n.word 0xffffffff\na: bge x2,x1,b\n.word 0xffffffff\nb: bltu x2,x1,c\n.word 0xffffffff\nc: bgeu x1,x2,d\n.word 0xffffffff\nd: beq x1,x2,fail\nbne x1,x2,ok\nfail: .word 0xffffffff\nok: ebreak""",
        "illegal": ".word 0xffffffff\nsw x0,0(x0)\nebreak",
        "misaligned-load": "lw x1,2(x0)\nsw x0,0(x0)\nebreak",
        "misaligned-store": "sh x0,1(x0)\nebreak",
        "misaligned-jump": "jal x1,2\nebreak",
    }
    rng = random.Random(20261206)
    for seed in range(12):
        src = ["addi x30,x0,1024"] + [
            f"addi x{i},x0,{rng.randrange(-99,100)}" for i in range(1, 16)
        ]
        for j in range(80):
            rd = rng.randrange(1, 16)
            a = rng.randrange(16)
            b = rng.randrange(16)
            kind = rng.randrange(5)
            if kind < 2:
                src.append(
                    f'{rng.choice(["add","sub","xor","and","or","slt","sltu","sll","srl","sra"])} x{rd},x{a},x{b}'
                )
            elif kind == 2:
                src.append(
                    f'{rng.choice(["addi","xori","ori","andi","slti","sltiu"])} x{rd},x{a},{rng.randrange(-512,512)}'
                )
            elif kind == 3:
                src.append(f"sw x{rd},{rng.randrange(16)*4}(x30)")
            else:
                src.append(f"lw x{rd},{rng.randrange(16)*4}(x30)")
        src.append("ebreak")
        directed[f"random-{seed}"] = "\n".join(src)
    for name, source in directed.items():
        r = run_program(sim, images[1], "cpu-" + name, source)
        rows.append(r)
        print("PASS cpu " + name, flush=True)
    fault_image = sim.compile(
        "tb_cpu_error",
        ["rtl/rv32_pipeline.sv", "tests/tb_cpu_error.sv"],
        "cpu-memory-fault",
    )
    assert "PASS CPU memory fault" in sim.run(fault_image, "cpu-memory-fault")
    rows.append(dict(name="cpu-memory-fault", passed=True))
    print("PASS cpu injected memory error", flush=True)
    # Concrete signatures independent of the decoder/oracle pair.
    by = {r["name"]: r for r in rows}
    assert (
        by["chuoi-hazard-fwd-1"]["registers"][5] == 0
        and by["chuoi-hazard-fwd-1"]["registers"][11] == 42
    )
    assert by["tong-mang-fwd-1"]["registers"][5] == 36
    assert by["ghi-tung-byte-fwd-1"]["registers"][8] == 0xFFEE8044
    assert by["chuoi-hazard-fwd-1"]["cycles"] < by["chuoi-hazard-fwd-0"]["cycles"]
    (OUT / "cpu-test-summary.json").write_text(
        json.dumps(dict(all_passed=True, simulator=sim.version, tests=rows), indent=2)
        + "\n",
        encoding="utf-8",
        newline="\n",
    )
    print(f"PASS {len(rows)} CPU program runs")


if __name__ == "__main__":
    try:
        main()
    except (RuntimeError, AssertionError, ValueError) as e:
        print("FAIL:", e, file=sys.stderr)
        sys.exit(1)
