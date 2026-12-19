"""Offline DOM test. Safari's message transport is stubbed. Uses the same Playwright as tests/browser.py."""

import os
from pathlib import Path
from playwright.sync_api import sync_playwright

script = Path(__file__).resolve().parents[2] / "ios/Focus/Safari/gate.js"
address = "https://news.ycombinator.com/comments?id=private"
ticket = "castlefocus://watch?ticket=AA583034-DAA6-4304-831F-EAE1705DBD3F"
active = {"active": True, "resume": False, "url": ticket}
# Capture only the test's own closed root. Keep the production script unchanged.
setup = """
const attach = Element.prototype.attachShadow;
Element.prototype.attachShadow = function(options) {
  return window.testRoot = attach.call(this, options);
};
window.part = name => testRoot.querySelector(name);
window.mounted = () => !!window.testRoot?.host.isConnected;
window.calls = [];
window.pending = [];
window.respond = result => pending.pop()(result);
window.browser = {runtime: { sendMessage(message, callback) {
  calls.push(message); pending.push(callback);
} }};
window.fire = name => window.dispatchEvent(new Event(name));
window.hidden = value => {
  Object.defineProperty(document, 'hidden', { value, configurable: true });
  document.dispatchEvent(new Event('visibilitychange'));
};
window.point = name => {
  const box = part(name).getBoundingClientRect();
  return [box.x + box.width/2, box.y + box.height/2];
};
const timers = new Map();
const Date = { now: () => 19000 };
const setTimeout = (fn, delay) => { timers.set(delay, fn); return delay; };
const clearTimeout = delay => timers.delete(delay);
window.tick = ms => timers.get(ms)();
"""

with sync_playwright() as playwright:
    browser = playwright.chromium.launch(headless=True, executable_path=os.getenv("CHROMIUM") or None)
    page = browser.new_page(viewport={"width": 390, "height": 844}, is_mobile=True, has_touch=True, offline=True)
    errors, requests = [], []
    page.on("pageerror", lambda error: errors.append(str(error)))
    page.on("request", lambda request: requests.append(request.url))
    html = '<meta name="viewport" content="width=device-width,initial-scale=1"><p>Private content</p>'
    page.route("**/*", lambda route: route.fulfill(content_type="text/html", body=html))
    page.add_init_script("(() => {" + setup + script.read_text() + "})();")
    page.goto(address)
    ev = page.evaluate
    assert ev("calls.length && !mounted()")
    ev("respond({active:false})")
    assert ev("!mounted() && document.body.innerText === 'Private content'")
    ev("""() => {
      window.pauses = 0;
      const player = document.createElement('video');
      Object.defineProperty(player, 'paused', {value: false});
      player.pause = () => ++window.pauses;
      document.body.append(player);
      window.attemptPlayback = () => player.dispatchEvent(new Event('play'));
    }""")
    ev("tick(41050)")
    ev("respond", active)
    assert ev("pauses") == 1
    ev("attemptPlayback()")
    assert ev("pauses") == 2
    assert ev("mounted() && part('dialog').matches(':modal') && !testRoot.host.shadowRoot")
    assert ev("part('a').textContent") == "Watch brief"
    assert ev("part('a').href") == ticket
    assert ev("!document.documentElement.outerHTML.includes('ticket=')")
    assert ev("part('dialog').getBoundingClientRect().height === innerHeight")
    if os.getenv("AUDIT"):
        page.screenshot(path=Path(os.environ["AUDIT"]) / "castle-safari-offline.png")
    # Capture the default action before navigation. Never invoke a real custom URL handler.
    ev("""() => {
      window.actions = [];
      part('a').addEventListener('click', event => {
        actions.push([event.isTrusted, event.defaultPrevented]);
        event.preventDefault();
      });
      part('a').click();
    }""")
    page.touchscreen.tap(*ev("point('a')"))
    assert ev("actions") == [[False, True], [True, False]]
    ev("fire('focus')")
    ev("respond", {**active, "resume": True})
    assert ev("part('a').textContent") == "Resume brief"
    ev("fire('focus'); hidden(true)")
    ev("respond", active)
    assert ev("mounted() && part('dialog').matches(':modal')")
    assert ev("!part('a').hasAttribute('href') && part('a').getAttribute('aria-disabled') === 'true'")
    ev("hidden(false)")
    page.touchscreen.tap(*ev("point('a')"))
    assert ev("actions.at(-1)") == [True, True]
    ev("respond", active)
    assert ev("mounted() && part('a').hasAttribute('href') && !part('a').hasAttribute('aria-disabled')")
    ev("tick(41050); tick(3500)")
    ev("respond", active)
    assert not ev("mounted()")
    ev("attemptPlayback()")
    assert ev("pauses") == 2
    ev("fire('pageshow')")
    ev("respond", active)
    ev("window.dispatchEvent(new PageTransitionEvent('pagehide', {persisted:true}))")
    assert ev("mounted() && !part('a').hasAttribute('href')")
    ev("fire('pageshow')")
    ev("respond", active)
    ev("fire('focus'); respond({active:false})")
    assert not ev("mounted()")
    ev("fire('pageshow')")
    ev("respond", active)
    ev("fire('pagehide')")
    assert not ev("mounted()")
    ev("fire('pageshow')")
    ev("respond", active)
    assert all(call == {"kind": "check", "host": "news.ycombinator.com"} for call in ev("calls"))
    assert requests == [address]
    page.touchscreen.tap(*ev("point('button')"))
    page.wait_for_url("about:blank", timeout=2500)
    assert not errors, errors
    browser.close()
    print("Offline dialog, media, app switcher, resume, time boundary, stale replies, cleanup and leave passed")
