'use strict';
const $ = (s) => document.querySelector(s);
const panel = $('#panel'),
  player = $('#player'),
  main = $('main');
const escapeText = (x) =>
  String(x)
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');
const button = (action, html, cls = '', label = '') =>
  '<button type="button" data-act="' +
  action +
  '" class="' +
  cls +
  '" ' +
  (label ? 'aria-label="' + label + '"' : '') +
  '>' +
  html +
  '</button>';
const icon = (id) => '<canvas width="100" height="100" data-id="' + id + '"></canvas>';
const symbol = (k) => '<span class="swatch" style="background:' + looks[k].color + '"></span>';
const date = () =>
  '<span class="pill">' +
  ic('CalendarDays', 15) +
  film.a.span.date +
  ic('ChevronDown', 13) +
  '<select id="period" aria-label="Replay period">' +
  ['fri', 'thu', 'tue', 'week']
    .map(
      (d) =>
        '<option value="' +
        d +
        '" ' +
        (d === period ? 'selected' : '') +
        '>' +
        intervals[d].date +
        ' · 2025</option>',
    )
    .join('') +
  '</select></span>';
const tabs = {
  home: ['CirclePlay', 'Reel'],
  inbox: ['Layers2', 'Reel inbox'],
  book: ['PieChart', 'Portfolio'],
};
let tab = 'home',
  period = 'fri',
  refs = [],
  film,
  style,
  animation,
  toastID,
  editing,
  job = 0;
