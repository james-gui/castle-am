'use strict';
const assert = require('node:assert/strict');
global.QUOTES = require('../assets/quotes.json');
global.FEED = require('../src/ledger.json');
global.BANK = require('../assets/voice.json');
Object.assign(global, require('../src/engine.js'));
const { makeFilm, reporting, shortFacts, amountParts } = require('../src/narration.js');
const presets = require('../src/presets.json');
const small = presets[0].holdings,
  wide = presets[1].holdings;
const near = (a, b, eps = 1e-6) => assert(Math.abs(a - b) < eps, a + ' != ' + b);
const ids = (f) => f.selected.map((r) => r.news?.key || 'PRICE');
assert.deepEqual(
  readBook('Ticker,USD\namzn, 2000\ngoogl, $800\nGOOGL,$1,000.25\nmsft\t50\nBRK-B,3100'),
  { AMZN: 2000, GOOGL: 1800.25, MSFT: 50, 'BRK.B': 3100 },
);
for (let s of [
  '',
  'AMZN,0',
  'AMZN,-1',
  'AMZN,0.999',
  'AMZN,1e9',
  'GOOGL,NaN',
  'AMZN,1000000000000',
  '<svg>,400',
  '__proto__,1',
  'HELDOUT,900',
  'AMZN,100\nunknown999,5',
])
  assert.throws(() => readBook(s));
const daily = makeFilm(small, 'fri'),
  big = makeFilm(wide, 'week');
assert.equal(daily.a.n, 3);
near(daily.a.end, 10445.8918841);
assert.deepEqual(ids(daily), ['AMZN']);
near(daily.selected[0].delta, 479.22462533);
near(daily.other.delta, -33.33274122);
assert.equal(daily.a.reports.length, 1);
assert.deepEqual(ids(makeFilm(small, 'tue')), ['WORK', 'DEAL']);
assert.deepEqual(ids(makeFilm(small, 'thu')), ['PRICE', 'GOOGL', 'MSFT']);
assert.deepEqual(ids(makeFilm(small, 'week')), ['AMZN', 'GOOGL', 'MSFT']);
assert.deepEqual(ids(makeFilm(small, 'wed')), ['PRICE']);
assert.deepEqual(ids(big), ['AMZN', 'META', 'CMG']);
assert.equal(big.a.reportCount, 13);
assert.equal(big.a.reports.length, 11);
assert.equal(big.a.n, 100);
assert.equal(big.a.up, 38);
assert.equal(big.a.down, 62);
assert.equal(big.other.parts.length, 97);
assert.equal(big.other.delta.toFixed(2), '41.18');
assert.equal(big.a.end.toFixed(2), '9980.67');
assert.equal(big.lines.length, 4);
near(big.selected[2].weight, 2.9);
near(big.selected[2].delta, -66.8852, 0.0001);
assert(!big.selected.some((r) => r.id === 'MSFT'));
assert.deepEqual(ids(makeFilm(wide, 'week', 'quick')), ['AMZN']);
assert.equal(makeFilm(wide, 'week', 'quick').other.parts.length, 99);
assert(makeFilm(small, 'fri', 'quick').seconds < 20);
assert(makeFilm(small, 'fri').seconds < 31);
assert(big.seconds < 41);
assert.deepEqual(ids(makeFilm({ MSFT: 9500, GOOGL: 450, AMZN: 50 }, 'fri')), ['PRICE']);
assert.deepEqual(ids(makeFilm({ AMZN: 1000, CVX: 7800, AAPL: 200 }, 'fri')).slice(0, 2), [
  'CVX',
  'AMZN',
]);
const two = analyze({ GOOG: 400, GOOGL: 800 }, 'week');
assert.equal(two.lots.length, 2);
assert.equal(two.rows.length, 1);
assert.equal(two.reportCount, 1);
near(
  two.delta,
  400 * (QUOTES.prices.GOOG[6] / QUOTES.prices.GOOG[1] - 1) +
    800 * (QUOTES.prices.GOOGL[6] / QUOTES.prices.GOOGL[1] - 1),
);
const dupe = analyze({ AMZN: 100 }, 'week', [...FEED, ...FEED]);
assert.equal(dupe.reportCount, 2);
assert.equal(dupe.rows[0].news.key, 'AMZN');
assert.equal(dupe.rows[0].hits[1].key, 'WORK');
const altered = analyze(
  wide,
  'week',
  FEED.map((f) => ({ ...f, a: 9999, b: -9999 })),
);
near(altered.delta, big.a.delta);
assert.deepEqual(
  choose(altered).map((r) => r.id),
  big.selected.map((r) => r.id),
);
assert.equal(routeGate({ hour: 4 }), 'outside');
assert.equal(routeGate({ hour: 5 }), 'brief');
assert.equal(routeGate({ hour: 11 }), 'outside');
assert.equal(routeGate({ hour: 8, seen: true }), 'seen');
assert.equal(routeGate({ hour: 9, available: false }), 'quiet');
assert.equal(routeGate({ hour: 7, enabled: false }), 'off');
assert.deepEqual(
  new Set(FEED.map((f) => f.key)),
  new Set(Object.keys(reporting).filter((k) => k !== 'PRICE')),
);
for (let r of [...Object.values(reporting), ...Object.values(shortFacts)])
  for (let line of r) assert(BANK[line], line);
