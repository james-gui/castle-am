// Real-time independent 9:16 compositor. The same clock drives the actor, stats and subtitles.
const white = '#f9fbff',
  green = '#72f7ba',
  red = '#ff9484';
const sat = (a) => Math.max(0, Math.min(1, a));
const ease = (x) => 1 - (1 - sat(x)) ** 3;
const tone = (n) => (n === 0 ? white : n > 0 ? green : red);
function dailyChange(pct) {
  if (pct && Math.abs(pct) < 0.005) return (pct > 0 ? 'up ' : 'down ') + '<0.01%';
  return (pct < 0 ? '−' : pct > 0 ? '+' : '') + Math.abs(pct).toFixed(2) + '%';
}
function legible(hex) {
  const parts = [1, 3, 5].map((s) => parseInt(hex.slice(s, s + 2), 16));
  return parts[0] * 0.25 + parts[1] * 0.65 + parts[2] * 0.1 > 148 ? hex : '#fff48c';
}
function rounded(ctx, x, y, w, h, r, c) {
  ctx.beginPath();
  ctx.roundRect(x, y, w, h, r);
  ctx.fillStyle = c;
  ctx.fill();
}
function letter(
  ctx,
  txt,
  x,
  y,
  size,
  color,
  maxW,
  weight = 750,
  face = 'DM',
  align = 'center',
  space = -0.025,
) {
  ctx.save();
  ctx.font = weight + ' ' + size + 'px ' + face;
  ctx.letterSpacing = size * space + 'px';
  ctx.textBaseline = 'middle';
  ctx.textAlign = align;
  ctx.fillStyle = color;
  ctx.fillText(txt, x, y, maxW);
  ctx.restore();
}
function shade(ctx, stops) {
  const g = ctx.createLinearGradient(0, 0, 0, 800);
  for (const [x, color] of stops) g.addColorStop(x, color);
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, 450, 800);
}
function titles(ctx, story, s, t, style) {
  const ink = style.treatment === 'ink',
    pixel = style.treatment === 'pixel';
  const accent = legible(style.palette[0]);
  const move = s.id === 'lead' || s.id === 'second' || s.id === 'intro';
  const amount = move || s.id === 'recap';
  ctx.save();
  shade(ctx, [
    [0, '#03060de6'],
    [0.22, '#0508109c'],
    [0.33, '#04061000'],
    [0.59, '#03050c00'],
    [0.84, '#03050cbe'],
    [1, '#020406eb'],
  ]);
  ctx.fillStyle = white;
  ctx.save();
  ctx.translate(26, 29);
  ctx.scale(0.54, 0.54);
  ctx.fill(new Path2D('M1 38V2H10V11H16V2H24V11H30V2H39V38H26V29A6 6 0 0 0 14 29V38Z'));
  ctx.restore();
  letter(ctx, 'Castle', 55, 40, 20, white, 66, 850, 'DM', 'left', -0.06);
  letter(ctx, story.date, 425, 40, 13, '#e5e8ee', 183, 400, 'Mono', 'right', 0);
  const n = s.index,
    count = story.scenes.length;
  const w = (400 - (count - 1) * 4) / count;
  for (let i = 0; i < count; i++) {
    rounded(ctx, 25 + (w + 4) * i, 63, w, 2, 1, '#ffffff42');
    let value = i < n ? 1 : i === n ? sat(t / s.duration) : 0;
    if (value) rounded(ctx, 25 + (w + 4) * i, 63, w * value, 2, 1, white);
  }
  const e = ease(t / 0.35);
  ctx.save();
  ctx.translate(225, 140 + 10 * (1 - e));
  // Let the old ticker leave the screen before identifying the next holding.
  ctx.globalAlpha = s.index > 0 && style.cut !== 'hard' ? ease((t - 0.1) / 0.2) : 0.45 + 0.55 * e;
  // A prior position value is the holding's total, not the per-share close.
  const label = s.id === 'news' && s.title === 'Position size' && s.stat.startsWith('$')
    ? s.symbol + '  /  POSITION AT PRIOR CLOSE'
    : s.label;
  letter(ctx, label, 0, -41, 14, white, 392, 650, 'DM', 'center', 0.09);
  ctx.shadowColor = '#0006';
  ctx.shadowBlur = 12;
  ctx.shadowOffsetY = 2;
  let fs = s.stat.length > 10 ? 51 : 59;
  letter(
    ctx,
    s.stat,
    0,
    5,
    fs,
    amount ? tone(s.delta) : white,
    391,
    850,
    pixel ? 'Mono' : 'DM',
    'center',
    -0.055,
  );
  ctx.shadowBlur = 0;
  if (['lead', 'second', 'intro', 'outro'].includes(s.id)) {
    const subject = ['lead', 'second'].includes(s.id) ? s.symbol + ' stock' : 'Portfolio';
    const p = subject + '  ·  ' + dailyChange(s.changePct) + ' vs prior close';
    letter(ctx, p, 0, 48, 16, white, 378, 630, 'DM', 'center', 0);
  } else if (s.id === 'news' && s.source) {
    letter(
      ctx,
      s.source.source + '  ·  ' + (s.marketDate || s.source.publishedAt.slice(0, 10)),
      0,
      48,
      13,
      white,
      375,
      520,
      'DM',
      'center',
      0,
    );
  }
  ctx.restore();
  const phrase = s.phrases.find((p) => p.at <= s.at + t && p.end > s.at + t) || s.phrases.at(-1);
  if (phrase) {
    const pop = ease((s.at + t - phrase.at) / 0.12);
    ctx.save();
    const bold = style.type === 'kinetic',
      face = bold ? 'Black' : 'DM';
    const words = (bold ? phrase.text.toUpperCase() : phrase.text).split(/\s+/g);
    const size = bold ? 32 : 31,
      weight = bold ? 400 : 840;
    ctx.font = weight + ' ' + size + 'px ' + face;
    ctx.letterSpacing = -size * 0.025 + 'px';
    const measure = (s) => ctx.measureText(s).width;
    let split = words.length;
    if (measure(words.join(' ')) > 380 && words.length > 1) {
      let best = Infinity;
      for (let i = 1; i < words.length; i++) {
        let cost = Math.max(measure(words.slice(0, i).join(' ')), measure(words.slice(i).join(' ')));
        if (cost < best) {
          best = cost;
          split = i;
        }
      }
    }
    const lines = [words.slice(0, split), words.slice(split)].filter((v) => v.length);
    ctx.translate(225, 623 + (1 - pop) * (bold ? 8 : 4));
    const k = bold ? 0.94 + 0.06 * pop : 0.99 + 0.01 * pop;
    ctx.scale(k, k);
    for (let [i, line] of lines.entries()) {
      const str = line.join(' '),
        mw = measure(str),
        y = (i - (lines.length - 1) * 0.5) * (size + 5);
      ctx.save();
      ctx.translate(0, y);
      ctx.scale(Math.min(1, 388 / mw), 1);
      ctx.lineJoin = 'round';
      ctx.strokeStyle = ink ? '#070a12' : '#070a12da';
      ctx.lineWidth = bold ? 6 : 5;
      ctx.textAlign = 'left';
      ctx.textBaseline = 'middle';
      let x = -mw / 2;
      ctx.shadowColor = '#0008';
      ctx.shadowOffsetY = 3;
      ctx.shadowBlur = 5;
      ctx.strokeText(str, x, 0);
      ctx.shadowColor = 'transparent';
      let before = '';
      for (let [w, word] of line.entries()) {
        // Only the intro and stock beats narrate a single signed move. Recaps
        // can mention both winners and losers, and balances have no direction.
        const emphasis = bold && line.length > 1 && w === line.length - 1 && !/[0-9$%]/.test(str);
        ctx.fillStyle = move && (emphasis || /[$%]/.test(word)) ? tone(s.delta) :
          emphasis && s.source ? accent : white;
        ctx.fillText(word, x + measure(before), 0);
        before += word + ' ';
      }
      ctx.restore();
    }
    ctx.restore();
  }
  if (s.id === 'recap' && s.parts) {
    const parts = s.parts;
    const w = Math.min(68, 398 / parts.length);
    for (let [i, r] of parts.entries()) {
      let x = 225 + w * (i - (parts.length - 1) / 2);
      rounded(ctx, x - w / 2 + 1, 687, w - 2, 40, 8, '#0e141edb');
      letter(ctx, r.symbol, x, 699, 11, white, w - 6, 700, 'DM', 'center', 0.025);
      letter(
        ctx,
        (r.change < 0 ? '−' : r.change > 0 ? '+' : '') +
          '$' +
          Math.abs(r.change).toFixed(2),
        x,
        715,
        13,
        tone(r.change),
        w - 5,
      );
    }
  }
  letter(ctx, story.disclosure, 225, 756, 11.5, '#d1d9df', 398, 550, 'DM', 'center', 0.04);
  ctx.restore();
}
export function start(layer, w, h, story) {
  const canvas = document.createElement('canvas');
  canvas.width = w;
  canvas.height = h;
  const ctx = canvas.getContext('2d', { alpha: false, willReadFrequently: true });
  const base = layer.createLayer(w, h);
  const still = document.createElement('canvas');
  still.width = w;
  still.height = h;
  const last = still.getContext('2d', { alpha: false });
  const style = story.style;
  let active;
  function render(time, clean = false) {
    const s = story.scenes.find((q) => q.end > time) || story.scenes.at(-1);
    const local = Math.min(s.duration, Math.max(0, time - s.at));
    const fade = style.cut !== 'hard' && s.index > 0 && local < 0.26;
    if (fade && active !== s.index) {
      const prev = story.scenes[s.index - 1];
      last.drawImage(base.draw(prev, style, prev.duration, prev.end), 0, 0);
    }
    const bg = base.draw(s, style, local, time);
    ctx.save();
    if (fade) {
      ctx.drawImage(still, 0, 0);
      const p = ease(local / 0.26);
      if (style.cut === 'wipe') {
        ctx.beginPath();
        const x = (w + h * 0.15) * p;
        ctx.moveTo(0, 0);
        ctx.lineTo(x, 0);
        ctx.lineTo(x - h * 0.15, h);
        ctx.lineTo(0, h);
        ctx.clip();
      } else ctx.globalAlpha = p;
    }
    ctx.drawImage(bg, 0, 0, w, h);
    ctx.restore();
    if (!clean) {
      ctx.save();
      ctx.scale(w / 450, h / 800);
      titles(ctx, story, s, local, style);
      ctx.restore();
    }
    active = s.index;
    return canvas.toDataURL('image/jpeg', 0.957).split(',')[1];
  }
  window.renderFrame = render;
  window.renderBatch = (idx) => idx.map((t) => render(t));
}