const storageKey = 'castle.inbox.1';
try {
  refs = JSON.parse(localStorage.getItem(storageKey) || '[]').filter(
    (r) => r && Object.hasOwn(looks, r.look) && r.speed >= 0.9 && r.speed <= 1.2,
  );
} catch {}
function save() {
  try {
    localStorage.setItem(storageKey, JSON.stringify(refs));
    return true;
  } catch {
    return false;
  }
}
function notice(text) {
  clearTimeout(toastID);
  $('#notice').textContent = text;
  $('#notice').className = 'show';
  toastID = setTimeout(() => ($('#notice').className = ''), 3300);
}
function caption(r) {
  return (
    r.speed +
    '× speed · ' +
    (r.bold ? 'Big captions' : 'Full sentences') +
    ' · ' +
    (r.music ? 'Music' : 'Voice only')
  );
}
function home() {
  const a = film.a,
    r = film.selected[0];
  const title = {
    fri: 'Amazon added $240. Where did $86 go?',
    thu: 'Meta and Chipotle cost you $254.',
    tue: 'Nvidia led the way. What did it announce?',
    week: 'Amazon gained $223. Chipotle gave back $150.',
  }[period];
  return (
    '<div class="label">Simulated portfolio</div><div class="between"><div class="money">' +
    dollar(a.end) +
    '</div>' +
    button(
      'book',
      a.rows
        .slice(0, 3)
        .map((r) => icon(r.id))
        .join('') + '<b class="center">+5</b>',
      'stack',
      'See all eight stocks',
    ) +
    '</div>' +
    '<div class="change row ' +
    (a.delta > 0 ? 'gain' : 'loss') +
    '">' +
    cash(a.delta) +
    ' (' +
    rate(a.ret) +
    ') <span>· ' +
    (period === 'week' ? 'This week' : a.span.label) +
    '</span></div>' +
    '<div class="feature">' +
    button(
      'play',
      '<canvas width="900" height="612" id="cover"></canvas><span class="badge">' +
        ic('AudioLines', 15) +
        Math.ceil(film.seconds / style.speed) +
        ' sec</span>',
      'art',
      'Play market update',
    ) +
    '<div class="copy"><h1>' +
    title +
    '</h1><p>' +
    film.selected.map((r) => r.id).join(' · ') +
    ' · ' +
    (8 - film.selected.length) +
    ' more in your recap</p>' +
    button(
      'play',
      ic('Play', 19, true) + (style.count ? 'Watch my remix' : 'Play my reel'),
      'primary',
    ) +
    '</div></div>' +
    button(
      'inbox',
      '<div class="thumb">' +
        ic('Layers2', 25) +
        '</div><div class="left"><strong>' +
        (style.count
          ? 'Inspired by ' + count(style.count, 'reel')
          : 'Make it feel like your feed') +
        '</strong><small>' +
        (style.count
          ? style.speed + '× · ' + (style.bold ? 'Big captions' : 'Full sentences') + ' · Edit mix'
          : 'Add a reel or try a sample') +
        '</small></div>' +
        ic('ChevronRight', 19),
      'inboxCall',
    ) +
    '<p class="center note">October 2025 replay · 8 simulated stocks</p>'
  );
}
function library() {
  return (
    '<h1>Reel inbox</h1><p class="spaced">Send a reel you like. Use its pace and colors to shape your next market update.</p>' +
    button('add', ic('Plus', 20) + 'Add a reel', 'primary') +
    (style.count
      ? '<div class="config"><div class="row">' +
        symbol(style.key) +
        '<h3>My mix · ' +
        count(style.count, 'reel') +
        '</h3></div><p>' +
        caption(style) +
        '</p>' +
        button(
          'play',
          ic('Play', 16, true) + 'Watch my remix · ' + Math.ceil(film.seconds / style.speed) + 's',
          'primary short',
        ) +
        '</div>'
      : '') +
    (refs.length
      ? '<section><h2>Saved (' +
        refs.length +
        ')</h2>' +
        refs
          .map(
            (r, i) =>
              '<div class="opt">' +
              button(
                'edit-' + i,
                '<div class="thumb" style="background:' +
                  looks[r.look].night +
                  '">' +
                  ic(r.url ? 'ExternalLink' : 'Film', 21) +
                  '</div><div class="left"><strong>' +
                  escapeText(r.name) +
                  '</strong><small>' +
                  looks[r.look].name +
                  ' · ' +
                  r.speed +
                  '× · Edit</small></div>',
                'left',
              ) +
              '<input type="checkbox" aria-label="Use reference ' +
              (i + 1) +
              '" class="check" data-toggle="' +
              i +
              '" ' +
              (r.on ? 'checked' : '') +
              '></div>',
          )
          .join('') +
        '<p class="note">The newest five checked reels shape your mix. Recent saves get more weight. Tap a reel to edit or delete it.</p></section>'
      : '') +
    '<section><h2>Try a sample</h2><div class="grid">' +
    ['rush', 'dusk']
      .map((key, i) =>
        button(
          'sample-' + key,
          '<img alt="" src="data:image/jpeg;base64,' +
            posters[key] +
            '"><span class="top">' +
            ic('Play', 12, true) +
            ' 0:05</span><div class="name">' +
            (i ? 'Slow down' : 'On repeat') +
            ic('Plus', 17) +
            '</div>',
          'sample',
        ),
      )
      .join('') +
    '</div></section>' +
    button('how', ic('CircleHelp', 16) + 'How sharing works', 'text') +
    '<p class="note">References stay on this device. Your stock selection, news and numbers are independent of your style.</p>'
  );
}
function book() {
  let a = film.a;
  return (
    '<h1>Portfolio</h1><p class="spaced">8 simulated stocks · $10,000 at the start of each replay in October 2025.</p><div class="money">' +
    dollar(a.end) +
    '</div><div class="change ' +
    (a.delta > 0 ? 'gain' : 'loss') +
    '">' +
    cash(a.delta) +
    ' (' +
    rate(a.ret) +
    ') <span>· ' +
    a.up +
    ' up, ' +
    a.down +
    ' down</span></div>' +
    '<div class="strip">' +
    a.rows
      .map(
        (r, i) =>
          '<div style="width:' + r.weight + '%;background:' + Film.pal(r.id)[2] + '"></div>',
      )
      .join('') +
    '</div><div class="between label"><span>Starting mix</span><span>Impact</span></div>' +
    a.rows
      .map((r, i) =>
        button(
          'stock-' + i,
          icon(r.id) +
            '<div class="left"><strong>' +
            r.id +
            '</strong><small>' +
            dollar(r.value, 0) +
            ' · ' +
            pct(r.weight) +
            '</small></div><div class="right"><b class="' +
            (r.delta > 0 ? 'gain' : 'loss') +
            '">' +
            cash(r.delta) +
            '</b><p>' +
            rate(r.pctChange) +
            '</p></div>' +
            ic('ChevronRight', 16),
          'opt',
        ),
      )
      .join('') +
    '<p class="note">Tap a company for closing prices and matched news. Impact is the change in the value of your holding. The largest dollar move leads the reel. Figures are rounded.</p>' +
    button('sources', 'Prices and sources ' + ic('ArrowUpRight', 15), 'text')
  );
}
function render(next = tab, stay = false) {
  cancelAnimationFrame(animation);
  tab = next;
  film = makeFilm(seed, period);
  style = taste(refs);
  film.style = style;
  let previous = main.scrollTop;
  main.innerHTML =
    '<header><div class="logo">' +
    mark(26) +
    'Castle<b>AM</b></div>' +
    (tab === 'inbox'
      ? button('how', ic('CircleHelp', 21), 'circle', 'How sharing works')
      : date()) +
    '</header>' +
    { home, book, inbox: library }[tab]();
  $('nav').innerHTML = Object.entries(tabs)
    .map(
      ([key, [name, label]]) =>
        '<button data-act="' +
        key +
        '" aria-current="' +
        (tab === key) +
        '">' +
        ic(name, 22) +
        label +
        (key === 'inbox' && refs.length ? '<i>' + refs.length + '</i>' : '') +
        '</button>',
    )
    .join('');
  main.scrollTop = stay ? previous : 0;
  document
    .querySelectorAll('[data-id]')
    .forEach((c) => Film.icon(c.getContext('2d'), c.dataset.id));
  const c = $('#cover');
  if (c) {
    const ctx = c.getContext('2d'),
      reduce = matchMedia('(prefers-reduced-motion: reduce)').matches;
    let last = 0;
    function tick(now) {
      if (!player.open && !panel.open && now - last > 50) {
        Film.cover(ctx, film, style, now / 1000);
        last = now;
      }
      if (!reduce) animation = requestAnimationFrame(tick);
    }
    Film.cover(ctx, film, style, 0);
    if (!reduce) animation = requestAnimationFrame(tick);
  }
}
function sheet(title, html) {
  panel.innerHTML =
    '<div class="sheethead between"><h2>' +
    title +
    '</h2>' +
    button('close', ic('X', 20), 'circle', 'Close') +
    '</div>' +
    html +
    '<div class="alert" role="alert"></div>';
  if (!panel.open) panel.showModal();
  panel.scrollTop = 0;
}
function problem(e) {
  const node = $('.alert');
  if (panel.open && node) node.textContent = e.message || String(e);
  else notice(e.message || String(e));
}
function showAdd() {
  sheet(
    'Add a reel',
    '<p>Paste an Instagram link and pick what you liked. Links are saved as bookmarks.</p><input type="text" inputmode="url" id="link" placeholder="https://www.instagram.com/reel/…" autocomplete="off" aria-label="Instagram link">' +
      button('link', 'Choose a style ' + ic('ArrowRight', 17), 'primary') +
      '<div class="gap"></div><p class="center small">or</p><div class="gap"></div>' +
      button('upload', ic('Video', 18) + 'Import a video', 'secondary') +
      '<p class="note">Use a clip you own or have permission to analyze. We sample motion and colors locally, then discard the frames. Up to 150 MB.</p>' +
      button('how', 'Send from Instagram ' + ic('ArrowUpRight', 15), 'text'),
  );
}
function newRef(name, key, extra = {}) {
  const s = looks[key];
  return {
    id: Date.now().toString(36) + Math.random().toString(36).slice(2),
    name,
    look: key,
    speed: s.speed,
    bold: s.bold,
    music: s.music,
    on: true,
    ...extra,
  };
}
const urlAnchor = (url, label) =>
  '<a target="_blank" rel="noopener noreferrer" href="' + escapeText(url) + '">' + label + ' ↗</a>';