assert.deepEqual(amountParts(9218.77), ['@9k,', '@2h,', '@19d']);
assert.deepEqual(amountParts(-222.65), ['@2h,', '@23d']);
assert.deepEqual(amountParts(2800.04), ['@2k,', '@8h.']);
assert.deepEqual(amountParts(5000), ['@5k.']);
assert.deepEqual(amountParts(0.03), ['less than $1.']);
assert.equal(amountParts(10000), null);
for (let v = 1; v < 10000; v++) {
  let parts = amountParts(v),
    n = 0;
  for (let k of parts) {
    assert(BANK[k], k);
    n += parseInt(k.slice(1)) * (k.includes('k') ? 1000 : k.includes('h') ? 100 : 1);
  }
  assert.equal(n, v);
}
const custom = makeFilm({ AMZN: 4352, GOOGL: 1713, MSFT: 1551, CASH: 102 }, 'fri');
assert(custom.cues.some((c) => c.clips.length >= 3));
assert(custom.cues[0].actual.includes('$' + Math.round(custom.a.delta)));
let checked = 0,
  maxRuntime = 0;
function verify(book, period, mode, full = false) {
  const film = makeFilm(book, period, mode);
  const { a, selected, lines, chapters, seconds, cues } = film;
  checked++;
  near(
    lines.reduce((n, r) => n + r.delta, 0),
    a.delta,
  );
  near(
    lines.reduce((n, r) => n + r.value, 0),
    a.start,
  );
  near(
    lines.reduce((n, r) => n + r.weight, 0),
    100,
  );
  assert.equal(new Set(selected.map((r) => r.issuer)).size, selected.length);
  assert(selected.length <= (mode === 'quick' ? 1 : 3));
  if (Math.abs(a.impact[0]?.delta) > 0.01) assert.equal(a.impact[0], selected[0]);
  assert(lines.length <= 4);
  assert(
    selected.every((r) => !r.news || (r.news.session > a.span.start && r.news.session <= a.span.end)),
  );
  assert.equal(chapters.length, selected.length + 2);
  assert(Number.isFinite(seconds) && seconds <= 42);
  maxRuntime = Math.max(seconds, maxRuntime);
  let prev = -1;
  for (let c of cues) {
    assert(c.at > prev && c.length > 0.25 && c.stop <= seconds);
    assert(c.clips.length > 0);
    for (let clip of c.clips) assert(BANK[clip.key]?.data.length > 500, c.actual + ' ' + clip.key);
    const last = c.clips.at(-1);
    near(last.dt + BANK[last.key].length, c.length);
    if (full) assert.equal(c.text, c.actual);
    prev = c.stop;
  }
}
for (let p of presets)
  for (let d of Object.keys(intervals)) for (let m of ['auto', 'quick']) verify(p.holdings, d, m, true);
const all = Object.keys(QUOTES.prices);
for (let book of [
  { CASH: 100 },
  { AAPL: 0.01 },
  { MSFT: 200, GOOGL: 100, GOOG: 50, CASH: 500 },
  { AMZN: 1, MSFT: 1, GOOG: 1 },
  { AMZN: 5000000000, META: 5000000000 },
  Object.fromEntries(all.map((s) => [s, 1])),
]) {
  for (let d of Object.keys(intervals)) for (let m of ['auto', 'quick']) verify(book, d, m);
}
for (let s of all) verify({ [s]: 219.39 }, 'week', 'auto');
let seed = 813881;
const rand = () => (seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0) / 2 ** 32;
const featured = FEED.map((f) => f.id);
for (let i = 0; i < 900; i++) {
  let book = {};
  for (let j = 0, n = 1 + Math.floor(rand() * 130); j < n; j++) {
    const arr = rand() < 0.25 ? featured : all;
    book[arr[Math.floor(rand() * arr.length)]] = Math.ceil(rand() * 3000000) / 100;
  }
  verify(book, Object.keys(intervals)[i % 5], i % 3 ? 'auto' : 'quick');
}
console.log(
  checked +
    ' reels verified. Longest ' +
    maxRuntime.toFixed(2) +
    's. Price math, coverage, selections, cue order and voice fallback passed.',
);
