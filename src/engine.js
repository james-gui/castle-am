'use strict';
// Prices are six snapshots in USD. A user's numbers are starting amounts for
// the chosen interval, so a new interval restarts the hypothetical investment.
const intervals = {
  fri: { start: 30, end: 31, label: 'Friday', when: 'on Friday', date: 'Oct 31', short: 'Fri 31' },
  thu: { start: 29, end: 30, label: 'Thursday', when: 'on Thursday', date: 'Oct 30', short: 'Thu 30' },
  wed: {
    start: 28,
    end: 29,
    label: 'Wednesday',
    when: 'on Wednesday',
    date: 'Oct 29',
    short: 'Wed 29',
  },
  tue: { start: 27, end: 28, label: 'Tuesday', when: 'on Tuesday', date: 'Oct 28', short: 'Tue 28' },
  week: { start: 24, end: 31, label: 'Full week', when: 'this week', date: 'Oct 27–31', short: 'Week' },
};
const symbolOf = (v) =>
  String(v)
    .trim()
    .toUpperCase()
    .replace(/^([A-Z]+)-([A-Z])$/, '$1.$2');
const issuerOf = (id) => (id === 'GOOG' ? 'GOOGL' : id);
const sumOf = (arr, f) => arr.reduce((sum, row) => sum + f(row), 0);
const byImpact = (a, b) =>
  Math.abs(b.delta) - Math.abs(a.delta) || b.value - a.value || a.id.localeCompare(b.id);
const bySize = (a, b) => b.value - a.value || a.id.localeCompare(b.id);
const dollar = (d, dec = 2) =>
  '$' + Math.abs(d).toLocaleString('en-US', { minimumFractionDigits: dec, maximumFractionDigits: dec });
const sign = (d) => (d > 0 ? '+' : d < 0 ? '−' : '');
const cash = (d, dec = 2) =>
  sign(Math.abs(d) < 0.005 ? 0 : d) + dollar(d, Math.abs(d) < 1 && dec === 0 ? 2 : dec);
const rate = (d, dec = 2) => sign(Math.abs(d) < 0.005 ? 0 : d) + Math.abs(d).toFixed(dec) + '%';
const pct = (n) =>
  n > 0 && n < 0.05 ? '<0.1%' : n > 99.95 && n < 100 - 1e-8 ? '>99.9%' : Number(n.toFixed(1)) + '%';
const count = (n, noun, plural = noun + 's') => n + ' ' + (n === 1 ? noun : plural);
const moneyShort = (d, plus = true) =>
  (plus ? sign(Math.abs(d) < 0.005 ? 0 : d) : '') +
  (Math.abs(d) >= 1e9
    ? '$' + +Math.abs(d / 1e9).toFixed(2) + 'B'
    : Math.abs(d) >= 1e6
      ? '$' + +Math.abs(d / 1e6).toFixed(2) + 'M'
      : dollar(d, Math.abs(d) < 1 && Math.abs(d) > 0.004 ? 2 : 0));
const cname = (id) =>
  ({ GOOGL: 'Alphabet', GOOG: 'Alphabet', CASH: 'Cash' })[id] || QUOTES.prices[id]?.[0] || id;
const legalAmount = (s) =>
  /^\$?(?:[0-9]+|[0-9]{1,3}(?:,[0-9]{3})+)(?:\.[0-9]{1,2})?$/.test(String(s).trim());
