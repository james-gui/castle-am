"""Local session test. Binds only 127.0.0.1. Never visits the Instagram link."""

import os
import subprocess
import sys
import urllib.error
import urllib.request
from pathlib import Path
from urllib.parse import urlparse

from playwright.sync_api import sync_playwright

root = Path(__file__).resolve().parents[1]
audit = os.getenv("AUDIT")
process = subprocess.Popen(
    [sys.executable, "-u", "tools/phone.py", "--anytime"],
    stdout=subprocess.PIPE,
    cwd=root,
    text=True,
)
try:
    url = next(line.strip() for line in process.stdout if line.startswith("http://127.0.0.1:"))

    def get(path, headers=None):
        return urllib.request.urlopen(urllib.request.Request(path, headers=headers or {}), timeout=5)

    for path in [
        "/",
        url + "src/app.js",
        url + "../assets",
        url + "%2e%2e%2f",
        url + "index.html",
        url + "watch/more",
    ]:
        try:
            get(urlparse(url)._replace(path=path).geturl() if path == "/" else path)
            assert False, path
        except urllib.error.HTTPError as e:
            assert e.code == 404
    assert (
        get(url + "broad.mp4", {"Range": "bytes=0-30"}).read()
        == (root / "media/broad.mp4").read_bytes()[:31]
    )
    with sync_playwright() as p:
        for engine in ("webkit", "chromium"):
            b = getattr(p, engine).launch(executable_path=os.getenv(engine.upper()) or None)
            page = b.new_page(is_mobile=True, has_touch=True, viewport={"width": 390, "height": 844})
            page.set_default_timeout(10000)
            errors = []
            page.on("pageerror", lambda exc, errors=errors: errors.append(str(exc)))
            page.goto(url)

            def shot(label, page=page, engine=engine):
                if audit:
                    page.screenshot(
                        path=Path(audit) / (engine + "-" + label + ".png"), full_page=True
                    )

            shot("join")
            page.locator("a.main").tap()
            page.locator('[data-act="inbox"]').first.tap()
            page.locator('[data-act="sample-rush"]').tap()
            page.locator('[data-act="read-rush"]').tap()
            page.locator('[data-act="save"]').tap()
            page.locator('[data-act="play"]').first.wait_for()
            page.goto(url)
            page.locator('a[href="studio"]').tap()
            page.locator("#hit").tap()
            page.wait_for_function("audioEl.currentTime>0.10")
            page.goto(url)
            if engine == "webkit":
                page.locator("#check").tap()
                page.wait_for_url(url + "watch")
            else:
                page.goto(url + "watch")
            page.wait_for_function("el.currentTime>0.1")
            shot("watch")
            page.locator("#sound").tap()
            assert page.evaluate("!el.muted")
            page.locator("#next").tap()
            page.wait_for_function("el.currentTime>.25&&id===1")
            assert page.evaluate("el.src").endswith("broad.mp4")
            shot("watch2")
            page.evaluate("el.currentTime=el.duration-.4")
            page.wait_for_function("!q('#end').hidden")
            shot("watch3")
            for index, label in enumerate(["quick", "tuesday", "amazon"]):
                page.locator("#next").tap()
                page.wait_for_function("el.currentTime>.18&&id===" + str((index + 2) % 4))
                assert page.evaluate("el.src").endswith(label + ".mp4")
            page.goto(url)
            page.locator("#check").tap()
            page.wait_for_function(
                "document.querySelector('#result').textContent.includes('Pass through')"
            )
            assert not errors, errors
            print(engine, "private session, media playback, clip switch and gate checks passed")
            b.close()
finally:
    process.terminate()
    process.wait(timeout=5)
