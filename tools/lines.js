// Enumerate the lines needed for the sample cuts. Optionally add real
// numeric narration for extra test cases before baking the offline atlas.
const fs = require('node:fs');
global.QUOTES = require('../assets/quotes.json');
global.FEED = require('../src/ledger.json');
Object.assign(global, require('../src/engine.js'));
const { draft, reporting, shortFacts } = require('../src/narration.js');
const presets = require('../src/presets.json');
if (process.argv[2]) presets.push({ holdings: JSON.parse(fs.readFileSync(process.argv[2], 'utf-8')) });
let lines = new Set([...Object.values(reporting), ...Object.values(shortFacts)].flat());
function take(book, d, full) {
  let a = analyze(book, d);
  for (let limit of [3, 2, 1]) {
    const chosen = choose(a, limit);
    for (const ch of [
      ...draft(a, chosen).chapters,
      ...(limit === 1 ? draft(a, chosen, true).chapters : []),
    ]) {
      for (const part of ch.pieces) {
        lines.add(part.alt);
        if (full) lines.add(part.text);
      }
    }
  }
}
for (let p of presets) for (let d of Object.keys(intervals)) take(p.holdings, d, true);
for (let d of Object.keys(intervals)) {
  for (let values of [
    { CASH: 100 },
    { MSFT: 1 },
    { GOOG: 1500 },
    { CMG: 1000 },
    { META: 1000 },
    { AMZN: 5000, META: 5000 },
    { AAPL: 0.01, V: 0.01 },
    { MSFT: 1, AMZN: 9, META: 10 },
    { XOM: 10, MSFT: 50, GOOG: 1 },
    { AAPL: 5, GOOG: 5, TSLA: 5, AMZN: 5, SBUX: 5, META: 5, CASH: 5, NVDA: 5, CMG: 5, AMD: 5 },
  ])
    take(values, d, false);
}
// Cover wording that depends on a combination of flags, including balanced and
// near-zero books. None of these sentences imply an unverified cause.
for (let s of [
  'Half your money was here.',
  'Half your money was in Amazon.',
  'Here’s how the share price changed.',
  'Its shares jumped nearly 10% after earnings.',
  'The surprise inside the box?',
  'This was your biggest loss.',
  'This was your biggest gain.',
  'This holding added to your balance.',
  'This holding pulled your balance down.',
  'Your position barely moved.',
  'The rest of your portfolio finished flat.',
  'The rest of your portfolio added to your balance.',
  'The rest of your portfolio pulled your balance down.',
  'Your balance ended right where it started.',
  'One stock gained more than the whole portfolio.',
  'One holding made up half your portfolio.',
  'Here’s how the gains added up.',
  'Here’s how it all added up.',
  'Here’s what moved your money.',
  'Here are the moves that mattered most.',
  'Three big moves are hiding in that number.',
])
  lines.add(s);
for (let span of Object.values(intervals))
  for (let adj of ['higher', 'lower'])
    lines.add('Your portfolio finished ' + adj + ' ' + span.when + '.');
for (let name of new Set(FEED.map((f) => (f.id === 'GOOGL' ? 'Google' : f.name))))
  for (let phr of [
    ' was your biggest gain.',
    ' was your biggest loss.',
    ' added to your balance.',
    ' reduced your balance.',
  ])
    lines.add(name + phr);
for (const v of Object.values(intervals))
  for (let what of ['gain', 'loss']) lines.add('Your ' + what + ' ' + v.when + '?');
for (const name of [
  ...FEED.map((f) => (f.id === 'GOOGL' ? 'Google' : f.name)),
  'This position',
  'Your other position',
  'Your other holdings',
]) {
  for (const verb of [' added', ' cost you']) lines.add(name + verb);
}
for (const line of ['That leaves you up', 'That leaves you down', 'less than $1.']) lines.add(line);
console.log(JSON.stringify([...lines]));