function edit(r) {
  editing = { ...r };
  const existing = refs.some((x) => x.id === r.id);
  sheet(
    existing ? 'Edit reference' : 'Shape my reel',
    '<h3>' +
      escapeText(r.name) +
      '</h3><div class="gap"></div>' +
      (r.url
        ? '<p>' +
          urlAnchor(r.url, 'Open in Instagram') +
          '<br>Style comes from your choices. The link alone doesn’t include video frames.</p>'
        : '<p>Sampled on this device · ' +
          r.metric +
          '% average frame change. We estimate movement and color, then suggest captions and sound to match.</p>') +
      '<div class="picker">' +
      ['rush', 'dusk', 'ice'].map((k) => button('look-' + k, symbol(k) + looks[k].name)).join('') +
      '</div>' +
      '<label class="opt"><b class="left">Pace</b><input id="speed" type="range" min="90" max="120"><b id="speedText"></b></label>' +
      '<label class="opt"><b class="left">Big phrase captions</b><input class="check" id="bold" type="checkbox"></label><label class="opt"><b class="left">Background music</b><input class="check" id="music" type="checkbox"></label><div class="gap"></div>' +
      button('save', ic('Check', 18) + 'Save to my mix', 'primary') +
      (existing ? button('delete', 'Delete reference', 'text') : ''),
  );
  fillEdit();
}
function fillEdit() {
  document
    .querySelectorAll('.picker button')
    .forEach((b) => b.setAttribute('aria-pressed', b.dataset.act === 'look-' + editing.look));
  $('#speed').value = Math.round(editing.speed * 100);
  $('#speedText').textContent = editing.speed + '×';
  $('#bold').checked = editing.bold;
  $('#music').checked = editing.music;
}
function fromLink(text, key = 'rush') {
  const url = instagram(text);
  if (!url) throw Error('Paste a valid Instagram Reel or post link.');
  return newRef('Instagram · ' + url.split('/').at(-2), key, { url });
}
async function analyzeFile(file, name) {
  let local = ++job;
  sheet('Reading the edit', '<p>Sampling motion and color on your device…</p>');
  try {
    const result = await measureFile(file);
    if (local === job && panel.open) edit(newRef(name, result.look, result));
  } catch (e) {
    if (local === job && panel.open) {
      showAdd();
      problem(e);
    }
  }
}
function commit(next) {
  refs = next.slice(0, 30);
  const stored = save();
  panel.close();
  render('inbox');
  notice(stored ? 'Mix updated' : 'Saved for this session only');
}
window.acceptShares = function (rows) {
  let next = refs.slice(),
    ids = [];
  for (const item of rows) {
    try {
      let r;
      if (item.link) {
        r = fromLink(item.link, item.look);
        next = next.filter((x) => x.url !== r.url);
      } else {
        const result = classify(item.stats);
        r = newRef('Shared video', result.look, result);
      }
      r.id = item.id;
      next = [r, ...next.filter((x) => x.id !== r.id)];
      ids.push(r.id);
    } catch {}
  }
  if (ids.length) {
    refs = next.slice(0, 30);
    const stored = save();
    stop();
    panel.close();
    render('inbox');
    notice(stored ? 'Shared reels added' : 'Storage unavailable. Saved in memory.');
    return stored ? ids : [];
  }
  return [];
};
let audio,
  source,
  frame,
  offset = 0,
  start = 0,
  isPlaying = false,
  version = 0,
  original = false;
