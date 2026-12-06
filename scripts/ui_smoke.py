"""Optional UI verification. Requires Playwright + a Chromium executable.
Not needed to run the product; install only in a development/test environment.
"""

from pathlib import Path
import argparse
import json
import hashlib
from datetime import datetime, timezone
from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser()
parser.add_argument("--chromium", default="/usr/bin/chromium")
parser.add_argument("--screenshots", default=str(ROOT / "build" / "ui"))
args = parser.parse_args()
out = Path(args.screenshots)
out.mkdir(parents=True, exist_ok=True)
errors = []
checks = []
with sync_playwright() as p:
    browser = p.chromium.launch(
        executable_path=args.chromium, headless=True, args=["--no-sandbox"]
    )
    page = browser.new_page(
        viewport={"width": 1440, "height": 1000}, device_scale_factor=1
    )
    page.on("pageerror", lambda e: errors.append(str(e)))
    page.goto((ROOT / "demo" / "index.html").as_uri())
    assert page.locator("#total-tests").inner_text() == "64"
    assert page.locator(".stage").count() == 5
    for name in ["chuoi-hazard", "tong-mang", "ghi-tung-byte"]:
        page.select_option("#program", name)
        for forwarding in ["0", "1"]:
            page.select_option("#forwarding", forwarding)
            page.click("#finish")
            regs = page.locator("#registers .reg").all_text_contents()
            assert len(regs) == 32
            if name == "chuoi-hazard":
                assert regs[11].endswith("0000002a")
            elif name == "tong-mang":
                assert regs[5].endswith("00000024")
            else:
                assert regs[8].endswith("ffee8044")
            page.click("#start")
            page.click("#next")
            assert "Chu kỳ 1 /" in page.locator("#cycle-label").inner_text()
            checks.append(f"{name}: forwarding={forwarding}, step + final registers")
    page.select_option("#program", "chuoi-hazard")
    page.select_option("#forwarding", "1")
    page.click("[data-event=data_stall]")
    assert "LOAD-USE" in page.locator("#state-badges").inner_text()
    page.screenshot(path=str(out / "pipeline.png"), full_page=True)
    page.click("[data-event=flush]")
    assert "FLUSH" in page.locator("#state-badges").inner_text()
    page.click("#play")
    page.wait_for_timeout(350)
    page.click("#play")
    checks.append("load-use / flush event navigation + playback")
    page.click("#tab-cache")
    assert page.locator(".chart").count() == 4
    assert page.locator("#benchmark-table tr").count() == 11
    with page.expect_download() as download:
        page.click("#export-csv")
    download.value.save_as(out / "export.csv")
    assert len((out / "export.csv").read_text(encoding="utf-8").splitlines()) == 12
    page.screenshot(path=str(out / "cache.png"), full_page=True)
    checks.append("four benchmark charts, eleven rows, CSV download")
    page.click("#tab-proof")
    with page.expect_download() as download:
        page.click("#export-json")
    download.value.save_as(out / "export.json")
    assert json.loads((out / "export.json").read_text(encoding="utf-8"))["validation"][
        "all_passed"
    ]
    assert page.locator("#verification-counts .verify-card").count() == 3
    page.screenshot(path=str(out / "verification.png"), full_page=True)
    checks.append("verification provenance + JSON download")
    page.set_viewport_size({"width": 390, "height": 844})
    page.click("#tab-pipeline")
    page.screenshot(path=str(out / "mobile.png"), full_page=True)
    assert page.evaluate("document.documentElement.scrollWidth <= innerWidth")
    page.click("#tab-cache")
    assert page.evaluate("document.documentElement.scrollWidth <= innerWidth")
    checks.append("390px mobile layout without page overflow")
    assert not errors, errors
    report = dict(
        verified_at=datetime.now(timezone.utc).isoformat(),
        html_sha256=hashlib.sha256(
            (ROOT / "demo" / "index.html").read_bytes()
        ).hexdigest(),
        passed=True,
        browser=browser.version,
        offline=True,
        checks=checks,
        console_errors=errors,
    )
    (ROOT / "results" / "verified" / "ui-check.json").write_text(
        json.dumps(report, indent=2) + "\n", encoding="utf-8", newline="\n"
    )
    print(json.dumps(report, indent=2))
    browser.close()
