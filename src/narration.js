'use strict';
// Every authored line belongs to a fact, a price beat or an accounting beat.
// A reviewed full sentence is preferred. New dollar values can be assembled
// locally from recorded amounts. Large figures use a directional fallback.
const shortFacts = {
  AMZN: [
    'Cloud computing brought in 18% of Amazon’s sales.',
    'Its share of operating profit? Nearly two thirds.',
  ],
  META: ['A one-time tax charge cut profits by nearly $16 billion.', 'It was a non-cash expense.'],
  CMG: ['New stores helped lift sales 7.5%.', 'Sales at existing stores barely changed.'],
  WORK: [
    'Amazon plans to cut about 14,000 corporate jobs.',
    'Most affected workers got 90 days to apply internally.',
  ],
  DEAL: ['OpenAI committed $250 billion more to Microsoft’s cloud.', 'That’s future business.'],
};
const reporting = {
  AMZN: [
    'Amazon’s cloud business brought in just 18% of sales.',
    'Yet it earned nearly two thirds of Amazon’s operating profit.',
  ],
  META: [
    'Meta recorded a one-time tax charge of nearly $16 billion.',
    'It reduced reported profit, without a cash payment.',
  ],
  CMG: [
    'Chipotle opened 84 restaurants. Total sales grew 7.5%.',
    'At existing restaurants, sales barely moved.',
  ],
  GOOGL: [
    'Google Cloud grew revenue by 34%.',
    'That’s more than twice the growth at its parent company, Alphabet.',
  ],
  MSFT: [
    'Microsoft’s Azure and other cloud services grew revenue by 40%.',
    'Sales across the company rose 18%.',
  ],
  AAPL: [
    'Apple’s sales climbed 8% from a year earlier.',
    'After adjusting for a tax charge last year, earnings per share rose 13%.',
  ],
  SBUX: [
    'At Starbucks in the U.S., the average order grew 1%.',
    'There were 1% fewer orders, leaving sales flat.',
  ],
  CVX: [
    'Chevron produced 21% more oil and gas.',
    'But lower oil prices and acquisition costs hurt profits.',
  ],
  XOM: ['Exxon’s profit fell about 12%.', 'With fewer shares left, earnings per share fell less.'],
  V: ['Visa processed 10% more transactions.', 'Its revenue grew a little faster, at 12%.'],
  WORK: [
    'Amazon announced plans to cut about 14,000 corporate jobs.',
    'Most affected workers had 90 days to look for another role inside Amazon.',
  ],
  DEAL: [
    'OpenAI agreed to buy another $250 billion in cloud services from Microsoft.',
    'That’s a commitment to future spending.',
  ],
  NVDA: [
    'Nvidia announced plans to invest $1 billion in Nokia.',
    'They want to put AI chips inside mobile networks.',
  ],
  PRICE: ['There’s no matching report in this replay.'],
};