function elapsed() {
  return isPlaying
    ? Math.min(film.seconds, offset + (audio.currentTime - start) * film.style.speed)
    : offset;
}
function pause() {
  version++;
  offset = elapsed();
  isPlaying = false;
  if (source) {
    source.stop();
    source.disconnect();
    source = null;
  }
  if ($('#playback'))
    $('#playback').innerHTML = ic(offset >= film.seconds ? 'RotateCcw' : 'Play', 22, true);
}
function stop() {
  pause();
  cancelAnimationFrame(frame);
  if (player.open) player.close();
  film.style = style;
}
async function resume() {
  if (!audio) audio = new AudioContext();
  const request = ++version;
  await audio.resume();
  const track = await Mix.buffer(film, film.style.music);
  if (request !== version || !player.open) return;
  if (offset >= film.seconds) offset = 0;
  source = audio.createBufferSource();
  source.buffer = track;
  source.connect(audio.destination);
  source.playbackRate.value = film.style.speed;
  start = audio.currentTime;
  source.start(0, offset);
  isPlaying = true;
  $('#playback').innerHTML = ic('Pause', 22, true);
}
function toggle() {
  if (isPlaying) pause();
  else
    resume().catch((e) => {
      pause();
      $('#mixlabel').textContent = 'Audio unavailable. Tap play to retry.';
    });
}
function seek(t) {
  const play = isPlaying;
  pause();
  offset = Math.max(0, Math.min(t, film.seconds));
  if (play) toggle();
}
function play() {
  original = false;
  offset = 0;
  film.style = style;
  player.innerHTML =
    '<div class="between"><div id="mixlabel" class="small"></div>' +
    (style.count ? button('compare', 'Compare original', 'pill') : '') +
    button('stop', ic('X', 19), 'circle', 'Close video') +
    '</div><canvas width="810" height="1440" id="screen" data-act="pause" aria-label="Play or pause narrated reel"></canvas><div class="row">' +
    button('prev', ic('SkipBack', 19), '', 'Previous chapter') +
    '<button data-act="pause" id="playback" aria-label="Play or pause">' +
    ic('Play', 22) +
    '</button>' +
    button('next', ic('SkipForward', 19), '', 'Next chapter') +
    '<input aria-label="Video position" type="range" id="seek" min="0" step=".01" value="0" max="' +
    film.seconds +
    '"><span id="time"></span></div>';
  player.showModal();
  const ctx = $('#screen').getContext('2d');
  const clock = (s) => '0:' + String(Math.floor(s)).padStart(2, '0');
  let before = -1,
    previous;
  function draw() {
    if (!player.open) return;
    let now = elapsed();
    if (isPlaying && now >= film.seconds) pause();
    if (before !== now || previous !== film.style) {
      Film.paint(ctx, film, now, true, true);
      $('#seek').value = now;
      $('#time').textContent =
        clock(now / film.style.speed) + ' / ' + clock(Math.ceil(film.seconds / film.style.speed));
      before = now;
      previous = film.style;
    }
    frame = requestAnimationFrame(draw);
  }
  $('#mixlabel').textContent = style.count ? 'My mix · ' + style.speed + '×' : 'Original · 1×';
  draw();
  toggle();
}
function action(key) {
  if (Object.hasOwn(tabs, key)) {
    render(key);
    return;
  }
  const [cmd, arg] = key.split('-');
  switch (cmd) {
    case 'play':
      play();
      break;
    case 'stop':
      stop();
      break;
    case 'pause':
      toggle();
      break;
    case 'compare': {
      const was = isPlaying;
      pause();
      original = !original;
      film.style = original ? looks.base : style;
      $('[data-act="compare"]').textContent = original ? 'Back to my mix' : 'Compare original';
      $('#mixlabel').textContent = original ? 'Original · 1×' : 'My mix · ' + style.speed + '×';
      if (was) toggle();
      break;
    }
    case 'next':
    case 'prev': {
      let ch = Film.at(film, elapsed());
      seek(
        film.chapters[ch.index + (cmd === 'next' ? 1 : -1)]?.start ??
          (cmd === 'next' ? film.seconds : 0),
      );
      break;
    }
    case 'sources':
      sheet(
        'Sources',
        '<p>October 2025 replay. Returns use closing prices, with no trades or distributions. Matched reports add context. They don’t establish what caused a price change.</p><div class="gap"></div>' +
          urlAnchor(
            'https://huggingface.co/datasets/mospira/sp500-daily-candles-2025',
            'Daily closing prices',
          ) +
          film.a.reports
            .flatMap((r) =>
              r.hits.map(
                (h) => '<p class="spaced">' + urlAnchor(h.url, escapeText(h.title)) + '</p>',
              ),
            )
            .join(''),
      );
      break;
    case 'stock': {
      const r = film.a.rows[arg];
      sheet(
        r.name,
        '<p>' +
          film.a.span.date +
          ', 2025 · ' +
          r.id +
          '</p><h1 class="spaced">' +
          cash(r.delta) +
          '</h1><p>Share price moved from ' +
          dollar(r.from) +
          ' to ' +
          dollar(r.to) +
          ' (' +
          rate(r.pctChange) +
          '). Your simulated ' +
          dollar(r.value) +
          ' position ended at ' +
          dollar(r.value + r.delta) +
          '.</p><div class="gap"></div>' +
          (r.news
            ? '<p class="spaced">' +
              reporting[r.news.key].join(' ') +
              '</p>' +
              urlAnchor(r.news.url, 'Read the announcement')
            : '<p>No matching report in this replay.</p>'),
      );
      break;
    }
    case 'add':
      showAdd();
      break;
    case 'how':
      sheet(
        'Sharing to Castle',
        '<h3>From Instagram</h3><p class="spaced">In the installed iPhone app, use Share → More → Castle AM when the system share sheet is available. Choose the edit you like and save. Reopen Castle AM to see it.</p><h3>In this preview</h3><p class="spaced">Copy a Reel link, then tap Add a reel and paste it. Pick a style. The app keeps the link without its tracking query.</p><h3>Automatic suggestions</h3><p class="spaced">Import your own clip from Photos or Files. A busy scene can look like a fast cut. Adjust any suggestion before saving. Only the style settings and a name are kept for imported videos.</p><p class="note">Up to 30 references are stored here. The oldest drops off when you save another. Delete any reference by tapping it.</p>' +
          button('add', 'Add a reel', 'primary'),
      );
      break;
    case 'upload':
      $('#movie').click();
      break;
    case 'link': {
      const r = fromLink($('#link').value);
      edit(refs.find((x) => x.url === r.url) || r);
      break;
    }
    case 'sample':
      sheet(
        arg === 'rush' ? 'On repeat' : 'Slow down',
        '<video id="demo" src="data:video/mp4;base64,' +
          samples[arg] +
          '" autoplay muted playsinline loop controls></video><p class="spaced">An original five-second clip. Run it through the same analyzer used for your videos.</p>' +
          button('read-' + arg, ic('Sparkles', 18) + 'Analyze this clip', 'primary'),
      );
      break;
    case 'read': {
      const data = Uint8Array.from(atob(samples[arg]), (ch) => ch.charCodeAt(0));
      analyzeFile(
        new Blob([data], { type: 'video/mp4' }),
        arg === 'rush' ? 'On repeat' : 'Slow down',
      );
      break;
    }
    case 'edit':
      edit(refs[arg]);
      break;
    case 'look':
      editing = {
        ...editing,
        look: arg,
        speed: looks[arg].speed,
        bold: looks[arg].bold,
        music: looks[arg].music,
      };
      fillEdit();
      break;
    case 'delete':
      commit(refs.filter((x) => x.id !== editing.id));
      break;
    case 'save':
      commit([
        {
          ...editing,
          on: true,
          speed: Number($('#speed').value) / 100,
          music: $('#music').checked,
          bold: $('#bold').checked,
        },
        ...refs.filter((x) => x.id !== editing.id),
      ]);
      break;
    case 'close':
      job++;
      panel.close();
      break;
  }
}
document.addEventListener('click', (e) => {
  const b = e.target.closest('[data-act]');
  if (b)
    try {
      action(b.dataset.act);
    } catch (err) {
      problem(err);
    }
});
document.addEventListener('change', (e) => {
  let el = e.target;
  if (el.id === 'movie' && el.files[0]) {
    let file = el.files[0];
    el.value = '';
    analyzeFile(file, file.name.slice(0, 64));
  }
  if (el.id === 'period') {
    period = el.value;
    render();
  }
  if (el.dataset.toggle !== undefined) {
    refs[el.dataset.toggle].on = el.checked;
    save();
    render('inbox', true);
  }
});
document.addEventListener('input', (e) => {
  if (e.target.id === 'speed') $('#speedText').textContent = e.target.value / 100 + '×';
  if (e.target.id === 'seek') seek(Number(e.target.value));
});
player.addEventListener('cancel', (e) => {
  e.preventDefault();
  stop();
});
panel.addEventListener('close', () => {
  if (!panel.open) panel.innerHTML = '';
});
document.addEventListener('visibilitychange', () => {
  if (document.hidden && player.open) pause();
});
document.fonts.ready.then(() => render(tab));
render();
