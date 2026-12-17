'use strict';
const $ = (q, root = document) => root.querySelector(q);
const $$ = (q, root = document) => [...root.querySelectorAll(q)];
const esc = (s) =>
  String(s).replace(
    /[&<>"']/g,
    (k) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[k],
  );
const btn = (act, label, cls = '', extra = '') =>
  '<button type="button" data-act="' +
  act +
  '" class="' +
  cls +
  '" ' +
  extra +
  '>' +
  label +
  '</button>';
const tool = (act, icon, label, size = 20, cls = '', extra = '') =>
  btn(act, ic(icon, size), cls, 'aria-label="' + esc(label) + '" title="' + esc(label) + '" ' + extra);
const link = (url, label) =>
  '<a target="_blank" href="' +
  esc(url) +
  '" rel="noopener noreferrer">' +
  label +
  ic('ArrowUpRight', 14) +
  '</a>';
const clock = (n) => Math.floor(n / 60) + ':' + String(Math.floor(n % 60)).padStart(2, '0');
const chip = (d, html, cls = '') =>
  '<span class="' +
  (Math.abs(d) < 0.005 ? 'flat' : d > 0 ? 'plus' : 'minus') +
  ' ' +
  cls +
  '">' +
  html +
  '</span>';
const itemIcon = (r, size = 38) =>
  '<canvas width="120" height="120" class="icon" style="width:' +
  size +
  'px;height:' +
  size +
  'px" data-symbol="' +
  esc(r.id || r) +
  '" aria-hidden="true"></canvas>';
const tabs = [
  ['reel', 'Film', 'Your reel'],
  ['messages', 'MessageCircle', 'iMessage'],
  ['morning', 'Sunrise', 'First Open'],
];
const params = new URLSearchParams(location.hash.slice(1)),
  initial = Number(params.get('basket'));
let index = BASKETS[initial] ? initial : 0,
  portfolio = BASKETS[index].holdings;
let period = Object.hasOwn(intervals, params.get('day')) ? params.get('day') : BASKETS[index].date;
let view = tabs.some((t) => t[0] === params.get('view')) ? params.get('view') : 'reel',
  mode = params.get('length') === 'quick' ? 'quick' : 'auto';
let film,
  page = 'cover',
  timer,
  player,
  lastLink,
  focusSeen = false,
  gateHour = 7,
  gateOn = true,
  frameNumber,
  toastTimer;
let pos = 0,
  started = false,
  stopped = false,
  playing = false,
  muted = false,
  music = true,
  captions = true,
  rateIndex = 1,
  preparing = false;
let url = '',
  generation = 0,
  lastChapter = -1,
  dragging = false,
  wasPlaying = false,
  timeWhenDown = null;
let settings = { mode: 'book', sort: 'size', filter: '', newsOnly: false };
const audioEl = new Audio();
audioEl.preload = 'auto';
audioEl.preservesPitch = true;
const rates = [0.85, 1, 1.15, 1.3];
function tell(s) {
  clearTimeout(toastTimer);
  $('#toast').textContent = s;
  $('#toast').classList.add('show');
  toastTimer = setTimeout(() => $('#toast').classList.remove('show'), 3200);
}
function paintIcons(root = document) {
  $$('[data-symbol]', root).forEach((c) => Film.icon(c.getContext('2d'), c.dataset.symbol));
  $$('[data-poster]', root).forEach((c) => Film.poster(c.getContext('2d'), film));
}
function mobile() {
  return matchMedia('(max-width:780px)').matches;
}
function updateLink() {
  let hash = new URLSearchParams();
  if (index > 0) hash.set('basket', index);
  if (period !== BASKETS[Math.max(0, index)].date) hash.set('day', period);
  if (view !== 'reel') hash.set('view', view);
  if (mode === 'quick') hash.set('length', 'quick');
  try {
    history.replaceState(null, '', location.href.split('#')[0] + (hash.size ? '#' + hash : ''));
  } catch {}
}
function transform(next, dates, cap = mode, source) {
  const mix = next < 0 ? source : BASKETS[next].holdings;
  // Validate and assemble before replacing the current cut.
  const render = makeFilm(mix, dates, cap);
  halt(true);
  index = next;
  portfolio = render.a.book;
  period = dates;
  mode = cap;
  film = render;
  focusSeen = false;
  page = 'cover';
  drawUI();
  makeAudio();
}
function changeView(tab) {
  halt(true);
  view = tab;
  page = 'cover';
  drawUI();
}
function drawUI() {
  updateLink();
  document.body.dataset.view = view;
  $('#nav').innerHTML =
    '<div class="brand">' +
    mark(36) +
    'Castle <i>AM</i></div>' +
    '<nav aria-label="Delivery preview">' +
    tabs
      .map(([id, icon, title]) =>
        btn(
          'view',
          ic(icon, 18) + '<span>' + title + '</span>',
          view === id ? 'on' : '',
          'data-key="' + id + '" aria-pressed="' + (view === id) + '"',
        ),
      )
      .join('') +
    '</nav>' +
    '<div class="uiTools">' +
    tool('method', 'BookOpen', 'How it works', 20, 'circle') +
    btn(
      'export',
      ic('Download', 17) + '<span>Save MP4</span>',
      'solid smallBtn',
      'aria-label="Save MP4"',
    ) +
    '</div>';
  let choices = [0, 1];
  if (index !== 1 && index !== 0) choices.push(index);
  document.body.dataset.chapters = String(film.chapters.length);
  $('#controls').innerHTML =
    '<div class="switcher">' +
    choices
      .map((j) =>
        btn(
          'pick',
          j < 0 ? 'Custom' : BASKETS[j].short,
          index === j ? 'picked' : '',
          'data-i="' + j + '" aria-pressed="' + (j === index) + '"',
        ),
      )
      .join('') +
    '</div>' +
    btn(
      'edit',
      ic('SlidersHorizontal', 17) + '<span>Edit holdings</span>',
      'soft edit',
      'aria-label="Edit holdings"',
    ) +
    btn(
      'period',
      ic('CalendarDays', 17) + '<span>' + film.a.span.date + '</span>' + ic('ChevronDown', 15),
      'soft period',
      'aria-label="Change replay date, ' + film.a.span.date + '"',
    );
  $('#stage').innerHTML =
    '<div class="aura" aria-hidden="true"><div>' +
    skyStar(54) +
    '</div><div>' +
    skyStar(23) +
    '</div><div>' +
    skyStar(37) +
    '</div></div><div id="phone"></div>';
  $('#foot').innerHTML =
    '<span>' +
    ic('Clock3', 15) +
    'Historical replay  ·  Oct 2025  <i></i>  ' +
    (index < 0 ? 'Custom values' : 'Sample holdings') +
    '</span>' +
    '<div>' +
    btn('method', 'How it works ' + ic('ArrowUpRight', 15), 'link') +
    btn('experiment', 'Compare with headlines ' + ic('ArrowUpRight', 15), 'link') +
    '</div>';
  details();
  stage();
  paintIcons();
  if (mobile() && window.scrollY > 145) window.scrollTo(0, 0);
}
function breakdown(f) {
  const rows = f.a.rows,
    shown =
      rows.length <= 4
        ? rows
        : rows
            .slice(0, 3)
            .concat({
              id: 'REST',
              name: 'Other ' + (rows.length - 3),
              weight: sumOf(rows.slice(3), (r) => r.weight),
            });
  const dot = (r) => 'style="--c:' + Film.pal(r.id)[1] + '"';
  let bar =
    '<div class="rail" aria-hidden="true">' +
    shown
      .map((r) => '<i style="background:' + Film.pal(r.id)[1] + ';flex:' + r.weight + ' 1 0%"></i>')
      .join('') +
    '</div>';
  let legend =
    '<div class="legend">' +
    shown
      .map(
        (r) =>
          '<span><i ' +
          dot(r) +
          '></i>' +
          esc(r.id === 'REST' ? r.name : r.code) +
          ' <b>' +
          pct(r.weight) +
          '</b></span>',
      )
      .join('') +
    '</div>';
  return bar + legend;
}
function playCTA() {
  const home = view === 'morning' && page === 'cover';
  const go = home ? 'launch' : view === 'messages' && page === 'cover' ? 'watch' : 'toggle';
  let label = home
    ? 'Open Instagram'
    : playing
      ? 'Pause reel'
      : stopped
        ? 'Play again'
        : started
          ? 'Resume'
          : muted
            ? 'Play muted'
            : 'Play with sound';
  return btn(
    go,
    ic(home ? 'Gram' : playing ? 'Pause' : stopped ? 'RotateCcw' : 'Play', 18, !home && !stopped) +
      '<span>' +
      label +
      '</span>' +
      (home ? '' : '<small>' + clock(Math.round(film.seconds)) + '</small>'),
    'solid play',
    'id="playMain"',
  );
}
function replayList() {
  let f = film,
    alt = mode === 'auto' ? 'quick' : 'auto',
    changed = makeFilm(portfolio, period, alt);
  const swap = btn(
    'cut',
    ic(mode === 'quick' ? 'Layers2' : 'Zap', 14) +
      (mode === 'quick' ? 'Full' : 'Quick') +
      ' · ' +
      clock(Math.round(changed.seconds)),
    'speedCut',
    'title="Switch to the ' + (mode === 'quick' ? 'full' : 'shorter') + ' reel"',
  );
  return (
    '<div class="chapTitle"><h2>' +
    (mode === 'quick' ? 'Quick reel' : 'In this reel') +
    '</h2>' +
    swap +
    btn('why', 'Why these stories? ' + ic('ArrowUpRight', 15), 'link') +
    '</div>' +
    '<div class="chapters">' +
    f.chapters
      .map((ch, i) => {
        let r = ch.row,
          start = i ? ch.start : 0,
          dd = r ? r.delta : f.a.delta;
        let left = r
          ? itemIcon(r, 38)
          : '<span class="symbol ' +
            (i === 0 ? 'lilac' : 'final') +
            '">' +
            ic(i === 0 ? 'PieChart' : 'Wallet', 20) +
            '</span>';
        let title = r
          ? r.issuer === 'GOOGL'
            ? 'Google · Alphabet'
            : r.name
          : ch.id === 'OPEN'
            ? 'Starting mix'
            : 'The bottom line';
        let desc = r
          ? ch.title
          : ch.id === 'OPEN'
            ? dollar(f.a.start, 0) + ' · ' + count(f.a.rows.length, 'holding')
            : f.other.parts.length > 1 && f.a.rows.length > 4
              ? 'Includes ' + f.other.parts.length + ' other holdings'
              : 'All holdings combined';
        let middle =
          '<div class="chapterLabel"><strong>' +
          esc(title) +
          '</strong><small>' +
          esc(desc) +
          '</small></div>';
        let tail =
          r || i ? chip(dd, cash(dd), 'colval') : '<span class="colval">' + pct(100) + '</span>';
        return (
          '<div class="chapter" data-ch="' +
          i +
          '">' +
          btn(
            'seekCh',
            '<time>' + clock(Math.round(start)) + '</time>' + left + middle + tail,
            'chapterJump',
            'data-i="' +
              i +
              '" aria-label="Play ' +
              esc(title) +
              ' at ' +
              clock(Math.round(start)) +
              '"',
          ) +
          tool(
            r ? 'fact' : 'holdings',
            'Info',
            r ? 'Facts and source for ' + r.name : 'Portfolio details',
            17,
            'receipt',
            'data-i="' + i + '"',
          ) +
          '</div>'
        );
      })
      .join('') +
    '</div>'
  );
}
function details() {
  const f = film,
    a = f.a;
  const when = period === 'week' ? 'the week' : a.span.label;
  let title =
    '<div class="dateLine"><i>' +
    ic('Sun', 17) +
    '</i> ' +
    (view === 'messages'
      ? 'MESSAGES ATTACHMENT'
      : view === 'morning'
        ? 'FIRST OPEN'
        : 'YOUR PORTFOLIO') +
    ' <em>·</em> ' +
    (a.span.date + ' 2025').toUpperCase() +
    '</div>';
  let summary =
    '<div class="bigMoney" id="balance">' +
    dollar(a.end, a.end > 9999999 ? 0 : 2) +
    '</div><div class="gain">' +
    chip(
      a.delta,
      ic(a.delta > 0 ? 'ArrowUp' : a.delta < 0 ? 'ArrowDown' : 'Minus', 15) +
        dollar(a.delta) +
        ' <span>(' +
        rate(a.ret) +
        ')</span>',
      'change',
    ) +
    '<span>' +
    (period === 'week' ? 'for the week' : 'on ' + when) +
    '</span></div>';
  let holdings =
    '<section class="alloc"><div><strong>Starting mix</strong>' +
    btn(
      'holdings',
      'See ' +
        (a.rows.length > 1 ? 'all ' : '') +
        count(a.rows.length, 'holding') +
        ' ' +
        ic('ChevronRight', 15),
      'link',
    ) +
    '</div>' +
    breakdown(f) +
    '</section>';
  let calls =
    '<div class="ctaRow">' +
    playCTA() +
    btn('read', ic('FileText', 17) + 'Transcript', 'soft action') +
    tool('tune', 'Settings2', 'Playback and length', 19, 'circle') +
    '</div>';
  let info =
    view === 'reel'
      ? title + summary + holdings + calls + replayList()
      : title +
        '<h1>' +
        (view === 'messages' ? 'In your texts.' : 'Before the scroll.') +
        '</h1>' +
        '<p class="explain">' +
        (view === 'messages'
          ? 'Play the attachment in the conversation. Open the portfolio underneath it to check any number.'
          : 'Tap Instagram on the phone. On the first morning open, the portfolio plays first. You can skip it at any time.') +
        '</p>' +
        calls +
        holdings +
        (view === 'messages'
          ? '<div class="note">' +
            ic('LockKeyhole', 20) +
            '<div><b>A private attachment</b><p>This is a Messages preview. Saving the video creates a local file with the figures shown. You choose where it goes.</p></div></div>'
          : '<div class="gate"><div><b>Morning preview</b>' +
            btn('resetGate', ic('RefreshCw', 15) + 'Next morning', 'link') +
            '</div><div>' +
            btn('clock', '7:12 AM', gateHour === 7 ? 'soft chosen' : 'soft', 'data-i="7"') +
            btn('clock', '2:30 PM', gateHour !== 7 ? 'soft chosen' : 'soft', 'data-i="14"') +
            btn(
              'gate',
              gateOn ? 'On' : 'Off',
              'switch ' + (gateOn ? 'enabled' : ''),
              'aria-pressed="' + gateOn + '" aria-label="Toggle First Open"',
            ) +
            '</div><p>Once between 5 and 11 AM, if a report makes the reel. ' +
            btn('aboutGate', 'See setup', 'link') +
            '</p></div>');
  $('#detail').innerHTML = info;
  let bal = $('#balance');
  if (bal && bal.textContent.length > 12) bal.classList.add('long');
  paintIcons($('#detail'));
  lastChapter = -1;
}
function stage() {
  const phone = $('#phone');
  player = null;
  phone.className = '';
  phone.removeAttribute('style');
  if (page === 'cover' && view === 'reel') page = 'watch';
  if (page === 'watch') {
    phone.className = 'video';
    phone.innerHTML =
      '<div id="filmwrap">' +
      '<canvas id="film" width="810" height="1440" aria-label="Narrated portfolio video" role="img"></canvas>' +
      '<button id="hit" data-act="toggle" aria-label="Play video"><span>' +
      ic('Play', 32, true) +
      '</span></button>' +
      '<div id="overlay"></div></div>' +
      '<div id="transport"><input type="range" step=".01" min="0" max="' +
      film.seconds +
      '" id="scrub" value="0" aria-label="Seek through video">' +
      '<div>' +
      tool('toggle', 'Play', 'Play video', 21, 'onDark', 'id="tinyPlay"') +
      tool('prev', 'SkipBack', 'Previous chapter', 17, 'onDark') +
      tool('next', 'SkipForward', 'Next chapter', 17, 'onDark') +
      '<time id="stamp">0:00</time>' +
      tool('mute', 'Volume2', 'Mute', 19, 'onDark', 'id="mute"') +
      btn('captions', 'CC', 'onDark cc', 'id="cc" aria-label="Toggle subtitles"') +
      tool('expand', 'Maximize', 'Expand video', 18, 'onDark', 'id="expand"') +
      '</div></div>';
    player = $('#film').getContext('2d', { alpha: false });
    $('#scrub').addEventListener('pointerdown', () => {
      wasPlaying = playing;
      freeze();
      dragging = true;
    });
    $('#scrub').addEventListener('input', (e) => seek(+e.target.value, dragging ? false : playing));
    $('#scrub').addEventListener('change', endDrag);
    $('#scrub').addEventListener('pointercancel', endDrag);
    $('#scrub').addEventListener('pointerup', endDrag);
    let startY = 0,
      startX = 0;
    $('#hit').addEventListener('pointerdown', (e) => {
      startY = e.clientY;
      startX = e.clientX;
    });
    $('#hit').addEventListener('pointerup', (e) => {
      if (
        Math.abs(e.clientY - startY) > 44 &&
        Math.abs(e.clientY - startY) > Math.abs(e.clientX - startX)
      ) {
        timeWhenDown = performance.now();
        jump(e.clientY < startY ? 1 : -1);
      }
    });
    updatePlayer();
    frame(true);
  } else {
    phone.className = 'mock';
    phone.innerHTML =
      '<div class="native">' +
      (page === 'social' ? socialView() : view === 'messages' ? messageView() : homeView()) +
      '</div>';
    scalePhone();
    paintIcons(phone);
  }
}
function scalePhone() {
  const phone = $('#phone.mock');
  if (phone) phone.style.setProperty('--zoom', phone.clientWidth / 360);
}
function statusBar(time = '7:12') {
  return (
    '<div class="status"><b>' +
    time +
    '</b><i></i><svg width="61" height="16" viewBox="0 0 61 16" fill="currentColor"><rect x="0" y="10" width="3" height="4" rx="1"/><rect x="4" y="7" width="3" height="7" rx="1"/><rect x="8" y="4" width="3" height="10" rx="1"/><rect x="12" y="1" width="3" height="13" rx="1"/><path d="M18 5Q26 -2 34 5L32 7Q26 2 20 7ZM21 8Q26 4 31 8L29 10Q26 8 23 10ZM24 11Q26 9 28 11L26 14Z"/><rect x="37" y="2" width="21" height="11.5" rx="3" fill="none" stroke="currentColor"/><rect x="39" y="4" width="17" height="7.5" rx="1.5"/><path d="M60 6V10" stroke="currentColor" stroke-width="1.6"/></svg></div>'
  );
}
function messageView() {
  return (
    '<div class="chat">' +
    statusBar() +
    '<div class="imHead">' +
    tool('reel', 'ChevronLeft', 'Back to your reel', 22) +
    '<div><b>' +
    mark(31) +
    '</b><small>Castle AM ›</small></div>' +
    tool('watch', 'Maximize', 'Play attachment', 18) +
    '</div><div class="imDate">iMessage<br>Today 7:12 AM</div>' +
    btn(
      'watch',
      '<canvas width="540" height="960" data-poster></canvas><span>' +
        ic('Play', 30, true) +
        '</span><small>' +
        clock(Math.round(film.seconds)) +
        '</small>',
      'bubble',
      'aria-label="Play video attachment"',
    ) +
    btn('holdings', ic('PieChart', 16) + ' See all holdings ' + ic('ChevronRight', 16), 'moreIM') +
    '<div class="composer">' +
    tool('export', 'Plus', 'Save an attachment', 19) +
    '<div>iMessage ' +
    ic('Mic', 18) +
    '</div></div><i class="homebar"></i></div>'
  );
}
function homeView() {
  return (
    '<div class="home">' +
    statusBar(gateHour === 7 ? '7:12' : '2:30') +
    '<div class="dateFace">First Open preview</div><div class="clockFace">' +
    (gateHour === 7 ? '7:12' : '2:30') +
    '</div>' +
    '<div class="homeTitle">' +
    ic('Sunrise', 19) +
    ' ' +
    (focusSeen ? 'Brief seen today' : gateOn ? 'First Open enabled' : 'First Open off') +
    '</div>' +
    '<div class="apps">' +
    btn('launch', '<span class="instagram">' + ic('Gram', 44) + '</span>Instagram', 'appIcon') +
    btn('watch', '<span class="castleIcon">' + mark(40) + '</span>Castle AM', 'appIcon') +
    btn(
      'toMessage',
      '<span class="messagesIcon">' + ic('MessageCircle', 38, true) + '</span>Messages',
      'appIcon',
    ) +
    '</div>' +
    '<div class="point">' +
    ic('ArrowUp', 18) +
    'Tap Instagram</div><i class="homebar"></i></div>'
  );
}
function socialView() {
  return (
    '<div class="social">' +
    statusBar(gateHour === 7 ? '7:12' : '2:30') +
    '<div class="igword">' +
    ic('Gram', 49) +
    '</div><h2>Instagram</h2><p>' +
    esc(lastLink || 'You’re caught up.') +
    '</p>' +
    btn('back', 'Back to Home Screen', 'soft') +
    btn('resetGate', 'Try next morning', 'link') +
    '<small>App handoff simulation</small><i class="homebar"></i></div>'
  );
}
function launch() {
  let g = routeGate({
    enabled: gateOn,
    hour: gateHour,
    seen: focusSeen,
    available: film.selected.some((r) => r.news),
  });
  if (g === 'brief') {
    focusSeen = true;
    watch(0, true);
    return;
  }
  leave(
    {
      off: 'First Open is turned off.',
      outside: 'Outside your morning window.',
      seen: 'You already saw this morning’s reel.',
      quiet: 'No matching company report in this reel.',
    }[g],
  );
}
function leave(msg) {
  lastLink = msg;
  halt(true);
  page = 'social';
  details();
  stage();
}

async function makeAudio() {
  const token = ++generation;
  preparing = true;
  const f = film;
  try {
    const buf = await Mix.buffer(f, music);
    if (token !== generation) return;
    if (url) URL.revokeObjectURL(url);
    url = URL.createObjectURL(Mix.wav(buf));
    audioEl.src = url;
    audioEl.muted = muted;
    audioEl.playbackRate = rates[rateIndex];
    preparing = false;
    if (playing) playAudio();
  } catch (e) {
    if (token === generation) {
      preparing = false;
      playing = false;
      updatePlayer();
      tell('Could not load audio. Try reopening in Safari or Chrome.');
    }
  }
}
function playAudio() {
  if (preparing) return;
  const run = generation;
  try {
    audioEl.currentTime = pos;
    audioEl.playbackRate = rates[rateIndex];
    audioEl.muted = muted;
    audioEl
      .play()
      .then(() => {
        if (run === generation && playing) tick();
      })
      .catch((e) => {
        if (e.name === 'AbortError' || run !== generation || !playing) return;
        playing = false;
        updatePlayer();
        tell('Tap the video to start playback.');
      });
  } catch (e) {
    playing = false;
    updatePlayer();
    tell('Tap play once more to start the reel.');
  }
}
function watch(from = 0, auto = true) {
  if (page !== 'watch') {
    page = 'watch';
    pos = from;
    stage();
    details();
  }
  seek(from, auto);
}
function freeze() {
  if (playing && !preparing) pos = Math.min(film.seconds, audioEl.currentTime || pos);
  playing = false;
  audioEl.pause();
  cancelAnimationFrame(frameNumber);
}
function halt(reset) {
  freeze();
  if (reset) {
    started = false;
    stopped = false;
    pos = 0;
    lastChapter = -1;
    document.body.classList.remove('expanded');
  }
}
function frame(force = false) {
  if (!player) return;
  if (!started) Film.poster(player, film);
  else Film.paint(player, film, pos, captions, false);
  let scrub = $('#scrub');
  if (!dragging) scrub.value = pos;
  scrub.style.setProperty('--pct', Math.min(100, (pos * 100) / film.seconds) + '%');
  $('#stamp').textContent =
    clock(stopped ? Math.round(film.seconds) : pos) + ' / ' + clock(Math.round(film.seconds));
  const id = started ? Film.at(film, pos).index : -1;
  if (force || lastChapter !== id) {
    $$('.chapter').forEach((n) => n.classList.toggle('current', +n.dataset.ch === id));
    lastChapter = id;
  }
}
function tick() {
  cancelAnimationFrame(frameNumber);
  if (playing && player) {
    pos = Math.min(film.seconds, audioEl.currentTime);
    if (pos >= film.seconds - 0.01 || audioEl.ended) {
      done();
      return;
    }
    frame();
    frameNumber = requestAnimationFrame(tick);
  }
}
function done() {
  if (!player) return;
  playing = false;
  audioEl.pause();
  stopped = true;
  started = true;
  pos = film.seconds;
  cancelAnimationFrame(frameNumber);
  updatePlayer();
  frame(true);
}
function updatePlayer() {
  if (!player) return;
  const hit = $('#hit');
  hit.className = playing ? 'active' : started && !stopped ? 'paused' : stopped ? 'ended' : 'ready';
  const lab = playing ? 'Pause' : stopped ? 'Replay' : 'Play';
  hit.setAttribute('aria-label', lab + ' reel');
  hit.innerHTML = playing
    ? ''
    : started && !stopped
      ? '<span>' + ic('Play', 23, true) + '</span>'
      : stopped
        ? ''
        : '<span>' + ic('Play', 19, true) + 'Play · ' + clock(Math.round(film.seconds)) + '</span>';
  $('#tinyPlay').innerHTML = ic(playing ? 'Pause' : stopped ? 'RotateCcw' : 'Play', 20, !stopped);
  $('#tinyPlay').setAttribute('aria-label', lab + ' video');
  $('#mute').innerHTML = ic(muted ? 'VolumeX' : 'Volume2', 19);
  $('#mute').setAttribute('aria-label', muted ? 'Unmute' : 'Mute');
  $('#mute').title = muted ? 'Unmute' : 'Mute';
  $('#cc').setAttribute('aria-pressed', String(captions));
  let expanded = document.body.classList.contains('expanded');
  $('#expand').innerHTML = ic(expanded ? 'Minimize' : 'Maximize', 18);
  $('#expand').setAttribute('aria-label', expanded ? 'Exit expanded video' : 'Expand video');
  let returnTo =
    view === 'reel'
      ? ''
      : btn('back', ic('ChevronLeft', 16) + (view === 'messages' ? 'Messages' : 'Home'), 'corner');
  if (view === 'morning')
    returnTo += btn('skip', stopped ? 'Continue to Instagram' : 'Skip', 'skipBtn');
  $('#overlay').innerHTML =
    returnTo +
    (stopped && view !== 'morning'
      ? '<div class="finished">' +
        btn('toggle', ic('RotateCcw', 17) + 'Replay', 'endBtn') +
        btn('holdings', 'All holdings ' + ic('ArrowUpRight', 15), 'endBtn') +
        '</div>'
      : '');
  let prev = $('#playMain');
  if (prev) prev.outerHTML = playCTA();
}
function seek(seconds, auto = false) {
  freeze();
  pos = Math.max(0, Math.min(film.seconds, seconds));
  started = true;
  stopped = pos >= film.seconds - 0.01;
  playing = auto && !stopped;
  if (!preparing)
    try {
      audioEl.currentTime = pos;
    } catch {}
  updatePlayer();
  frame(true);
  if (playing) playAudio();
}
function toggle() {
  if (page !== 'watch') {
    watch(0, true);
    return;
  }
  if (playing) {
    freeze();
    updatePlayer();
    frame();
    return;
  }
  seek(stopped ? 0 : pos, true);
}
function jump(n) {
  let i = Film.at(film, pos).index;
  if (stopped && n < 0) i = film.chapters.length;
  else if (n < 0 && pos > film.chapters[i].start + 1.6) i++;
  const target = Math.max(0, i + n);
  if (target >= film.chapters.length) {
    done();
    return;
  }
  seek(film.chapters[target].start + 0.08, true);
}
function endDrag() {
  if (!dragging) return;
  dragging = false;
  seek(Number($('#scrub').value), wasPlaying);
}
function expand() {
  document.body.classList.toggle('expanded');
  updatePlayer();
}
function dismiss() {
  let d = $('#drawer');
  if (d.open) d.close();
  releaseFile();
}
function dialog(title, body, cls = '') {
  if (playing) {
    freeze();
    updatePlayer();
    frame();
  }
  const d = $('#drawer');
  d.className = cls;
  d.innerHTML =
    '<div class="dialogHead"><h2 id="title">' +
    title +
    '</h2>' +
    tool('close', 'X', 'Close window', 17, 'circle') +
    '</div><div class="dialogBody">' +
    body +
    '</div>';
  if (!d.open) d.showModal();
  d.scrollTop = 0;
  paintIcons(d);
}
function calendar() {
  let html =
    '<p>Replay the same starting amounts over another period. The news and dollar changes update together.</p><div class="choices">';
  for (let [id, v] of Object.entries(intervals)) {
    let a = analyze(portfolio, id);
    html += btn(
      'date',
      '<div><strong>' +
        v.label +
        ' · ' +
        v.date +
        '</strong><small>' +
        count(a.reportCount, 'matched report') +
        ' · ' +
        a.up +
        ' up, ' +
        a.down +
        ' down</small></div>' +
        chip(a.delta, cash(a.delta)) +
        (period === id ? ic('CircleCheck', 19) : ic('ChevronRight', 17)),
      period === id ? 'choice selected' : 'choice',
      'data-key="' + id + '"',
    );
  }
  dialog(
    'October 2025',
    html +
      '</div><p class="muted">Daily moves use the previous close. The full week starts at the October 24 close. After-hours reports enter on the next trading day.</p>',
  );
}
function editor() {
  const options = BASKETS.map((p, i) =>
    btn('load', p.name, 'soft preset ' + (i === index ? 'chosen' : ''), 'data-i="' + i + '"'),
  ).join('');
  const initial = Object.entries(portfolio)
    .map(([s, v]) => s + ', ' + v)
    .join('\n');
  dialog(
    'Build your portfolio',
    '<div class="over">SAMPLE PORTFOLIOS</div><div class="pool">' +
      options +
      '</div>' +
      '<label for="bookInput">Starting amounts in US dollars</label><p class="muted">Use one ticker and value per line. Paste a table or import a two-column CSV. Repeated symbols are combined.</p>' +
      '<div class="fields"><textarea id="bookInput" autocomplete="off" spellcheck="false" rows="7">' +
      esc(initial) +
      '</textarea>' +
      '<div class="infoRow"><span id="bookCheck" aria-live="polite"></span><label class="file">' +
      ic('ArrowUp', 15) +
      'Import CSV<input type="file" accept=".csv,.txt,text/plain,text/csv" id="csv"></label></div></div>' +
      '<details><summary>Available symbols</summary><p class="muted">' +
      Object.keys(QUOTES.prices).length +
      ' historical symbols plus CASH. GOOG and GOOGL use their own prices and share a single story.</p><input aria-label="Find ticker" type="search" id="symbols" placeholder="Find a company or ticker"><div id="results"></div></details>' +
      '<div class="infoRow"><label for="when">Replay</label><select id="when">' +
      Object.entries(intervals)
        .map(
          ([k, v]) =>
            '<option value="' +
            k +
            '" ' +
            (k === period ? 'selected' : '') +
            '>' +
            v.label +
            ' · ' +
            v.date +
            '</option>',
        )
        .join('') +
      '</select></div>' +
      '<div class="editorActions">' +
      btn('clear', 'Clear', 'link') +
      btn('apply', ic('Film', 17) + 'Build reel', 'solid', 'id="build"') +
      '</div><div class="privacy">' +
      ic('LockKeyhole', 15) +
      'Stays in this tab. Use sample data for previews.</div>',
    'editor',
  );
  $('#bookInput').addEventListener('input', validate);
  $('#symbols').addEventListener('input', symbolSearch);
  $('#csv').addEventListener('change', async (e) => {
    let file = e.target.files[0];
    if (!file) return;
    if (file.size > 120000) {
      tell('Try a smaller CSV with only tickers and amounts.');
      return;
    }
    try {
      let text = await file.text();
      if (!$('#bookInput')) return;
      $('#bookInput').value = text;
      validate();
    } catch {
      tell('Could not read that file.');
    }
  });
  validate();
  symbolSearch();
}
function symbolSearch() {
  const query = $('#symbols').value.toLowerCase().trim();
  const ids = [...Object.keys(QUOTES.prices), 'CASH'].filter((id) =>
    (id + ' ' + cname(id)).toLowerCase().includes(query),
  );
  $('#results').innerHTML =
    ids
      .slice(0, 7)
      .map((id) =>
        btn(
          'addSym',
          '<b>' + id + '</b><span>' + esc(cname(id)) + '</span>' + ic('Plus', 15),
          'found',
          'data-key="' + id + '"',
        ),
      )
      .join('') || '<p>No symbol in the sample.</p>';
}
function equalBooks(a, b) {
  return (
    Object.keys(a).length === Object.keys(b).length && Object.entries(a).every(([k, v]) => v === b[k])
  );
}
function validate() {
  const node = $('#bookCheck'),
    el = $('#bookInput');
  let a;
  try {
    a = analyze(el.value, $('#when').value);
    node.textContent =
      count(a.lots.length, 'position') + ' · ' + dollar(a.start, a.start >= 1e7 ? 0 : 2);
    node.className = '';
    $('#build').disabled = false;
  } catch (e) {
    node.textContent = e.message;
    node.className = 'minus';
    $('#build').disabled = true;
  }
  $$('.preset').forEach((p) =>
    p.classList.toggle('chosen', a ? equalBooks(a.book, BASKETS[p.dataset.i].holdings) : false),
  );
  return a;
}
function loadPreset(i) {
  const p = BASKETS[i];
  $('#bookInput').value = Object.entries(p.holdings)
    .map(([s, v]) => s + ', ' + v)
    .join('\n');
  $('#when').value = p.date;
  validate();
}
function apply() {
  const a = validate();
  if (!a) return;
  const j = BASKETS.findIndex((p) => equalBooks(a.book, p.holdings));
  dismiss();
  transform(j, a.period, mode, a.book);
}
function book(reset = true) {
  if (reset) settings = { sort: 'size', filter: '', newsOnly: false };
  const a = film.a;
  dialog(
    'All holdings',
    '<div class="account"><div><small>Start · Oct ' +
      a.span.start +
      '</small><strong>' +
      dollar(a.start) +
      '</strong></div>' +
      ic('ArrowRight', 20) +
      '<div><small>End · Oct ' +
      a.span.end +
      '</small><strong>' +
      dollar(a.end) +
      '</strong></div></div>' +
      '<div class="infoRow"><b>' +
      count(a.rows.length, 'holding') +
      '</b>' +
      chip(a.delta, cash(a.delta) + ' · ' + rate(a.ret)) +
      '</div>' +
      '<div class="filters"><input id="find" type="search" placeholder="Search portfolio" aria-label="Search portfolio"><select id="order" aria-label="Sort holdings"><option value="size">Largest weight</option><option value="impact">Biggest move</option><option value="name">A to Z</option></select></div>' +
      '<div class="infoRow"><label class="check"><input type="checkbox" id="hasNews">With matched reports (' +
      a.reports.length +
      ')</label>' +
      btn('edit', ic('SlidersHorizontal', 15) + 'Edit', 'link') +
      '</div>' +
      '<div class="ledgerHead"><span>Holding</span><span>Start</span><span>Stock</span><span>Impact</span></div><div id="rows"></div>' +
      '<p class="muted">Starting values are hypothetical. Dollar impacts reflect close-to-close price changes only. Displayed cents may differ by a cent due to rounding.</p>' +
      btn('why', 'See story selection ' + ic('ArrowRight', 15), 'link'),
    'book',
  );
  $('#order').value = settings.sort;
  $('#find').value = settings.filter;
  $('#hasNews').checked = settings.newsOnly;
  for (let id of ['find', 'order', 'hasNews']) $('#' + id).addEventListener('input', bookRows);
  bookRows();
}
function bookRows() {
  settings = { sort: $('#order').value, filter: $('#find').value, newsOnly: $('#hasNews').checked };
  const list = film.a.rows.filter(
    (r) =>
      (!settings.newsOnly || r.news) &&
      (r.code + ' ' + r.name + (r.issuer === 'GOOGL' ? ' Google' : ''))
        .toLowerCase()
        .includes(settings.filter.toLowerCase().trim()),
  );
  list.sort(
    settings.sort === 'size'
      ? bySize
      : settings.sort === 'impact'
        ? byImpact
        : (a, b) => a.name.localeCompare(b.name),
  );
  $('#rows').innerHTML =
    list
      .map((r) =>
        btn(
          'row',
          '<span><strong>' +
            esc(r.code) +
            '</strong><small>' +
            esc(r.name) +
            '</small></span><span>' +
            dollar(r.value, r.value < 1 ? 2 : 0) +
            '<small>' +
            pct(r.weight) +
            '</small></span>' +
            chip(r.pctChange, r.id === 'CASH' ? '—' : rate(r.pctChange)) +
            chip(r.delta, cash(r.delta)),
          'holding',
          'data-key="' + r.id + '"',
        ),
      )
      .join('') || '<p>No holdings match your search.</p>';
}

function sourceCard(r, i) {
  let stats = Film.stats(r);
  const dl = stats.rows
    .map((pair) => '<div><dt>' + esc(pair[0]) + '</dt><dd>' + esc(pair[1]) + '</dd></div>')
    .join('');
  return (
    '<article class="evidence"><div class="over">' +
    r.kind.toUpperCase() +
    '  ·  OCT ' +
    r.day +
    ' 2025' +
    (i ? '  ·  EARLIER' : '') +
    '</div><h3>' +
    esc(r.title) +
    '</h3>' +
    '<p>' +
    esc(r.context) +
    '</p><dl>' +
    dl +
    '</dl>' +
    link(r.url, r.name + ' release') +
    '</article>'
  );
}
function fact(r, fromRows = false) {
  const a = film.a,
    date = a.span;
  let ch = film.chapters.find((c) => c.row === r);
  let explanation =
    r.id === 'CASH'
      ? 'Cash stays constant in this example.'
      : r.parts
          .map(
            (p) =>
              '<strong>' +
              p.id +
              '</strong> closed at ' +
              dollar(p.from) +
              ' on Oct ' +
              date.start +
              ' and ' +
              dollar(p.to) +
              ' on Oct ' +
              date.end +
              '.',
          )
          .join(' ');
  let intro =
    '<div class="tickerHead">' +
    itemIcon(r, 49) +
    '<div><strong>' +
    esc(r.code) +
    ' · ' +
    pct(r.weight) +
    ' at the start</strong><small>' +
    esc(r.reason || 'Cash balance') +
    '</small></div></div>';
  let math =
    '<div class="math"><div><small>Starting value</small><b>' +
    dollar(r.value) +
    '</b></div>×<div><small>Price change</small><b>' +
    rate(r.pctChange) +
    '</b></div>=<div><small>Impact</small>' +
    chip(r.delta, cash(r.delta)) +
    '</div></div><p>' +
    explanation +
    ' Calculations use unrounded changes.</p>';
  let src = r.hits.length
    ? r.hits.map(sourceCard).join('')
    : '<p>' +
      (r.id === 'CASH'
        ? ''
        : 'The sample has no matching report for this period. Price data alone can’t tell us the reason for a move.') +
      '</p>';
  let links = link(QUOTES.url, 'Price dataset');
  if (['AMZN', 'GOOGL', 'MSFT', 'GOOG'].includes(r.id))
    links +=
      ' · ' +
      link(
        'https://chartexchange.com/symbol/nasdaq-' + r.id.toLowerCase() + '/historical/',
        'Cross-check closes',
      );
  dialog(
    esc(r.issuer === 'GOOGL' ? 'Alphabet (Google)' : r.name),
    intro +
      math +
      '<div class="ref">' +
      links +
      '</div>' +
      src +
      '<p class="muted">Company news gives context. The reported figures and the stock’s return measure different things. A release cannot establish what caused a price change.</p>' +
      '<div class="infoRow">' +
      btn(fromRows ? 'againBook' : 'holdings', ic('ChevronLeft', 16) + 'All holdings', 'link') +
      (ch
        ? btn(
            'jump',
            ic('Play', 15, true) + 'Watch chapter',
            'solid smallBtn',
            'data-i="' + ch.index + '"',
          )
        : '') +
      '</div>',
    'fact',
  );
}
function reasoning() {
  const f = film,
    a = f.a,
    covered = sumOf(f.selected, (r) => Math.abs(r.delta));
  const coverage = a.gross > 0 ? pct((covered * 100) / a.gross) : '0%';
  dialog(
    'Why these stories?',
    '<p class="lead">What moved the most dollars, up or down?</p>' +
      '<p>We multiply each starting position by its percentage price change. This lets a large swing in a small position outrank a small swing in a large one.</p>' +
      '<div class="counter"><div><strong>' +
      a.rows.length +
      '</strong>Holdings</div><div><strong>' +
      a.reportCount +
      '</strong>Reports</div><div><strong>' +
      f.selected.length +
      '</strong>Stories</div><div><strong>' +
      clock(Math.round(f.seconds)) +
      '</strong>Runtime</div></div>' +
      (a.gross
        ? '<p><b>' +
          coverage +
          ' of all movement</b> is in these stories, counting gains and losses by size before they cancel out.</p>'
        : '<p>There was no net price movement to explain.</p>') +
      '<div class="infoRow"><h3>In this cut</h3>' +
      btn('tune', ic('Clock3', 15) + 'Change length', 'link') +
      '</div>' +
      f.selected.map((r, i) => choiceRow(r, i)).join('') +
      (f.other.parts.length
        ? '<div class="infoRow rest"><b>' +
          count(f.other.parts.length, 'remaining holding') +
          '</b>' +
          chip(f.other.delta, cash(f.other.delta)) +
          '</div>'
        : '') +
      '<details open><summary>How the editor chooses</summary><p>Check only announcements available in the chosen period. Combine share classes, drop duplicate links and keep the latest update per issuer. The largest price move in dollars leads even if it has no matching report.</p>' +
      '<p>For the other spots, the holding must have gained or lost $5 per $10,000 of starting value, or made up at least 10% of the portfolio. Give different topics a turn before repeating one. Stop at ' +
      (mode === 'quick'
        ? 'one story.'
        : 'three stories or 42 seconds. All holdings still count in the total.') +
      '</p></details>' +
      (a.reports.some((r) => !f.selected.includes(r))
        ? '<details><summary>Matched reports outside the reel</summary>' +
          a.reports
            .filter((r) => !f.selected.includes(r))
            .map((r) => choiceRow(r))
            .join('') +
          '</details>'
        : '') +
      '<p>This replay prices ' +
      count(a.lots.length, 'position') +
      ' and searches ' +
      FEED.length +
      ' selected announcements from ' +
      new Set(FEED.map((r) => r.id)).size +
      ' companies. A missing match means the sample has no entry for that holding and period.</p>' +
      btn('impactList', 'See every contribution ' + ic('ArrowRight', 15), 'link'),
    'why',
  );
}
function choiceRow(r) {
  return btn(
    'row',
    itemIcon(r, 35) +
      '<div><b>' +
      esc(r.name) +
      '</b><small>' +
      esc(r.reason) +
      (r.news ? ' · ' + esc(r.news.title) : '') +
      '</small></div>' +
      chip(r.delta, cash(r.delta)) +
      ic('ChevronRight', 16),
    'candidate',
    'data-key="' + r.id + '"',
  );
}
function transcript() {
  dialog(
    'Listen along',
    '<p>Select a sentence to play from that point. Use the book beside each story for its sources.</p>' +
      film.chapters
        .map(
          (ch) =>
            '<div class="infoRow"><h3>' +
            esc(ch.row ? ch.row.name + ' · ' + ch.title : ch.title) +
            '</h3>' +
            (ch.row
              ? tool('fact', 'BookOpen', 'View source', 17, 'circle', 'data-i="' + ch.index + '"')
              : '') +
            '</div>' +
            ch.pieces
              .map((p) =>
                btn(
                  'line',
                  '<time>' + clock(p.at) + '</time><span>' + esc(p.actual) + '</span>',
                  'sentence',
                  'data-key="' + p.at + '"',
                ),
              )
              .join(''),
        )
        .join(''),
    'transcript',
  );
}
function tune() {
  const current = mode;
  let durations = ['auto', 'quick'].map((id) => Math.round(makeFilm(portfolio, period, id).seconds));
  dialog(
    'Playback',
    '<h3>Story selection</h3><div class="choices">' +
      ['auto', 'quick']
        .map((id, j) =>
          btn(
            'duration',
            '<div><b>' +
              (j ? 'Quick reel' : 'Full reel') +
              '</b><small>' +
              (j ? 'The biggest mover and your recap' : 'Up to three stories, then your recap') +
              '</small></div><span>' +
              clock(durations[j]) +
              '</span>' +
              ic(current === id ? 'CircleCheck' : 'ChevronRight', 19),
            'choice ' + (current === id ? 'selected' : ''),
            'data-key="' + id + '"',
          ),
        )
        .join('') +
      '</div>' +
      '<h3>Playback speed</h3><div class="pool">' +
      rates
        .map((r, i) =>
          btn('rate', r + '×', 'soft ' + (i === rateIndex ? 'chosen' : ''), 'data-i="' + i + '"'),
        )
        .join('') +
      '</div>' +
      '<div class="infoRow"><b>Music and sound effects</b>' +
      btn(
        'music',
        music ? 'On' : 'Off',
        'switch ' + (music ? 'enabled' : ''),
        'aria-pressed="' + music + '"',
      ) +
      '</div>' +
      '<div class="infoRow"><b>Captions</b>' +
      btn(
        'cc',
        captions ? 'On' : 'Off',
        'switch ' + (captions ? 'enabled' : ''),
        'aria-pressed="' + captions + '"',
      ) +
      '</div>' +
      '<p>Saved videos run at normal speed with captions and narration. The music setting applies to exports.</p>' +
      btn('close', 'Done', 'solid'),
    'tune',
  );
}
function method() {
  dialog(
    'How it works',
    '<div class="over">CASTLE AM / HISTORICAL DEMO</div><h3>Start with the money.</h3><p>The opening shows what you held and how the account moved. One visual explains each selected event. The closing table accounts for every dollar, including stocks that didn’t get a chapter.</p>' +
      btn('why', 'See this reel’s selection ' + ic('ArrowRight', 15), 'link') +
      '<details open><summary>Try another day</summary><p>Keep the same three stocks and switch to Tuesday for Amazon’s staffing announcement and Microsoft’s OpenAI agreement. On Friday, watch how a shipping box turns into a cloud data center.</p>' +
      btn('tue', 'Replay Tuesday', 'soft') +
      ' ' +
      btn('fri', 'Replay Friday', 'soft') +
      '</details>' +
      '<details><summary>Data and assumptions</summary><p>Starting amounts are hypothetical. Each interval replays the same amounts from its own opening date. The historical quote library contains ' +
      Object.keys(QUOTES.prices).length +
      ' tickers and six closes from October 24 to 31, 2025. We assume constant shares, including fractions, without trades, fees, taxes or cash distributions. Returns use the change in the stored closing prices.</p>' +
      '<p>Thirteen announcements come from company sites or SEC exhibits. The source collector checks 26 figures before building. The sources under All holdings include the actual links. Missing reports are never filled in with a guess.</p>' +
      link(QUOTES.url, 'Daily prices') +
      ' · ' +
      link(QUOTES.names, 'Company labels') +
      '</details>' +
      '<details><summary>How the reel is generated</summary><p>A calculation step produces the numbers. Each type of event has a reviewed script and an animated illustration. A local Kokoro voice reads the lines. For edited portfolios, recorded numbers combine into spoken amounts below $10,000. Larger changes may use a direction instead. Narration rounds to dollars. The recap shows cents for ordinary balances.</p><p>The app assembles video and audio on this device. An editor can add new announcements and record new narration in the source kit. Connected news and brokerage accounts would need a separate integration.</p></details>' +
      '<details><summary>Messages and First Open</summary><p>The phone screens are interactive previews. You can save a real MP4, then choose where to send it. The app cannot deliver an iMessage or insert a private video into the Instagram feed.</p>' +
      btn('aboutGate', 'How First Open could work ' + ic('ArrowUpRight', 15), 'link') +
      '</details>' +
      btn('experiment', 'Compare with headlines ' + ic('ArrowUpRight', 15), 'link'),
    'method',
  );
}
function aboutGate() {
  dialog(
    'First Open',
    '<p class="lead">A morning check-in you can skip.</p><p>This preview simulates a phone opening Instagram for the first time between 5 and 11 AM. A watched or skipped brief stays out of the way for the rest of that day. A price-only recap stays in the app.</p><h3>On an iPhone</h3><p>The owner can choose a personal Shortcuts automation for Instagram being opened or switched to. It can run a check and open the private player. The trigger applies to the app as a whole. It cannot see the Reels tab.</p><p>The source kit includes a local phone preview. No automation is installed and no account is connected.</p>' +
      link(
        'https://support.apple.com/en-euro/guide/shortcuts/apde31e9638b/9.0/ios/26',
        'Apple’s app trigger',
      ) +
      ' · ' +
      link(
        'https://support.apple.com/guide/shortcuts/add-automations-apdfbdbd7123/ios',
        'Shortcuts setup',
      ),
  );
}

let trial = null;
function experiment() {
  dialog(
    'Compare with headlines',
    '<div class="over">A RECALL TEST / PREVIEW</div><h3>Could you explain your day?</h3><p>Read the same facts as headlines, or watch the reel. Then try two questions without looking back. A fair study would randomly assign each person one format on their first exposure.</p><div class="pool">' +
      btn('textArm', ic('FileText', 17) + 'Headlines', 'solid') +
      btn('videoArm', ic('Play', 16, true) + 'Reel', 'soft') +
      '</div>' +
      '<details open><summary>What to measure</summary><p>Measure the share of all assigned readers who correctly identify both their biggest dollar mover and a related company fact. Count skips and nonresponses, and ask again the following morning.</p><p>Keep portfolios, facts and time limits identical. Compare voluntary reopens, completion, skips, opt-outs and confusion about company growth versus investment returns. More watch time alone would be a weak win.</p></details><p class="muted">Practice only. Answers remain in this page and are discarded when the dialog closes.</p>',
  );
}
function arm(video) {
  if (!film.selected.length) {
    tell('Choose a portfolio with a stock move for the practice test.');
    return;
  }
  trial = { video, from: performance.now(), tally: 0 };
  const a = film.a;
  let summary =
    '<h3>' +
    esc(a.span.date + ' · ' + cash(a.delta) + ' (' + rate(a.ret) + ')') +
    '</h3><p>' +
    a.rows
      .slice(0, 3)
      .map((r) => esc(r.name) + ' ' + pct(r.weight))
      .join(' · ') +
    (a.rows.length > 3 ? ' · ' + (a.rows.length - 3) + ' others' : '') +
    '</p>';
  let texts =
    summary +
    film.selected
      .map(
        (r) =>
          '<article class="miniStory"><strong>' +
          esc(r.name) +
          ' ' +
          cash(r.delta) +
          ' · stock ' +
          rate(r.pctChange) +
          '</strong><p>' +
          (r.news
            ? esc(
                Film.stats(r.news)
                  .rows.map((pair) => pair.join(' '))
                  .join(' · '),
              )
            : 'Price change only.') +
          '</p></article>',
      )
      .join('') +
    (film.other.parts.length ? '<p>Remaining holdings ' + cash(film.other.delta) + '</p>' : '');
  dialog(
    video ? 'Watch the reel' : 'Read the headlines',
    (video ? '<canvas id="practice" width="540" height="960"></canvas>' : texts) +
      '<div class="infoRow"><span id="remaining"></span>' +
      btn('quiz', 'I’m ready ' + ic('ArrowRight', 16), 'solid smallBtn') +
      '</div>',
    'study',
  );
  if (video) {
    audioEl.currentTime = 0;
    audioEl.playbackRate = 1;
    audioEl.muted = false;
    audioEl.play().catch(() => {
      if (trial) tell('Audio unavailable for the test.');
    });
  }
  const loop = () => {
    if (!trial || !$('#remaining')) return;
    let t = (performance.now() - trial.from) / 1000;
    if (video && $('#practice')) Film.paint($('#practice').getContext('2d'), film, t);
    $('#remaining').textContent = clock(Math.ceil(Math.max(0, film.seconds - t))) + ' left';
    if (t >= film.seconds) quiz();
    else timer = requestAnimationFrame(loop);
  };
  loop();
}
function exitTrial() {
  cancelAnimationFrame(timer);
  if (!trial) return;
  trial = null;
  audioEl.pause();
  audioEl.muted = muted;
  audioEl.playbackRate = rates[rateIndex];
  if (!preparing) audioEl.currentTime = pos;
}
function quiz() {
  if (!trial) return;
  cancelAnimationFrame(timer);
  if (trial.video) audioEl.pause();
  const a = film.a,
    r = film.selected[0],
    second = film.selected.find((r) => r.news);
  trial.elapsed = (performance.now() - trial.from) / 1000;
  let opinions = a.impact.slice(0, 4).map((r) => r.name);
  let q1 =
    opinions.length > 1
      ? 'Which holding moved the most dollars?'
      : 'Did your position gain or lose value?';
  if (opinions.length === 1) opinions = ['Gain', 'Loss', 'Flat'];
  let stats = second ? Film.stats(second.news) : null;
  let q2 = stats
    ? 'Which figure went with “' + stats.rows[0][0] + '” for ' + second.name + '?'
    : 'What was the portfolio’s price return?';
  let q2options = stats ? stats.rows.map((t) => t[1]) : [rate(a.ret), rate(a.ret + 2), rate(a.ret - 1)];
  const q1idx = a.impact.length > 1 ? 0 : r.delta > 0 ? 0 : r.delta < 0 ? 1 : 2;
  trial.correct = [opinions[q1idx], q2options[0]];
  let q = (i, title, options) =>
    '<fieldset><legend>' +
    esc(title) +
    '</legend>' +
    options
      .map((v, j) => ({ v, j, w: Math.random() }))
      .sort((a, b) => a.w - b.w)
      .map(
        (o) =>
          '<label><input type="radio" value="' +
          esc(o.v) +
          '" name="q' +
          i +
          '"> ' +
          esc(o.v) +
          '</label>',
      )
      .join('') +
    '</fieldset>';
  dialog(
    'What stuck?',
    q(0, q1, opinions) + q(1, q2, q2options) + btn('result', 'Show score', 'solid'),
    'study',
  );
}
function results() {
  if (!trial) return;
  let corr = trial.correct,
    score = 0,
    answer = corr
      .map((v, i) => {
        const right = $('input[name="q' + i + '"]:checked')?.value === v;
        if (right) score++;
        return '<div class="answer">' + ic(right ? 'Check' : 'X', 18) + ' ' + esc(v) + '</div>';
      })
      .join('');
  let summary = (trial.video ? 'Video' : 'Headlines') + ' · ' + trial.elapsed.toFixed(1) + ' seconds';
  exitTrial();
  dialog(
    'Your result',
    '<div class="over">' +
      summary +
      '</div><h3>' +
      score +
      ' of 2 correct</h3>' +
      answer +
      '<p>Compare first-time viewers in each format. Trying both on the same facts gives the second format an advantage.</p>' +
      btn('experiment', 'Back to study', 'soft'),
  );
}
function act(a, i = 0, k = '') {
  switch (a) {
    case 'pick':
      if (i >= 0) transform(i, BASKETS[i].date, 'auto');
      break;
    case 'view':
      changeView(k);
      break;
    case 'reel':
      changeView('reel');
      break;
    case 'toMessage':
      changeView('messages');
      break;
    case 'toggle':
      toggle();
      break;
    case 'watch':
      watch(0, true);
      break;
    case 'seekCh':
    case 'jump':
      dismiss();
      watch(film.chapters[i].start + 0.08, true);
      break;
    case 'line':
      dismiss();
      watch(Math.max(0, Number(k) - 0.05), true);
      break;
    case 'prev':
      jump(-1);
      break;
    case 'next':
      jump(1);
      break;
    case 'mute':
      muted = !muted;
      audioEl.muted = muted;
      updatePlayer();
      break;
    case 'captions':
      captions = !captions;
      updatePlayer();
      frame(true);
      break;
    case 'cc':
      captions = !captions;
      tune();
      updatePlayer();
      frame(true);
      break;
    case 'music':
      music = !music;
      makeAudio();
      tune();
      break;
    case 'rate':
      rateIndex = i;
      audioEl.playbackRate = rates[i];
      tune();
      break;
    case 'cut':
      transform(index, period, mode === 'auto' ? 'quick' : 'auto', portfolio);
      break;
    case 'duration':
      dismiss();
      if (k !== mode) transform(index, period, k, portfolio);
      break;
    case 'expand':
      expand();
      break;
    case 'period':
      calendar();
      break;
    case 'date':
      dismiss();
      transform(index, k, mode, portfolio);
      break;
    case 'edit':
      editor();
      break;
    case 'load':
      loadPreset(i);
      break;
    case 'addSym': {
      let box = $('#bookInput');
      box.value = (box.value.trim() ? box.value.trim() + '\n' : '') + k + ', 100';
      validate();
      box.focus();
      box.setSelectionRange(box.value.length - 3, box.value.length);
      box.scrollTop = box.scrollHeight;
      break;
    }
    case 'clear':
      $('#bookInput').value = '';
      validate();
      $('#bookInput').focus();
      break;
    case 'apply':
      apply();
      break;
    case 'fact':
      fact(film.chapters[i].row);
      break;
    case 'row':
      fact(
        film.a.rows.find((r) => r.id === k),
        !!$('#rows'),
      );
      break;
    case 'holdings':
      book();
      break;
    case 'againBook':
      book(false);
      break;
    case 'impactList':
      settings = { sort: 'impact', filter: '', newsOnly: false };
      book(false);
      break;
    case 'close':
    case 'dismiss':
      dismiss();
      break;
    case 'tune':
      tune();
      break;
    case 'why':
      reasoning();
      break;
    case 'read':
      transcript();
      break;
    case 'method':
      method();
      break;
    case 'aboutGate':
      aboutGate();
      break;
    case 'fri':
    case 'tue':
      dismiss();
      view = 'reel';
      transform(0, a, 'auto');
      break;
    case 'launch':
      launch();
      break;
    case 'skip':
      leave(stopped ? 'You’re all caught up.' : 'Skipped for today.');
      break;
    case 'back':
      halt(true);
      page = 'cover';
      details();
      stage();
      break;
    case 'clock':
      gateHour = i;
      act('back');
      break;
    case 'resetGate':
      gateHour = 7;
      focusSeen = false;
      gateOn = true;
      act('back');
      break;
    case 'gate':
      gateOn = !gateOn;
      act('back');
      break;
    case 'export':
      videoDialog();
      break;
    case 'encode':
      encodeReel();
      break;
    case 'share':
      shareFile();
      break;
    case 'experiment':
      experiment();
      break;
    case 'textArm':
      arm(false);
      break;
    case 'videoArm':
      arm(true);
      break;
    case 'quiz':
      quiz();
      break;
    case 'result':
      results();
      break;
  }
}
function init() {
  document.addEventListener('click', (e) => {
    const b = e.target.closest('button[data-act]');
    if (!b) return;
    if (b.id === 'hit' && timeWhenDown && performance.now() - timeWhenDown < 200) return;
    act(b.dataset.act, Number(b.dataset.i) || 0, b.dataset.key);
  });
  document.addEventListener('keydown', (e) => {
    if ($('#drawer').open) return;
    if (e.key === 'Escape' && document.body.classList.contains('expanded')) {
      expand();
      return;
    }
    if (
      e.target.matches('button,input,textarea,select,a') ||
      e.altKey ||
      e.metaKey ||
      e.ctrlKey ||
      !player
    )
      return;
    let keyMap = {
      ' ': 'toggle',
      ArrowUp: 'next',
      ArrowDown: 'prev',
      m: 'mute',
      c: 'captions',
      f: 'expand',
    };
    if (keyMap[e.key]) {
      e.preventDefault();
      act(keyMap[e.key]);
    } else if (e.key === 'ArrowRight' || e.key === 'ArrowLeft') {
      e.preventDefault();
      seek(pos + (e.key === 'ArrowRight' ? 4 : -4), playing);
    }
  });
  audioEl.addEventListener('ended', () => {
    if (!trial && playing) done();
  });
  document.addEventListener('visibilitychange', () => {
    if (document.hidden && playing) {
      freeze();
      updatePlayer();
      frame();
    }
  });
  $('#drawer').addEventListener('click', (e) => {
    if (e.target !== $('#drawer')) return;
    let r = e.target.getBoundingClientRect();
    if (e.clientX < r.left || e.clientX > r.right || e.clientY < r.top || e.clientY > r.bottom)
      dismiss();
  });
  $('#drawer').addEventListener('close', () => {
    exitTrial();
    releaseFile();
  });
  window.addEventListener('resize', scalePhone);
  if ('ResizeObserver' in window) new ResizeObserver(scalePhone).observe($('#stage'));
  window.addEventListener('pagehide', () => {
    if (playing) {
      freeze();
      updatePlayer();
    }
  });
  transform(index, period);
}
if (location.hash !== '#render')
  Promise.all([...document.fonts].map((font) => font.load().catch(() => null))).then(init);