function piece(kind, text, alt = text, pause = 0.32) {
  return { kind, text, alt, pause };
}
const spokenName = (r) => (r.issuer === 'GOOGL' ? 'Google' : r.name);
const wholeUSD = (n) => (Math.abs(n) < 1 ? 'less than $1' : dollar(n, 0));
const verb = (d) => (d > 0 ? 'added' : d < 0 ? 'cost you' : 'was flat');
function headlines(a, selected) {
  const lead = selected[0],
    net = a.delta,
    win = net >= 0;

  const whenFull = a.span.when;
  const tally = net > 0 ? 'gained' : 'lost';
  const flat = Math.abs(net) < 0.005;
  const amount = wholeUSD(net);
  const countLead = a.rows.length === 100 ? 'Your 100 stocks' : 'Your portfolio';
  let open = piece(
    'open',
    flat
      ? 'Your portfolio finished flat.'
      : countLead + ' ' + tally + ' ' + amount + ' ' + whenFull + '.',
    flat
      ? 'Your portfolio finished flat.'
      : 'Your portfolio finished ' + (win ? 'higher' : 'lower') + ' ' + whenFull + '.',
  );
  if (!flat)
    open.amount = { lead: 'Your ' + (win ? 'gain' : 'loss') + ' ' + whenFull + '?', value: net };
  let hooks = [];
  const twist =
    lead &&
    Math.sign(lead.delta) === Math.sign(net) &&
    Math.abs(lead.delta) > Math.abs(net) + 0.99 &&
    Math.abs(lead.delta) > 1;
  if (twist && a.rows.length < 5 && selected.length === 1 && win) {
    hooks.push(
      piece(
        'hook',
        'So how did ' + spokenName(lead) + ' alone add ' + wholeUSD(lead.delta) + '?',
        'One stock gained more than the whole portfolio.',
      ),
    );
  } else if (a.rows.length === 100 && selected.length === 3) {
    hooks.push(piece('hook', 'Three big moves are hiding in that number.'));
  } else if (a.rows.length >= 9 && selected.length > 1) {
    hooks.push(piece('hook', 'Here are the moves that mattered most.'));
  } else if (a.rows.length > 1 && lead && lead.weight === 50 && lead.value > a.rows[1].value) {
    hooks.push(
      piece(
        'hook',
        'Half your money started in ' + spokenName(lead) + '.',
        'One holding made up half your portfolio.',
      ),
    );
  } else if (lead && a.rows.length > 1) {
    hooks.push(piece('hook', 'Here’s what moved your money.'));
  }
  return [open, ...hooks];
}
function business(a, r, selected, quick = false) {
  const up = r.delta > 0,
    flat = Math.abs(r.delta) < 0.005,
    story = r.news?.key || 'PRICE',
    name = spokenName(r);
  const lead = r === selected[0],
    value = wholeUSD(r.delta);
  const neutral = flat
    ? 'Your position barely moved.'
    : lead
      ? 'This was your biggest ' + (up ? 'gain.' : 'loss.')
      : up
        ? 'This holding added to your balance.'
        : 'This holding pulled your balance down.';
  const base =
    !flat && a.n > 1 && FEED.some((f) => f.id === r.issuer)
      ? name +
        (lead
          ? up
            ? ' was your biggest gain.'
            : ' was your biggest loss.'
          : up
            ? ' added to your balance.'
            : ' reduced your balance.')
      : neutral;
  let price = flat ? name + ' finished flat.' : name + ' ' + verb(r.delta) + ' ' + value + '.';
  if (
    !quick &&
    a.rows.length <= 4 &&
    selected.length === 1 &&
    r.weight === 50 &&
    up &&
    a.delta < r.delta - 1 &&
    a.delta > 0
  )
    price = 'Half your money was in ' + name + '.';
  let lines = [
    piece('price', price, price.startsWith('Half ') ? 'Half your money was here.' : base, 0.22),
  ];
  if (!flat && !price.startsWith('Half ')) {
    const subject = FEED.some((f) => f.id === r.issuer) ? name : 'This position';
    lines[0].amount = { lead: subject + ' ' + verb(r.delta), value: r.delta };
  }
  if (story === 'PRICE') {
    if (!flat && !quick)
      lines.push(
        piece(
          'move',
          'The share price ' + (up ? 'rose ' : 'fell ') + Math.abs(r.pctChange).toFixed(2) + '%.',
          'Here’s how the share price changed.',
        ),
      );
    lines.push(piece('a', reporting.PRICE[0]));
    return lines;
  }
  if (!quick && selected.length === 1 && story === 'AMZN') {
    if (!flat)
      lines.push(
        piece(
          'move',
          r.pctChange > 9 && r.pctChange < 10
            ? 'Its shares jumped nearly 10% after earnings.'
            : 'Its stock ' +
                (up ? 'rose ' : 'fell ') +
                Math.abs(r.pctChange).toFixed(2) +
                '% ' +
                a.span.when +
                '.',
          'Here’s how the share price changed.',
        ),
      );
    lines.push(piece('unbox', 'The surprise inside the box?', undefined, 0.24));
  }
  if (!quick && selected.length === 1 && story !== 'AMZN' && !flat)
    lines.push(
      piece(
        'move',
        'Its shares ' + (up ? 'rose ' : 'fell ') + Math.abs(r.pctChange).toFixed(2) + '%.',
        'Here’s how the share price changed.',
      ),
    );
  const facts =
    (quick || selected.length > 1) && shortFacts[story] ? shortFacts[story] : reporting[story];
  lines.push(piece('a', facts[0], undefined, 0.26), piece('b', facts[1], undefined, 0.38));
  return lines;
}
function finish(a, selected, rest) {
  const lines = [],
    short = rest.parts.length,
    other = rest.delta,
    end = wholeUSD(a.delta);
  if (short && selected.length) {
    let who;
    if (short === 1) who = spokenName(rest.parts[0]);
    else if (short === 2 && a.rows.length === 3)
      who =
        rest.parts.map((r) => (r.issuer === 'GOOGL' ? 'Google' : r.name)).join(' and ') + ' together';
    else who = 'The other ' + short + ' holdings';
    const action = other < 0 ? 'lost' : 'gained';
    if (Math.abs(other) < 0.005) lines.push(piece('rest', 'The rest of your portfolio finished flat.'));
    else
      lines.push(
        piece(
          'rest',
          who + ' ' + action + ' ' + wholeUSD(other) + '.',
          'The rest of your portfolio ' +
            (other > 0 ? 'added to your balance.' : 'pulled your balance down.'),
        ),
      );
  }
  if (lines.length && Math.abs(other) >= 0.005) {
    const subject = short === 1 ? 'Your other position' : 'Your other holdings';
    lines[0].amount = { lead: subject + (other > 0 ? ' added' : ' cost you'), value: other };
  }
  const same = Math.abs(a.delta) < 0.005;
  const wrap = same
    ? 'Your balance ended right where it started.'
    : 'That leaves you ' + (a.delta > 0 ? 'up ' : 'down ') + end + '.';
  const alt = same
    ? wrap
    : a.delta > 0
      ? 'Here’s how the gains added up.'
      : 'Here’s how it all added up.';
  lines.push(piece('net', wrap, alt, 1.12));
  if (!same)
    lines.at(-1).amount = {
      lead: a.delta > 0 ? 'That leaves you up' : 'That leaves you down',
      value: a.delta,
    };
  return lines;
}
function draft(a, selected, quick = false) {
  const { other, lines } = recap(a, selected);
  const chapters = [
    { id: 'OPEN', title: 'Your portfolio', pieces: headlines(a, selected).slice(0, quick ? 1 : 2) },
  ];
  for (const r of selected)
    chapters.push({
      id: r.news?.key || 'PRICE',
      title: r.news?.title || 'The price move',
      row: r,
      pieces: business(a, r, selected, quick),
    });
  let final = finish(a, selected, other);
  if (quick && final.length > 1) final = [{ ...final[0], kind: 'net', pause: 1.15 }];
  chapters.push({ id: 'END', title: 'The bottom line', pieces: final });
  return { a, selected, other, lines, chapters };
}
// An amount is read in an American English rhythm. A small overlap uses the
// quiet at the edge of each take. The codec delay itself is removed by Mix.
function amountParts(n) {
  if (!Number.isFinite(n) || Math.abs(n) < 0.005) return null;
  if (Math.abs(n) < 1) return ['less than $1.'];
  let v = Math.round(Math.abs(n));
  if (v >= 10000) return null;
  let k = Math.floor(v / 1000),
    h = Math.floor((v % 1000) / 100),
    u = v % 100,
    keys = [];
  if (k) keys.push('@' + k + 'k' + (h || u ? ',' : '.'));
  if (h) keys.push('@' + h + 'h' + (u ? ',' : '.'));
  if (u) keys.push('@' + u + 'd');
  return keys;
}
function chooseAudio(p, bank) {
  if (Object.hasOwn(bank, p.text))
    return { actual: p.text, clips: [{ key: p.text, dt: 0 }], length: bank[p.text].length };
  if (p.amount) {
    const { lead, value } = p.amount,
      money = amountParts(value);
    if (money && [lead, ...money].every((k) => Object.hasOwn(bank, k))) {
      let len = bank[lead].length;
      const clips = [{ key: lead, dt: 0 }];
      for (let [j, key] of money.entries()) {
        len += j ? -0.071 : lead.endsWith('?') ? 0.13 : -0.029;
        clips.push({ key, dt: len });
        len += bank[key].length;
      }
      return { actual: lead + ' ' + wholeUSD(value) + '.', clips, length: len };
    }
  }
  const alt = bank[p.alt];
  if (!alt) throw Error('Missing voice take for ' + p.alt);
  return { actual: p.alt, clips: [{ key: p.alt, dt: 0 }], length: alt.length };
}
function timeFilm(f, bank) {
  let t = 0,
    cues = [];
  for (let [i, ch] of f.chapters.entries()) {
    ch.start = t;
    ch.index = i;
    ch.beats = {};
    t += i === 0 ? 0.23 : 0.14;
    for (let p of ch.pieces) {
      const take = chooseAudio(p, bank);
      p.actual = take.actual;
      p.at = t;
      p.length = take.length;
      p.stop = t + take.length;
      p.clips = take.clips;
      p.chapter = i;
      ch.beats[p.kind] = t - ch.start;
      cues.push(p);
      t = p.stop + p.pause;
    }
    ch.stop = t;
    ch.duration = t - ch.start;
  }
  f.seconds = t;
  f.cues = cues;
  return f;
}
function makeFilm(input, period = 'fri', mode = 'auto', bank = BANK) {
  let a = analyze(input, period);
  let chosen = choose(a, mode === 'quick' ? 1 : 3),
    f;
  for (;;) {
    f = timeFilm(draft(a, chosen, mode === 'quick'), bank);
    if (f.seconds <= 42 || chosen.length <= 1) break;
    chosen.pop().reason = 'Time limit';
  }
  f.mode = mode;
  return f;
}
if (typeof module !== 'undefined')
  module.exports = { draft, timeFilm, makeFilm, reporting, shortFacts, amountParts };
