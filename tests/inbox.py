"""Run the packaged iOS surface offline. Supply WEBKIT and CHROMIUM paths if needed."""
from pathlib import Path
import os
import sys
from playwright.sync_api import sync_playwright

root = Path(__file__).resolve().parents[1]
with sync_playwright() as pw:
    for engine in sys.argv[1:] or ["webkit", "chromium"]:
        browser = getattr(pw, engine).launch(executable_path=os.getenv(engine.upper()))
        page = browser.new_page(is_mobile=True, has_touch=True, viewport={"width": 390, "height": 844})
        page.context.set_offline(True)
        page.set_default_timeout(10000)
        errors, network = [], []
        page.on("pageerror", lambda err: errors.append(str(err)))
        page.on("request", lambda r: network.append(r.url) if r.url.startswith("http") else None)
        page.goto((root / "ios/App/Reels.html").as_uri())
        ev = page.evaluate

        def wait(expr):
            for _ in range(100):
                if ev(expr):
                    return
                page.wait_for_timeout(80)
            raise AssertionError((expr,errors))

        def act(value):
            page.locator(f'[data-act="{value}"]').first.tap()

        def snap(label):
            if os.getenv("AUDIT"):
                page.wait_for_timeout(350)
                page.screenshot(path=Path(os.environ["AUDIT"]) / (engine + "-" + label + ".png"))

        wait("document.fonts.status=='loaded'")
        assert ev("film.a.n===8 && film.a.end.toFixed(2)==='10153.75'")
        snap("home")
        act("inbox")
        snap("inbox")
        act("add")
        page.fill("#link", "https://instagram.com.example.net/reel/abc")
        act("link")
        assert "valid" in page.inner_text(".alert")
        page.fill("#link", "Look https://www.instagram.com/reel/AbC0_-/??igsh=tracking")
        act("link")
        act("look-ice")
        act("save")
        assert ev("style.key==='ice' && !JSON.stringify(refs).includes('tracking')")
        page.reload()
        wait("style.key==='ice'")
        act("inbox")
        act("edit-0")
        act("delete")
        assert ev("style.count===0")
        for sample, speed in [("rush", 1.15), ("dusk", 0.92)]:
            if sample=="rush":
                act("sample-rush")
                act("read-rush")
            else:
                act("add")
                page.set_input_files("#movie",root / "mobile/samples/dusk.mp4")
            page.wait_for_selector('[data-act="save"]')
            print(engine, sample, ev("editing"),flush=True)
            snap("edit-"+sample)
            act("save")
            assert ev("style.speed") == speed
            act("play")
            wait("elapsed() > 0.3")
            act("next")
            wait("elapsed() > film.chapters[1].start+0.6")
            snap("playing-"+sample)
            before = ev("elapsed()")
            act("compare")
            wait("isPlaying && film.style.speed===1")
            assert ev("elapsed()")>=before
            assert ev("film.a.end.toFixed(2)==='10153.75'")
            act("stop")
            page.locator("[data-toggle]").first.uncheck()
        assert ev("!style.count")
        message = [{"link":"https://instagram.com/reel/sample_id/", "look":"ice", "id":"a"},
                   {"stats":{"warm":19,"cool":38,"chroma":108,"change":0.24},"id":"b"}]
        assert ev("items=>acceptShares(items)",message)==["a","b"]
        assert ev("items=>acceptShares(items)",message)==["a","b"]
        assert ev("refs.length===4 && style.count===2 && style.key==='rush'")
        snap("mix")
        act("book")
        for day in ["fri","tue","thu","week"]:
            page.select_option("#period",day)
            assert ev("film.a.n===8 && film.seconds<=42")
            for idx in range(8):
                act("stock-"+str(idx))
                assert "position ended" in page.inner_text("#panel")
                act("close")
        for w,h in [(320,568),(375,667),(390,844),(430,932),(1024,768)]:
            page.set_viewport_size({"width":w,"height":h})
            for tab in ["home","inbox","book"]:
                act(tab)
                assert ev("main.scrollWidth<=main.clientWidth+1"), (w,tab)
        print(engine, "errors", errors, "outgoing requests",network,flush=True)
        assert not errors and not network
        browser.close()
