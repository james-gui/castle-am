// An isolated-world content script. Never read or transmit page text or media URLs.
(() => {
  if (window !== window.top || location.protocol !== "https:" || location.port) return;

  let current, minute, timeout, generation = 0;
  function quiet(event) {
    // A feed can try to autoplay while the dialog is covering it.
    if (current && event.target instanceof HTMLMediaElement) event.target.pause();
  }

  function clear() {
    if (!current) return;
    document.removeEventListener("play", quiet, true);
    current.dialog.close();
    current.host.remove();
    current = null;
  }

  function leave(event) {
    if (!event.isTrusted) return;
    suspend();
    location.replace("about:blank");
  }

  function create() {
    const host = document.createElement("div");
    const root = host.attachShadow({ mode: "closed" });
    const css = new CSSStyleSheet();
    css.replaceSync(`
      :host { all:initial!important }
      dialog { background:#090b0d;color:#f6f7f8;position:fixed;inset:0;width:100%;height:100dvh;
        max-width:none;max-height:none;margin:0;padding:0;border:0;overflow:auto;overscroll-behavior:contain;
        font:16px/1.5 -apple-system,system-ui,sans-serif;color-scheme:dark;-webkit-text-size-adjust:100% }
      dialog::backdrop { background:#090b0d }
      main { box-sizing:border-box;min-height:100%;max-width:460px;margin:auto;display:flex;
        flex-direction:column;justify-content:space-between;gap:32px;text-align:center;padding:24px;
        padding-top:max(24px,env(safe-area-inset-top));padding-bottom:max(18px,env(safe-area-inset-bottom)) }
      header { display:flex;align-items:center;font-size:23px;font-weight:700;letter-spacing:-1px }
      header svg { width:22px;margin-right:7px }
      header span { color:#62eeb3;font-size:11px;letter-spacing:0;margin:-8px 0 0 4px }
      section svg { width:110px;margin-bottom:16px }
      h1 { margin:0;font-size:clamp(28px,8.5vw,36px);line-height:1.1;letter-spacing:-1.25px;text-wrap:balance }
      p { max-width:295px;margin:14px auto 0;color:#bec5ca;text-wrap:pretty }
      small { display:block;margin-top:22px;color:#99a3ae;font-size:13px }
      a,button { display:block;width:100%;font:600 17px/1.35 -apple-system,system-ui,sans-serif;
        text-decoration:none;border:0;background:#62eeb3;color:#081d14;box-sizing:border-box;
        padding:15px 12px;border-radius:28px;cursor:pointer;touch-action:manipulation }
      button { margin-top:5px;color:#bec5ca;background:transparent;font-size:15px;font-weight:500 }
      :focus-visible { outline:2px solid white;outline-offset:3px }
      @media(max-height:500px) { section svg { display:none } main { gap:16px } }
    `);
    root.adoptedStyleSheets = [css];
    const dialog = document.createElement("dialog");
    dialog.setAttribute("aria-labelledby", "heading");
    dialog.setAttribute("aria-describedby", "detail");
    // All markup is static. The ticket stays inside the closed shadow tree.
    dialog.innerHTML = `
      <main>
        <header><svg aria-hidden="true" viewBox="0 0 100 94">
          <path fill="#62eeb3" d="M0 0h25v24h13V0h24v24h13V0h25v94H68V68C68 44 32 44 32 68V94H0Z"/>
        </svg>Castle<span>AM</span></header>
        <section>
          <svg aria-hidden="true" viewBox="0 0 112 86" stroke="#62eeb3" stroke-width="3.5"
              stroke-linecap="round" fill="none">
            <path d="M12 61H100M26 61a30 30 0 1 1 60 0M56 10v9M24 24l7 7M88 24l-7 7M31 74h50"/>
          </svg>
          <h1 id="heading"></h1>
          <p id="detail">Finish one portfolio update in Castle AM. Your selected sites will open as usual for the rest of today.</p>
          <small></small>
        </section>
        <footer>
          <a target="_self" rel="noreferrer" referrerpolicy="no-referrer" autofocus></a>
          <button type="button">Leave page</button>
        </footer>
      </main>`;
    const link = dialog.querySelector("a");
    link.addEventListener("click", event => {
      if (!event.isTrusted || !link.hasAttribute("href")) event.preventDefault();
    });
    dialog.querySelector("button").addEventListener("click", leave);
    dialog.addEventListener("cancel", leave);
    dialog.querySelector("small").textContent = "Paused in Safari · " + location.hostname;
    root.append(dialog);
    return { host, dialog, link };
  }

  function update(result) {
    if (result?.active !== true) return clear();
    if (!current) {
      current = create();
      document.addEventListener("play", quiet, true);
      for (const media of document.querySelectorAll("video, audio")) {
        if (!media.paused) media.pause();
      }
    }
    const { host, dialog, link } = current;
    dialog.querySelector("h1").textContent = result.resume ? "Pick up where you left off." : "Before you scroll.";
    link.textContent = result.resume ? "Resume brief" : "Watch brief";
    link.href = result.url;
    link.removeAttribute("aria-disabled");
    if (!host.isConnected) document.documentElement.append(host);
    if (!dialog.open) dialog.showModal();
  }

  function suspend(keepCover = false) {
    ++generation;
    clearTimeout(minute);
    clearTimeout(timeout);
    // Keep an active cover in the app switcher. A foreground check must
    // refresh the link before the user can launch Castle from this tab.
    if (keepCover && current) {
      current.link.removeAttribute("href");
      current.link.setAttribute("aria-disabled", "true");
    } else {
      clear();
    }
  }

  function check() {
    if (document.hidden) return suspend(true);
    const request = ++generation;
    clearTimeout(minute);
    clearTimeout(timeout);
    // Native windows use wall-clock minutes. Native state is authoritative on every check.
    minute = setTimeout(check, 60050 - Date.now() % 60000);
    timeout = setTimeout(() => {
      if (request === generation) {
        ++generation;
        clear();
      }
    }, 3500);
    try {
      browser.runtime.sendMessage({ kind: "check", host: location.hostname }, response => {
        if (request !== generation) return;
        clearTimeout(timeout);
        try {
          update(browser.runtime.lastError ? null : response);
        } catch { clear(); }
      });
    } catch { suspend(); }
  }

  window.addEventListener("pageshow", check);
  window.addEventListener("pagehide", event => suspend(event.persisted));
  window.addEventListener("focus", check);
  document.addEventListener("visibilitychange", check);
  if (document.documentElement) check();
  else document.addEventListener("DOMContentLoaded", check, { once: true });
})();