function readBook(input) {
  const rows =
    typeof input === 'string'
      ? input
          .split(/\r?\n/)
          .map((s) => s.trim())
          .filter(Boolean)
          .map((line, i) => {
            const clean = line.replace(/^"([A-Za-z.-]+)"\s*(,|\t)\s*"([^"]+)"$/, '$1,$3');
            if (
              i === 0 &&
              /^(?:symbol|ticker)[\s,;]+(?:value|amount|weight|usd|market value)/i.test(clean)
            )
              return null;
            const match = clean.match(/^([A-Za-z][A-Za-z0-9.-]{0,11})(?:\s*[,;]\s*|\s+)(.+)$/);
            if (!match)
              throw Error('Check row ' + (i + 1) + '. Use one symbol and an amount, like AMZN,5000.');
            return match.slice(1);
          })
          .filter(Boolean)
      : Array.isArray(input)
        ? input
        : Object.entries(input);
  let book = Object.create(null),
    unknown = [];
  for (let [raw, x] of rows) {
    let id = symbolOf(raw);
    if (id !== 'CASH' && !Object.hasOwn(QUOTES.prices, id)) {
      unknown.push(id);
      continue;
    }
    if (!legalAmount(x)) throw Error('Use a dollar amount with up to two decimals for ' + id + '.');
    let cents = Math.round(Number(String(x).replace(/[$,]/g, '')) * 100);
    if (cents > 1e12) throw Error('Please enter $10 billion or less per position.');
    if (cents) book[id] = (book[id] || 0) + cents;
  }
  if (unknown.length)
    throw Error(
      'No replay prices for ' +
        [...new Set(unknown)].slice(0, 5).join(', ') +
        '. Check the symbol list. Your portfolio is unchanged.',
    );
  let total = sumOf(Object.values(book), (v) => v);
  if (!total) throw Error('Add a holding with a positive amount.');
  if (total > 1e12) throw Error('Keep your sample below $10 billion.');
  return Object.fromEntries(Object.entries(book).map(([k, v]) => [k, v / 100]));
}
// Multiple shares of one issuer stay separate in the ledger, then combine
// for storytelling. GOOG never gets GOOGL's price series.
function analyze(input, period = 'fri', feed = FEED) {
  const book = readBook(input);
  const span = intervals[period];
  if (!span) throw Error('Choose a replay period.');
  const prices = QUOTES.prices,
    start = sumOf(Object.values(book), (v) => v);
  const idx1 = 1 + QUOTES.dates.indexOf(span.start),
    idx2 = 1 + QUOTES.dates.indexOf(span.end);
  const lots = Object.entries(book)
    .map(([id, value]) => {
      let q = prices[id],
        from = q ? q[idx1] : 1,
        to = q ? q[idx2] : 1,
        pctChange = (to / from - 1) * 100;
      return {
        id,
        name: cname(id),
        value,
        from,
        to,
        pctChange,
        delta: (value * pctChange) / 100,
        weight: (value / start) * 100,
      };
    })
    .sort(bySize);
  const groups = new Map();
  for (const r of lots) {
    const id = issuerOf(r.id);
    if (!groups.has(id)) groups.set(id, []);
    groups.get(id).push(r);
  }
  let rows = [];
  let sourceIDs = new Set();
  for (const [issuer, parts] of groups) {
    const value = sumOf(parts, (p) => p.value),
      delta = sumOf(parts, (p) => p.delta);
    const hits = feed
      .filter((f) => f.id === issuer && f.session > span.start && f.session <= span.end)
      .sort((a, b) => b.session - a.session || b.day - a.day || a.key.localeCompare(b.key))
      .filter((r) => {
        const k = issuer + '|' + r.url;
        if (sourceIDs.has(k)) return false;
        sourceIDs.add(k);
        return true;
      });
    rows.push({
      id: parts[0].id,
      issuer,
      parts,
      code: parts.map((p) => p.id).join(' + '),
      name: cname(parts[0].id),
      value,
      weight: (value / start) * 100,
      delta,
      pctChange: (delta / value) * 100,
      hits,
      news: hits[0] || null,
    });
  }
  rows.sort(bySize);
  const stock = rows.filter((r) => r.id !== 'CASH'),
    n = stock.length,
    delta = sumOf(rows, (r) => r.delta);
  const impact = stock.slice().sort(byImpact);
  const reports = impact.filter((r) => r.news);
  return {
    period,
    span,
    book,
    rows,
    lots,
    n,
    start,
    end: start + delta,
    delta,
    ret: (delta / start) * 100,
    impact,
    up: stock.filter((r) => r.delta > 0).length,
    down: stock.filter((r) => r.delta < 0).length,
    reportCount: sumOf(reports, (r) => r.hits.length),
    reports,
    gross: sumOf(stock, (r) => Math.abs(r.delta)),
  };
}
// Absolute price contribution (dollars, either sign) is the ordering signal.
// No business growth rate enters return math. Source matching is time-bounded.
// One leading price-only explanation is allowed. A shared topic can take a
// second place in a short book, but otherwise gives way to a distinct story.
function choose(analysis, limit = 3) {
  const { impact, start, reports } = analysis,
    first = impact[0],
    candidates = [];
  if (first && !first.news && Math.abs(first.delta) >= 0.005) candidates.push(first);
  for (let r of reports) {
    if (r === first || Math.abs(r.delta) / start + 1e-12 >= 0.0005 || r.weight >= 10)
      candidates.push(r);
    else r.reason = 'Small relative move';
  }
  candidates.sort(byImpact);
  let primary = [],
    deferred = [],
    topics = new Set();
  for (let r of candidates) {
    const topic = r.news?.topic;
    if (topic && topics.has(topic)) {
      deferred.push(r);
      continue;
    }
    if (topic) topics.add(topic);
    primary.push(r);
  }
  const ordered = primary.concat(deferred),
    chosen = ordered.slice(0, limit);
  for (let r of impact) {
    r.rank = impact.indexOf(r) + 1;
    if (chosen.includes(r)) r.reason = r.news ? 'In reel' : 'Price only';
    else if (deferred.includes(r)) r.reason = 'Similar topic';
    else if (ordered.includes(r)) r.reason = 'Outside story limit';
    else if (!r.news) r.reason = 'No matched story';
  }
  return chosen;
}
function recap(a, selected) {
  const rest = a.rows.filter((r) => !selected.includes(r));
  const other = {
    id: 'REST',
    name: rest.length === 1 ? rest[0].name : 'Other ' + rest.length,
    code: rest.length === 1 ? rest[0].code : count(rest.length, 'holding'),
    parts: rest,
    weight: sumOf(rest, (r) => r.weight),
    delta: sumOf(rest, (r) => r.delta),
    value: sumOf(rest, (r) => r.value),
  };
  let lines =
    a.rows.length <= 4
      ? [...selected, ...rest.sort(byImpact)]
      : [...selected, ...(rest.length ? [other] : [])];
  if (!selected.length) lines = a.rows.length <= 4 ? a.rows.slice() : [other];
  return { other, lines };
}
function routeGate({ enabled = true, hour = 7, seen = false, available = true }) {
  return !enabled
    ? 'off'
    : hour < 5 || hour >= 11
      ? 'outside'
      : seen
        ? 'seen'
        : !available
          ? 'quiet'
          : 'brief';
}
if (typeof module !== 'undefined')
  module.exports = {
    intervals,
    readBook,
    analyze,
    choose,
    recap,
    dollar,
    cash,
    rate,
    moneyShort,
    pct,
    routeGate,
  };
