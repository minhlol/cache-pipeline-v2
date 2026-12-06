"""Content fingerprints bind results to the design and its verification code."""

from pathlib import Path
import hashlib

ROOT = Path(__file__).resolve().parents[1]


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
