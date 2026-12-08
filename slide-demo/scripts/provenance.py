"""Content fingerprints bind results to the design and its verification code."""

from pathlib import Path
import hashlib

ROOT = Path(__file__).resolve().parents[1]

# Generated text outputs. The simulator opens its files in C text mode, which turns
# every "\n" into "\r\n" on Windows, so a run there would rewrite tracked results with
# CRLF. These files are rewritten to LF after each run to keep a Windows run identical
# to the committed blobs.
TEXT_OUTPUTS = ("REPORT-VI.md", "REPORT.md", "results.md", "demo/index.html")


def normalize_outputs():
    """Rewrite generated text outputs with LF line endings. Returns the count changed."""
    paths = sorted((ROOT / "results" / "verified").glob("*"))
    paths += [ROOT / name for name in TEXT_OUTPUTS]
    changed = 0
    for path in paths:
        if not path.is_file() or path.suffix == ".vcd":
            continue
        data = path.read_bytes()
        if b"\r\n" in data:
            path.write_bytes(data.replace(b"\r\n", b"\n"))
            changed += 1
    return changed


def source_fingerprint():
    files = []
    for directory, pattern in [
        ("rtl", "*.sv"),
        ("tests", "*.sv"),
        ("tests", "*.py"),
        ("model", "*.py"),
        ("programs", "*.s"),
        ("trace", "*.trace"),
    ]:
        files.extend((ROOT / directory).rglob(pattern))
    files.extend(
        ROOT / "scripts" / name
        for name in ["verify.py", "verify_cpu.py", "benchmark.py", "provenance.py"]
    )
    files.append(ROOT / "run.py")
    hashes = {
        p.relative_to(ROOT).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
        for p in sorted(set(files))
    }
    digest = hashlib.sha256(
        "".join(f"{p}:{h}\n" for p, h in sorted(hashes.items())).encode()
    ).hexdigest()
    return {"sha256": digest, "files": hashes}
