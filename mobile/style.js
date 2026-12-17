'use strict';
const seed = {
  AMZN: 2500,
  GOOGL: 1650,
  MSFT: 1500,
  META: 1200,
  AAPL: 1050,
  NVDA: 950,
  CMG: 650,
  V: 500,
};
const looks = {
  base: {
    name: 'Original',
    color: '#ffdc50',
    night: '#29265c',
    world: null,
    speed: 1,
    bold: false,
    music: true,
  },
  rush: {
    name: 'Fast cuts',
    color: '#cbff49',
    night: '#5513ba',
    world: ['#e6ffaa', '#c8fb50'],
    speed: 1.15,
    bold: true,
    music: true,
  },
  dusk: {
    name: 'Slow glow',
    color: '#ffb394',
    night: '#823953',
    world: ['#ffe1af', '#ff9e84'],
    speed: 0.92,
    bold: false,
    music: false,
  },
  ice: {
    name: 'Cool beats',
    color: '#83f1ff',
    night: '#0d5366',
    world: ['#b9fcff', '#6ac0ff'],
    speed: 1.05,
    bold: true,
    music: true,
  },
};
function instagram(s) {
  const m = String(s).match(
    /(?:^|\s)https:\/\/(?:(?:www|m)\.)?instagram\.com\/(reels?|share\/reel|share|p)\/([\w-]{3,80})(?=[/?#\s.,!)]|$)/i,
  );
  return m
    ? 'https://www.instagram.com/' + (m[1] === 'reels' ? 'reel' : m[1]) + '/' + m[2] + '/'
    : null;
}
// The native share extension and browser both provide fifteen 24×32 RGB thumbnails.
// Use the same estimator on both paths. No frame data enters the library.
function measure(frames) {
  let motion = 0,
    warm = 0,
    cool = 0,
    bright = 0,
    total = 0;
  if (frames.length < 2) throw Error('Could not decode enough frames.');
  for (let [j, data] of frames.entries()) {
    let prev = frames[j - 1];
    for (let i = 0; i < data.length; i += 3) {
      let r = data[i],
        g = data[i + 1],
        b = data[i + 2];
      if (prev)
        motion += Math.abs(r - prev[i]) + Math.abs(g - prev[i + 1]) + Math.abs(b - prev[i + 2]);
      warm += Math.max(0, r - Math.max(g, b));
      cool += Math.max(0, b - r);
      bright += Math.max(r, g, b) - Math.min(r, g, b);
      total++;
    }
  }
  let change = motion / (((total * (frames.length - 1)) / frames.length) * 3 * 255);
  return classify({ change, warm: warm / total, cool: cool / total, chroma: bright / total });
}
function classify({ change, warm, cool, chroma }) {
  const fast = change > 0.115,
    slow = change < 0.065;
  const look = warm > cool * 1.2 ? 'dusk' : fast && chroma > 49 ? 'rush' : 'ice';
  return {
    look,
    speed: fast ? 1.15 : slow ? 0.92 : 1.04,
    bold: !slow,
    music: !slow,
    metric: Math.round(change * 100),
  };
}
function taste(refs) {
  let chosen = refs.filter((x) => x.on).slice(0, 5);
  if (!chosen.length) return { ...looks.base, key: 'base', count: 0 };
  // Give the latest save twice the weight of the oldest in a full set.
  let weights = chosen.map((_, i) => 1 - i * 0.125);
  const avg = (fn) =>
    chosen.reduce((s, r, i) => s + fn(r) * weights[i], 0) / weights.reduce((a, b) => a + b);
  const keys = [...new Set(chosen.map((r) => r.look))];
  const score = (k) => avg((r) => Number(r.look === k));
  const key = keys.sort((a, b) => score(b) - score(a))[0];
  return {
    ...looks[key],
    key,
    count: chosen.length,
    speed: Math.round(avg((r) => r.speed) * 100) / 100,
    music: avg((r) => +r.music) >= 0.5,
    bold: avg((r) => +r.bold) >= 0.5,
  };
}
function timedEvent(el, name, run) {
  return new Promise((ok, fail) => {
    let timer = setTimeout(bad, 8500);
    function clear() {
      el.removeEventListener(name, done);
      el.removeEventListener('error', bad);
      clearTimeout(timer);
    }
    function done() {
      clear();
      ok();
    }
    function bad() {
      clear();
      fail(Error('Can’t read this clip. Try a short H.264 MP4.'));
    }
    el.addEventListener(name, done);
    el.addEventListener('error', bad);
    run();
  });
}
async function measureFile(file) {
  if (file.size > 150 * 1024 * 1024) throw Error('Choose a video under 150 MB.');
  const url = URL.createObjectURL(file),
    v = document.createElement('video'),
    c = document.createElement('canvas');
  v.muted = true;
  v.playsInline = true;
  v.preload = 'auto';
  c.width = 24;
  c.height = 32;
  const ctx = c.getContext('2d', { willReadFrequently: true });
  try {
    await timedEvent(v, 'loadedmetadata', () => (v.src = url));
    if (!Number.isFinite(v.duration) || v.duration < 0.75 || !v.videoWidth)
      throw Error('Choose a video at least one second long.');
    const frames = [];
    for (let i = 0; i < 15; i++) {
      await timedEvent(
        v,
        'seeked',
        () => (v.currentTime = ((i + 0.5) / 15) * Math.min(10, v.duration)),
      );
      ctx.drawImage(v, 0, 0, 24, 32);
      frames.push(ctx.getImageData(0, 0, 24, 32).data.filter((_, i) => i % 4 !== 3));
    }
    return measure(frames);
  } finally {
    v.removeAttribute('src');
    v.load();
    URL.revokeObjectURL(url);
  }
}
if (typeof module !== 'undefined') module.exports = { taste, instagram, measure, looks, seed };
