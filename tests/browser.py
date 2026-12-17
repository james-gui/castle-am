"""Exercise the built, disconnected product using Chromium desktop or WebKit mobile."""

import os
import sys
from pathlib import Path

from playwright.sync_api import sync_playwright

root = Path(__file__).resolve().parents[1]
screens = Path(os.environ["AUDIT"]) if os.environ.get("AUDIT") else None
engine = sys.argv[1] if len(sys.argv) > 1 else "chromium"
app = Path(sys.argv[2]).resolve() if len(sys.argv) > 2 else root / "index.html"
with sync_playwright() as p:
    mobile = engine == "webkit"
    engine_bin = os.getenv(engine.upper())
    b = getattr(p, engine).launch(executable_path=engine_bin or None)
    context = b.new_context(
        viewport={"width": 390 if mobile else 1366, "height": 844 if mobile else 814},
        is_mobile=mobile,
        has_touch=mobile,
        accept_downloads=True,
    )
    context.set_offline(True)
    page = context.new_page()
    errors = []
    req = []

    def onerror(e):
        errors.append(str(e))
        print("JS ERROR", str(e), flush=True)

    page.on("pageerror", onerror)
    page.on("request", lambda r: req.append(r.url) if r.url.startswith(("http:", "https:")) else None)
    page.on(
        "console",
        lambda m: print("Console error", m.text[:300], flush=True) if m.type == "error" else None,
    )
    page.set_default_timeout(6500)
    ev = page.evaluate

    def screenshot(name):
        if screens:
            page.screenshot(path=screens / (engine + "-" + name + ".png"), full_page=True)

    def click(selector):
        node = page.locator(selector).first
        if mobile:
            node.tap()
        else:
            node.click()

    def act(action):
        click('[data-act="' + action + '"]')

    def wait(expr):
        page.wait_for_function(expr)

    def tab(n):
        click(".tab:nth-child(" + str(n) + ")")

    def check(txt):
        assert txt in page.locator("body").inner_text(), txt

    def choose_action(name, i):
        click('[data-act="' + name + '"][data-i="' + str(i) + '"]')

    def key(name, k):
        click('[data-act="' + name + '"][data-key="' + k + '"]')

    def close():
        act("close")
        wait("!document.querySelector('dialog').open")

    def current():
        return ev("film.chapters.map(c=>c.id)")

    def surface():
        assert ev("document.documentElement.scrollWidth<=innerWidth+1")
        assert ev(
            "Array.from(document.querySelectorAll('#controls,#phone,#workspace')).every(el=>el.getBoundingClientRect().left>-1&&el.getBoundingClientRect().right<innerWidth+1)"
        )
        assert not errors, errors

    page.goto(app.as_uri())
    wait('typeof film!=="undefined"&&!!film&&!preparing&&!!player')
    surface()
    assert current() == ["OPEN", "AMZN", "END"]
    assert ev("film.a.end.toFixed(2)") == "10445.89"
    screenshot("start")
    click("#hit")
    wait("playing&&audioEl.currentTime>.23")
    assert not ev("audioEl.muted")
    click("#mute")
    assert ev("audioEl.muted")
    click("#mute")
    click("#cc")
    assert not ev("captions")
    click("#cc")
    click("#hit")
    wait("!playing&&audioEl.paused")
    click("#expand")
    assert ev("document.body.classList.contains('expanded')")
    click("#expand")
    act("next")
    wait("playing&&Film.at(film,pos).id==='AMZN'")
    ev("seek(16.3,false)")
    screenshot("amazon")
    ev("seek(21,false)")
    screenshot("profit")
    area = page.locator("#hit").bounding_box()
    x = area["x"] + area["width"] * 0.5
    y = area["y"] + area["height"] * 0.7
    page.mouse.move(x, y)
    page.mouse.down()
    page.mouse.move(x, y - 125, steps=6)
    page.mouse.up()
    wait("Film.at(film,pos).id==='END'")
    ev("audioEl.currentTime=film.seconds-.25")
    wait("stopped&&audioEl.paused")
    screenshot("done")
    click(".finished [data-act=toggle]")
    wait("playing&&pos<2")
    act("read")
    wait("!playing")
    assert ev("document.querySelectorAll('.sentence').length===film.cues.length")
    click(".sentence:nth-last-of-type(2)")
    wait("playing&&pos>1")
    act("tune")
    choose_action("rate", 0)
    act("music")
    act("cc")
    close()
    assert ev("rates[rateIndex]===.85&&!music&&!captions")
    act("tune")
    choose_action("rate", 1)
    act("music")
    act("cc")
    close()
    act("cut")
    wait("mode==='quick'&&film.seconds<20&&!preparing")
    act("cut")
    wait("mode==='auto'&&film.seconds>27&&!preparing")
    act("period")
    key("date", "tue")
    assert current() == ["OPEN", "WORK", "DEAL", "END"]
    screenshot("tue")
    act("period")
    key("date", "thu")
    assert current() == ["OPEN", "PRICE", "GOOGL", "MSFT", "END"]
    act("period")
    key("date", "fri")
    choose_action("fact", 1)
    assert ev("document.querySelector('.evidence a').href").startswith("https://www.sec.gov")
    assert "11.434" in page.locator("dialog").inner_text()
    close()
    choose_action("pick", 1)
    wait("film.a.n===100&&!preparing")
    surface()
    screenshot("hundred")
    assert current() == ["OPEN", "AMZN", "META", "CMG", "END"]
    act("why")
    assert "97 remaining holdings" in page.locator("dialog").inner_text()
    screenshot("why")
    act("impactList")
    assert page.locator(".holding").count() == 100
    assert ev("document.querySelector('.holding').dataset.key") == "AMZN"
    click("#hasNews")
    assert page.locator(".holding").count() == 11
    page.fill("#find", "Chipotle")
    assert page.locator(".holding").count() == 1
    click(".holding")
    assert "84 company-owned" in page.locator("dialog").inner_text()
    act("againBook")
    assert page.locator(".holding").count() == 1
    close()
    choose_action("seekCh", 2)
    wait("playing&&pos>14")
    click("#tinyPlay")
    ev("seek(22.77,false)")
    screenshot("meta")
    act("edit")
    act("clear")
    assert page.locator("#build").is_disabled()
    page.fill("#bookInput", "NEW123,100\nMSFT,500")
    assert page.locator("#build").is_disabled()
    assert "No replay" in page.locator("#bookCheck").inner_text()
    page.set_input_files(
        "#csv",
        {
            "name": "demo.csv",
            "mimeType": "text/csv",
            "buffer": b"Ticker,USD\nGOOGL,200\nMSFT,1000\nAMZN,700\nAMZN,200\nCASH,960",
        },
    )
    wait("document.querySelector('#bookCheck').textContent.includes('3,060')")
    page.select_option("#when", "fri")
    screenshot("custom")
    act("apply")
    wait("index===-1&&film.a.start===3060&&!preparing")
    assert "3060" not in page.url
    assert not ev('film.cues.some(c=>c.actual.includes("$446"))')
    assert ev("film.a.rows.length===4")
    click("#hit")
    wait("playing&&audioEl.currentTime>.1")
    click("#hit")
    act("edit")
    page.fill("#bookInput", "CASH,1000")
    act("apply")
    assert current() == ["OPEN", "END"]
    key("view", "morning")
    click(".instagram")
    assert "No matching" in page.locator("#phone").inner_text()
    choose_action("pick", 0)
    wait("!preparing")
    screenshot("morning")
    click(".instagram")
    wait("page==='watch'&&playing")
    act("skip")
    wait("page==='social'")
    act("back")
    click(".instagram")
    assert "already" in page.locator("#phone").inner_text()
    act("resetGate")
    choose_action("clock", 14)
    click(".instagram")
    assert "Outside" in page.locator("#phone").inner_text()
    act("resetGate")
    act("gate")
    click(".instagram")
    assert "turned off" in page.locator("#phone").inner_text()
    act("resetGate")
    key("view", "messages")
    screenshot("message")
    click(".bubble")
    wait("playing&&audioEl.currentTime>.1")
    act("back")
    assert page.locator(".bubble").count() == 1
    key("view", "reel")
    act("experiment")
    act("textArm")
    act("quiz")
    click("input[name=q0]")
    click("input[name=q1]")
    act("result")
    assert "of 2 correct" in page.locator("dialog").inner_text()
    close()
    act("experiment")
    act("videoArm")
    wait("audioEl.currentTime>.12")
    act("quiz")
    close()
    assert ev("audioEl.paused")
    for i in range(6):
        act("edit")
        choose_action("load", i)
        act("apply")
        wait("!preparing")
        surface()
        assert ev("index") == i
    choose_action("pick", 0)
    act("cut")
    wait("!preparing")
    act("export")
    if os.environ.get("SAVE_VIDEO"):
        act("encode")
        page.wait_for_selector("#exportbody a, #exportbody p", timeout=180000)
        assert page.locator("#exportbody a").count(), page.locator("#exportbody").inner_text()
        screenshot("mp4")
        with page.expect_download() as dl:
            click("#exportbody a")
        dl.value.save_as(os.environ["SAVE_VIDEO"])
    close()
    surface()
    assert not req, req
    print(
        engine,
        "verified portfolio edits, audio, captions, dates, watch controls, local delivery demos, source details, return math, study and export dialog",
    )
    b.close()
