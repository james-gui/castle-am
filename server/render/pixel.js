// Skyline Express. All positions are measured in whole pixels on a 180×320 board.
// No image files or fonts are needed, including the little station marquees.
import { awsDisclosure } from './figures.js';

const night = '#100e29',
  plum = '#362246',
  steel = '#514671',
  lilac = '#948acc',
  egg = '#fff8de',
  snow = '#fffef9',
  ice = '#bae1fc',
  teal = '#31dbcd',
  mint = '#94fff0',
  red = '#e52b4c',
  peach = '#ff8062',
  orange = '#ff8b32',
  yellow = '#ffcd43',
  copper = '#b45130';
const { abs, round, sin, cos, floor, max, min, PI, sqrt } = Math,
  tau = 2 * PI;
const sat = (x) => min(1, max(0, x));
const ease = (a, b, t) => {
  const v = sat((t - a) / (b - a));
  return v * v * (3 - 2 * v);
};
const wrap = (x, w) => x - w * floor(x / w);
const seedRandom = (n) => () => (n = (Math.imul(n, 1664525) + 1013904223) >>> 0) / 4294967296;
const glyphs = {
  A: [14, 17, 17, 31, 17, 17, 17],
  B: [30, 17, 17, 30, 17, 17, 30],
  C: [15, 16, 16, 16, 16, 16, 15],
  D: [30, 17, 17, 17, 17, 17, 30],
  E: [31, 16, 16, 30, 16, 16, 31],
  F: [31, 16, 16, 30, 16, 16, 16],
  G: [15, 16, 16, 23, 17, 17, 15],
  H: [17, 17, 17, 31, 17, 17, 17],
  I: [31, 4, 4, 4, 4, 4, 31],
  J: [15, 2, 2, 2, 2, 18, 12],
  K: [17, 18, 20, 24, 20, 18, 17],
  L: [16, 16, 16, 16, 16, 16, 31],
  M: [17, 27, 21, 21, 17, 17, 17],
  N: [17, 25, 25, 21, 19, 19, 17],
  O: [14, 17, 17, 17, 17, 17, 14],
  P: [30, 17, 17, 30, 16, 16, 16],
  Q: [14, 17, 17, 17, 21, 18, 13],
  R: [30, 17, 17, 30, 20, 18, 17],
  S: [15, 16, 16, 14, 1, 1, 30],
  T: [31, 4, 4, 4, 4, 4, 4],
  U: [17, 17, 17, 17, 17, 17, 14],
  V: [17, 17, 17, 17, 17, 10, 4],
  W: [17, 17, 17, 21, 21, 21, 10],
  X: [17, 17, 10, 4, 10, 17, 17],
  Y: [17, 17, 10, 4, 4, 4, 4],
  Z: [31, 1, 2, 4, 8, 16, 31],
  '.': [0, 0, 0, 0, 0, 6, 6],
  '-': [0, 0, 0, 31, 0, 0, 0],
  0: [14, 17, 19, 21, 25, 17, 14],
  1: [4, 12, 4, 4, 4, 4, 14],
  2: [14, 17, 1, 2, 4, 8, 31],
  3: [30, 1, 1, 14, 1, 1, 30],
  4: [2, 6, 10, 18, 31, 2, 2],
  5: [31, 16, 16, 30, 1, 1, 30],
  6: [14, 16, 16, 30, 17, 17, 14],
  7: [31, 1, 2, 4, 8, 8, 8],
  8: [14, 17, 17, 14, 17, 17, 14],
  9: [14, 17, 17, 15, 1, 1, 14],
};
const skies = {
  dawn: [
    '#4057b1',
    '#d080ad',
    '#ffb38c',
    '#ffda8e',
    '#ffe2ae',
    '#d58991',
    '#a96c89',
    '#735079',
    '#472e59',
  ],
  day: [
    '#14518d',
    '#298fda',
    '#52ccf4',
    '#f1ffcc',
    '#fcfee9',
    '#8bcde0',
    '#5299c1',
    '#355e9d',
    '#213163',
  ],
  neon: [
    '#090923',
    '#372677',
    '#902f99',
    '#ff7180',
    '#ffaf89',
    '#853981',
    '#502578',
    '#311c58',
    '#191638',
  ],
  dusk: [
    '#27174b',
    '#7c4387',
    '#fa6c70',
    '#ffc86e',
    '#ffbd7e',
    '#c45e78',
    '#793f78',
    '#402856',
    '#221939',
  ],
};
function sheet(w, h) {
  const el = document.createElement('canvas');
  el.width = w;
  el.height = h;
  return el;
}
export function createLayer(width, height) {
  const screen = sheet(width, height),
    board = sheet(180, 320);
  const output = screen.getContext('2d', { alpha: false });
  output.imageSmoothingEnabled = false;
  const main = board.getContext('2d', { alpha: false });
  let c = main,
    scene,
    style,
    u,
    t,
    now,
    accent,
    good,
    flat;
  let cameraX, cameraY, magnification;
  const begin = (x, y, s = 1, sy = s) => {
    c.save();
    c.translate(round(x), round(y));
    c.scale(s, sy);
  };
  const end = () => c.restore();
  function block(x, y, w, h, col) {
    c.fillStyle = col;
    c.fillRect(round(x), round(y), round(w), round(h));
  }
  function box(x, y, w, h, col, r = 2) {
    const k = max(0, min(r, floor((h - 1) / 2), floor((w - 1) / 2)));
    block(x, y + k, w, h - 2 * k, col);
    for (let i = 1; i <= k; i++) {
      block(x + i, y + k - i, w - i * 2, 1, col);
      block(x + i, y + h - k + i - 1, w - i * 2, 1, col);
    }
  }
  function oval(x, y, w, h, col) {
    for (let i = -h; i <= h; i++) {
      const dx = floor(w * sqrt(1 - (i / (h + 0.25)) ** 2));
      block(x - dx, y + i, dx * 2 + 1, 1, col);
    }
  }
  function line(x, y, x2, y2, col, size = 1) {
    const count = max(1, abs(round(x2 - x)), abs(round(y2 - y)));
    for (let i = 0; i <= count; i++)
      block(
        x + ((x2 - x) * i) / count - floor(size / 2),
        y + ((y2 - y) * i) / count - floor(size / 2),
        size,
        size,
        col,
      );
  }
  function glow(x, y, r, col) {
    const g = c.createRadialGradient(x, y, 0, x, y, r);
    g.addColorStop(0, col);
    g.addColorStop(1, col.slice(0, 7) + '00');
    block(x - r, y - r, 2 * r, 2 * r, g);
  }
  function star(x, y, s, col = egg) {
    s = round(s);
    if (s < 1) return;
    block(x - s, y, s * 2 + 1, 1, col);
    block(x, y - s, 1, s * 2 + 1, col);
    if (s > 3) block(x - 1, y - 1, 3, 3, col);
    if (s > 5) box(x - 2, y - 2, 5, 5, col);
    block(x, y, 1, 1, snow);
  }
  function sign(x, y, s = 1, col = egg) {
    const text = (scene.symbol || '').toUpperCase();
    const w = text.length * 6 - 1;
    begin(x - (w * s) / 2, y, s);
    for (let i = 0; i < text.length; i++) {
      glyphs[text[i]]?.forEach((bits, j) => {
        for (let k = 0; k < 5; k++) if (bits & (16 >> k)) block(i * 6 + k, j - 3, 1, 1, col);
      });
    }
    end();
  }
  function marquee(x, y) {
    const w = (scene.symbol?.length || 4) * 6 + 7;
    begin(x, y);
    box(-w - 2, -13, 2 * w + 4, 29, night, 4);
    box(-w, -11, 2 * w, 24, steel, 2);
    box(-w, -11, 2 * w, 22, night, 3);
    block(2 - w, -11, 2 * w - 4, 1, accent);
    sign(0, -1, 2);
    for (let i = -1; i <= 1; i += 2) block(i * (w - 3), -5, 1, 8, teal);
    end();
  }
  function ramp(y, h, colors) {
    const g = c.createLinearGradient(0, y, 0, y + h);
    colors.forEach((v, i) => g.addColorStop(i / (colors.length - 1), v));
    return g;
  }
  // Prepaint the two display masks, including the dotted CRT phosphors.
  const masks = {};
  for (const name of ['halftone', 'grain']) {
    const tile = sheet(180, 320);
    c = tile.getContext('2d');
    for (let i = 0; i < 320; i += 2) {
      if (name === 'halftone') for (let x = (i / 2) % 2; x < 180; x += 2) block(x, i, 1, 1, '#16072d19');
      else block(0, i, 180, 1, '#16072d10');
    }
    masks[name] = tile;
  }
  c = main;
  const vistas = new Map();
  function cityPlates(key) {
    if (vistas.has(key)) return vistas.get(key);
    const sky = skies[key],
      dark = key === 'neon' || key === 'dusk';
    const base = sheet(180, 320),
      rng = seedRandom(567);
    c = base.getContext('2d');
    block(0, 0, 180, 320, ramp(0, 177, sky.slice(0, 4)));
    for (let i = 0; i < 78; i++) block(rng() * 180, rng() * 103, 1, 1, '#ffffff70');
    const sx = key === 'dusk' ? 61 : 127,
      sy = key === 'day' ? 93 : 121;
    glow(sx, sy, 61, sky[4] + 'bb');
    oval(sx, sy, 23, 23, egg);
    if (key !== 'day')
      for (let i = 0; i < 5; i++) block(sx - 23, sy + 5 + i * 4, 47, 1 + i * 0.35, sky[2]);
    const plates = [base];
    for (let i = 0; i < 4; i++) {
      const tile = sheet(384, 220);
      c = tile.getContext('2d');
      for (let j = 0; j < 3; j++) {
        c.save();
        c.translate(j * 384 - 384, 0);
        const rnd = seedRandom(506 + i);
        if (!i) {
          for (let k = 0; k < 19; k++) {
            const x = rnd() * 384,
              y = 75 + rnd() * 79;
            for (let p = 0; p < 4; p++)
              box(x - 14 + rnd() * 30, y - 3 * p, 23 + rnd() * 16, 4, sky[4] + '9c', 1);
            block(x - 25, y, 71, 1, sky[4]);
          }
        } else {
          for (let x = 0; x < 384;) {
            const w = round(11 + i * 4 + rnd() * 15),
              y = round(94 + i * 17 + rnd() * 42);
            const front = sky[4 + i],
              shadow = sky[5 + i];
            block(x, y, w, 220 - y, front);
            block(x, y, w * 0.34, 220 - y, shadow);
            block(x, y, w, 1, sky[4]);
            if (rnd() > 0.4) {
              block(x + 3, y - 4, w * 0.48, 5, front);
              block(x + 4, y - 10, 1, 10, front);
              block(x + 4, y - 11, 1, 1, red);
            }
            for (let a = x + 2; a < x + w - 2; a += 4)
              for (let b = y + 4; b < 215; b += 5) {
                const l = rnd();
                if (l < 0.43) continue;
                block(a, b, 2, 3, l > 0.84 ? (dark ? (l > 0.9 ? yellow : teal) : sky[4]) : shadow);
              }
            if (i === 3 && rnd() > 0.57) {
              block(x + w - 7, y + 3, 9, 33, night);
              block(x + w - 6, y + 4, 7, 31, lilac);
              block(x + w - 5, y + 5, 5, 29, plum);
              for (let k = 0; k < 5; k++) block(x + w - 4, y + 7 + 5 * k, 3, 2, peach);
            }
            x += w;
          }
        }
        c.restore();
      }
      plates.push(tile);
    }
    c = main;
    vistas.set(key, plates);
    return plates;
  }
  function city(key, scroll) {
    const plates = cityPlates(key);
    c.drawImage(plates[0], 0, 0);
    for (let i = 1; i < plates.length; i++) {
      const x = -round(wrap(scroll * [0, 0.039, 0.088, 0.17, 0.35][i] + (i === 1 ? now * 3 : 0), 384));
      c.drawImage(plates[i], x, 0);
      if (x < -204) c.drawImage(plates[i], x + 384, 0);
      if (i === 3 && key !== 'neon') train(scroll * 0.25);
    }
    block(0, 191, 180, 129, skies[key][8]);
  }
  function train(dx) {
    block(0, 170, 180, 5, plum);
    block(0, 171, 180, 1, lilac);
    for (let x = round(-wrap(dx + now * 39, 51)); x < 181; x += 51) {
      box(x, 157, 50, 13, steel);
      block(x + 1, 159, 48, 8, ice);
      block(x + 1, 166, 48, 2, red);
      for (let j = 0; j < 7; j++) block(x + 3 + 6 * j, 160, 4, 4, night);
      block(x + 20, 159, 6, 9, steel);
      block(x + 21, 160, 4, 4, yellow);
    }
  }
  function roof(scroll, gapStart = -500, gapWidth = 0) {
    // Quantize both boundaries to the same pixel as the scrolling tiles.
    gapStart = round(gapStart);
    for (let x = round(-wrap(scroll, 24)); x < 185; x += 24) {
      if (x >= gapStart && x < gapStart + gapWidth) continue;
      block(x, 208, 24, 112, night);
      block(x, 209, 23, 8, steel);
      block(x, 209, 23, 3, lilac);
      block(x, 209, 23, 1, egg);
      block(x, 218, 24, 1, peach);
      for (let i = 0; i < 3; i++) line(x + 2 + i * 8, 216, x + 5 + i * 8, 213, night, 2);
      block(x + 1, 223, 22, 97, plum);
      for (let j = 0; j < 4; j++) {
        block(x + 3, 225 + j * 25, 18, 21, night);
        for (let k = 0; k < 3; k++) block(x + 5 + k * 5, 228 + j * 25, 4, 15, steel);
      }
    }
  }
  // The courier. Boots plant on a fixed baseline, independently of the torso bob.
  function boot(x, y, far) {
    begin(x, y);
    box(-6, -10, 12, 10, night);
    box(-6, -7, 16, 8, night);
    block(-4, -8, 8, 4, far ? steel : ice);
    block(-4, -5, 11, 3, far ? copper : orange);
    block(-4, -2, 12, 1, far ? peach : egg);
    block(3, -5, 4, 1, yellow);
    end();
  }
  function glove(x, y, far) {
    begin(x, y);
    box(-6, -6, 12, 12, night, 3);
    box(-4, -4, 8, 8, far ? lilac : ice, 2);
    box(-4, -4, 7, 6, far ? ice : egg, 2);
    block(-1, -2, 4, 1, snow);
    block(-1, 1, 5, 1, far ? steel : lilac);
    end();
  }
  function antenna(x, y, tilt) {
    begin(x, y);
    line(0, 0, tilt, -13, night, 7);
    line(0, 0, tilt, -13, ice, 4);
    line(0, -2, tilt, -13, egg, 2);
    box(tilt - 4, -16, 8, 8, night);
    box(tilt - 2, -14, 4, 4, orange, 1);
    block(tilt - 2, -14, 3, 1, yellow);
    end();
  }
  function helmet(eyes, look) {
    const flap = round(sin(t * 9));
    antenna(5, -51, -3 + flap);
    antenna(-9, -51, -5 + flap);
    box(-19, -58, 38, 31, night, 8);
    box(-17, -56, 34, 27, lilac, 7);
    box(-17, -56, 34, 24, ice, 7);
    box(-15, -56, 30, 19, egg, 6);
    block(-9, -55, 16, 2, snow);
    block(8, -54, 3, 1, snow);
    block(-15, -49, 4, 5, yellow);
    block(-13, -49, 2, 4, orange);
    box(-10, -51, 31, 22, night, 5);
    box(-8, -49, 27, 17, '#163456', 4);
    box(-7, -48, 26, 14, '#10223d', 4);
    line(-5, -44, -2, -47, '#36758e', 2);
    line(-6, -41, 0, -47, '#316283');
    block(8, -49, 6, 1, '#487695');
    for (const x of [1 + look, 12 + look]) {
      if (eyes === 'joy') {
        line(x - 2, -39, x, -42, mint, 2);
        line(x, -42, x + 2, -39, mint, 2);
      } else if (eyes === 'blink') block(x - 2, -39, 5, 1, mint);
      else if (eyes === 'alert') {
        box(x - 2, -44, 5, 7, egg, 1);
        block(x, -43, 2, 4, night);
      } else {
        box(x - 1, -43, 3, 7, teal, 1);
        block(x - 1, -42, 3, 4, mint);
        block(x - 1, -42, 2, 2, snow);
      }
    }
    block(-4, -36, 3, 1, peach);
    block(15, -36, 3, 1, peach);
    if (eyes === 'joy') line(5, -36, 8, -36, teal);
    box(-20, -47, 12, 14, night, 3);
    box(-18, -45, 9, 10, copper, 2);
    box(-17, -45, 8, 8, yellow, 2);
    box(-15, -43, 5, 5, orange, 1);
    block(-14, -42, 3, 3, egg);
    block(-3, -30, 13, 1, snow);
  }
  function courier(x, y, s, mode, emotion = 'normal', look = 0) {
    const running = mode === 'run',
      jump = mode === 'jump',
      ride = mode === 'ride',
      salute = mode === 'wave';
    const stride = running ? sin(t * 16) : jump ? 1 : 0;
    const bob = running ? -round(3 * abs(stride)) : jump ? -2 : round(sin(5 * t));
    begin(x, y, s);
    for (const side of [1, -1]) {
      const footX = side * 6 + side * stride * 10 + (ride ? 3 : 0);
      const footY = jump ? -5 + side * 3 : running ? -max(0, -side * cos(t * 16)) * 9 : 0;
      line(4 * side, -17 + bob, footX, footY - 5, night, 10);
      line(4 * side, -17 + bob, footX, footY - 5, side === 1 ? steel : lilac, 6);
      boot(footX, footY, side === 1);
    }
    begin(0, bob);
    const arm = (side) => {
      const far = side === 1;
      let handX = side * 13 - stride * 10 * side,
        handY = -16 - abs(stride) * 6;
      if (jump) {
        handX = side * 22;
        handY = far ? -35 : -21;
      }
      if (salute && far) {
        handX = 25;
        handY = -35 + sin(13 * t) * 4;
      }
      if (ride) {
        handX = far ? 19 : 9;
        handY = -18;
      }
      if (mode === 'cheer') {
        handX = side * 23;
        handY = -34 + sin(12 * t) * 2;
      }
      line(side * 7, -24, handX, handY, night, 10);
      line(side * 7, -24, handX, handY, far ? copper : orange, 6);
      glove(handX, handY, far);
    };
    arm(1);
    box(-21, -29, 16, 18, night, 3);
    box(-19, -27, 12, 14, copper);
    block(-19, -25, 11, 6, yellow);
    block(-16, -23, 3, 5, egg);
    box(-13, -33, 26, 22, night, 5);
    box(-11, -30, 22, 17, copper, 3);
    box(-9, -30, 20, 15, orange, 3);
    block(3, -28, 2, 13, yellow);
    block(7, -22, 3, 3, egg);
    block(-7, -16, 16, 2, steel);
    // Animate both edges of the scarf from the same traveling wave.
    const length = running || jump || ride ? 39 : 28;
    for (let pass = 0; pass < 2; pass++) {
      for (let i = 0; i < length; i++) {
        const yy = round(
          -29 + sin(i * 0.23 - now * 11) * i * 0.093 + (length === 28 ? i * 0.28 : -i * 0.11),
        );
        const size = i > length - 7 ? max(1, length - i) : 6;
        if (!pass) block(-12 - i, yy - 1, 4, size + 3, night);
        else {
          block(-11 - i, yy, 1, size + 1, red);
          block(-11 - i, yy, 1, 2, peach);
          if (i === length - 11 || i === length - 13) block(-11 - i, yy, 1, 6, yellow);
        }
      }
    }
    box(-15, -33, 31, 11, night, 3);
    box(-13, -32, 27, 8, red, 2);
    block(-9, -26, 19, 1, peach);
    helmet(wrap(now + 0.48, 2.6) < 0.105 ? 'blink' : emotion, look);
    arm(-1);
    end();
    end();
  }
  function coin(x, y, size = 1, phase = 0, silver = false) {
    const half = round((2 + 5 * abs(cos(t * 5 + phase))) * size);
    begin(x, y);
    const radius = round(8 * size),
      hi = silver ? egg : '#fffca1',
      mid = silver ? ice : yellow,
      lo = silver ? steel : copper;
    box(-half - 1, -radius - 1, 2 * half + 3, 2 * radius + 3, night, 3);
    box(-half, -radius, half * 2 + 1, radius * 2 + 1, lo, 3);
    box(-half, 1 - radius, half * 2, radius * 2 - 2, mid, 3);
    if (half >= 4) {
      block(-half + 2, -radius + 2, half * 2 - 4, 1, hi);
      block(-half + 1, -radius + 4, 1, 2 * radius - 8, hi);
      block(-1, -3, 2, 7, lo);
      block(-1, -3, 1, 5, hi);
    }
    end();
  }
  function burst(x, y, p, col) {
    if (p <= 0 || p >= 1) return;
    for (let i = 0; i < 10; i++) {
      const a = (i * tau) / 10,
        r = (1 - (1 - p) ** 2) * (20 + (i % 3) * 6);
      star(x + r * cos(a), y + r * sin(a) + p * p * 8, 4 * (1 - p), i % 2 ? egg : col);
    }
  }
  function run() {
    const scroll = t * 128,
      switchAt = 0.54 * scene.duration;
    const p = sat((t - switchAt + 0.54) / 1.08),
      jump = 4 * p * (1 - p);
    const x = 65 + 25 * u;
    // Open out as the courier jumps, easing back in for the landing.
    magnification = 1.34 - 0.25 * jump;
    cameraX = 86;
    cameraY = 180 - jump * 15;
    city('dawn', scroll);
    // Scroll the gap and collectible arc together with the roof tiles.
    roof(scroll, round((switchAt * 128) / 24) * 24 - 48 - scroll + 72, 96);
    const coinSpacing = scene.variant === 1 ? 35 : 32;
    for (let i = -1; i <= 1; i++) {
      const offset = (switchAt - t) * 128 + i * coinSpacing;
      const y = 103 + i * i * 11;
      if (offset > 0) coin(x + offset, y, 1.17, i * 1.2);
      else burst(x + offset * 0.25, y, -offset / 42, yellow);
    }
    const events = [switchAt - 0.96, switchAt - 1.29, switchAt + 0.98, switchAt + 1.31];
    for (const event of events) {
      const dx = (event - t) * 128;
      if (dx > 0 && dx < 150) coin(x + dx + 14, 171, 1, event);
      if (dx <= 0) burst(x + dx * 0.33 + 14, 171, -dx / 40, yellow);
    }
    if (jump > 0.05) {
      for (let k = 0; k < 9; k++) {
        const j = wrap(t * 3 + k * 0.63, 1);
        const px = x - 25 - j * 56;
        const py = 172 - jump * 43 + sin(k * 15) * 27;
        block(px, py, j * 13 + 5, 1, k % 2 ? egg : yellow);
      }
    }
    if (!jump) {
      oval(x, 207, 19, 2, night);
      for (let i = 0; i < 6; i++) {
        const q = wrap(now * 2 + i / 6, 1);
        box(x - 17 - q * 34, 201 - q * 9, 6 - q * 5, 4 - q * 3, egg, 1);
      }
    }
    courier(x, 207 - jump * 43, 1, jump ? 'jump' : 'run', jump > 0.6 ? 'joy' : 'normal', 1);
    if (p === 1) burst(x, 202, (t - switchAt - 0.54) * 4, ice);
  }
  function cloud(x, y, face) {
    begin(x, y);
    for (let i = 0; i < 4; i++) {
      const col = [night, '#427bb4', ice, snow][i],
        k = [0, 1, 2, 3][i],
        shift = [0, 0, -1, -2][i];
      box(-22 + k, -4 + shift, 44 - 2 * k, 16 - 2 * k, col, 5);
      oval(-11, -1 + shift, 10 - k, 9 - k, col);
      oval(2, -6 + shift, 12 - k, 11 - k, col);
      oval(14, 0 + shift, 8 - k, 8 - k, col);
    }
    if (face) {
      const blink = wrap(t, 1.7) < 0.12;
      for (let i = -1; i <= 1; i += 2) {
        block(i * 6 - 1, -4, 3, blink ? 1 : 4, night);
        block(i * 9 - 1, 1, 3, 1, peach);
      }
      block(-2, 1, 5, 1, night);
    } else {
      for (let j = 0; j < 2; j++) {
        line(3, -5, -3, 4, j ? yellow : night, j ? 5 : 7);
        line(-4, 4, 4, 4, j ? yellow : night, j ? 4 : 6);
        line(4, 4, -2, 14, j ? yellow : night, j ? 4 : 6);
      }
      line(2, -5, -3, 2, snow);
    }
    end();
  }
  function parcel() {
    const flap = round(4 * sin(t * 5));
    block(-16, -11, 33, 28, night);
    block(-14, -9, 29, 24, copper);
    block(-13, -6, 22, 20, orange);
    block(-12, -6, 20, 16, yellow);
    block(-12, -5, 19, 2, egg);
    block(-6, -7, 7, 9, copper);
    block(-6, -7, 6, 8, egg);
    block(1, 6, 6, 4, copper);
    for (let i = -1; i <= 1; i += 2) {
      line(i * 15, -8, i * 8, -15 + flap, night, 8);
      line(i * 15, -8, i * 8, -15 + flap, yellow, 5);
    }
  }
  function chip() {
    for (let i = -2; i <= 2; i++) {
      block(i * 5 - 1, -20, 3, 40, night);
      block(-20, i * 5 - 1, 40, 3, night);
      block(i * 5, -19, 1, 38, yellow);
      block(-19, i * 5, 38, 1, yellow);
    }
    box(-16, -16, 33, 33, night, 3);
    box(-14, -14, 29, 29, '#137574');
    box(-13, -13, 26, 26, teal);
    box(-11, -11, 23, 23, night);
    for (let k = 0; k < 9; k++) {
      const x = (k % 3) * 7 - 9,
        y = floor(k / 3) * 7 - 9;
      block(x, y, 5, 5, k === floor(t * 9) % 9 ? egg : mint);
      block(x, y + 2, 5, 3, teal);
    }
  }
  function heart(x, y, s) {
    begin(x, y, s);
    for (let i = 0; i < 2; i++) {
      const col = i ? red : night;
      box(-9 + i, -7 + i, 10 - i * 2, 10 - i, col, 2);
      box(i, -7 + i, 10 - i * 2, 10 - i, col, 2);
      for (let j = 0; j < 10 - i; j++) block(-9 + j + i, j - 1, 19 - j * 2 - i * 2, 1, col);
    }
    block(-6, -5, 4, 2, egg);
    block(-7, -3, 2, 2, peach);
    end();
  }
  function prop(topic) {
    if (topic === 'cloud') cloud(0, 0, false);
    else if (topic === 'chips') chip();
    else if (topic === 'retail') parcel();
    else if (topic === 'social') {
      box(-19, -16, 38, 29, night, 5);
      box(-17, -14, 34, 25, egg, 4);
      for (let i = 0; i < 9; i++) {
        block(-11, 11 + i, 10 - i, 1, night);
        block(-9, 10 + i, max(0, 7 - i), 1, egg);
      }
      heart(0, -2, 1);
    } else if (topic === 'cars') {
      box(-14, -12, 26, 19, night, 5);
      box(-12, -10, 22, 15, ice, 4);
      block(-2, -10, 2, 9, night);
      box(-21, -4, 42, 17, night, 4);
      box(-19, -2, 38, 13, red, 3);
      block(-16, -2, 30, 3, peach);
      block(13, 1, 5, 3, egg);
      block(-18, 3, 3, 3, yellow);
      for (let side of [-1, 1]) {
        oval(side * 12, 10, 6, 6, night);
        oval(side * 12, 10, 3, 3, lilac);
        line(side * 12, 10, side * 12 + 3 * cos(t * 7), 10 + 3 * sin(t * 7), snow);
      }
    } else if (topic === 'mobile' || topic === 'software') {
      const mobile = topic === 'mobile',
        w = mobile ? 12 : 20,
        h = mobile ? 19 : 14;
      box(-w, -h, w * 2, h * 2, night, 3);
      box(2 - w, 2 - h, w * 2 - 4, h * 2 - 4, lilac);
      box(3 - w, 3 - h, w * 2 - 6, h * 2 - 6, steel);
      if (!mobile) box(-23, h, 46, 4, ice);
      for (let i = 0; i < 6; i++) {
        block(
          (i % (mobile ? 2 : 3)) * 8 + (mobile ? -7 : -11),
          (mobile ? floor(i / 2) - 1 : floor(i / 3) - 0.5) * 8 - 3,
          6,
          6,
          [yellow, teal, red, mint, ice, orange][i],
        );
      }
      block(-4, 1 - h, 8, 3, night);
    } else {
      box(-18, -16, 34, 33, night, 3);
      box(-16, -14, 30, 29, lilac);
      oval(-2, -1, 12, 12, steel);
      oval(-2, -1, 10, 10, night);
      for (let i = 0; i < 5; i++)
        line(-2, -1, 9 * cos((i * tau) / 5 + t) - 2, 9 * sin((i * tau) / 5 + t) - 1, ice, 2);
      coin(11, 9, 1.28, 0.2);
    }
  }
  function pad(x, y, w) {
    box(x - w / 2, y, w, 16, night, 4);
    box(x - w / 2 + 2, y + 2, w - 4, 10, steel);
    for (let i = 4; i < w - 9; i += 8)
      block(x - w / 2 + i, y + 4, 6, 3, i === 4 + (floor(t * 9) % floor((w - 8) / 8)) * 8 ? egg : teal);
    block(x - w / 2 + 5, y + 10, w - 10, 3, plum);
  }
  function landing() {
    const arrival = ease(0.03, style.motion === 'snap' ? 0.22 : 0.36, u);
    const reveal = ease(0.34, 0.49, u);
    const x = 119,
      y = 121 - (1 - arrival) * 21 - 128 * ease(0.51, 0.77, u);
    city('day', u * 87);
    for (let i = 0; i < 2; i++) {
      const px = i ? 171 : 4;
      block(px - 3, 94, 7, 116, night);
      block(px - 1, 98, 3, 105, steel);
      box(px - 6, 90, 13, 23, night);
      block(px - 3, 93, 7, 12, flat ? ice : good ? teal : peach);
      for (let k = 0; k < 3; k++) block(px - 3, 94 + 4 * k, 7, 1, egg);
      glow(px, 99, 14, '#9cfff199');
    }
    roof(0);
    pad(x, 193, 82);
    oval(54, 206, 22, 2, night);
    const react = u > 0.32 && !flat ? (good ? 'joy' : 'alert') : 'normal';
    courier(50 - 31 * (1 - arrival), 207, 1, arrival === 1 ? 'wave' : 'run', react, 1);
    if (u > 0.52) {
      star(65, 129, 2 + 2 * sin(t * 8), good ? yellow : peach);
      star(47, 125, 1 + 2 * sin(t * 7), egg);
    }
    for (let k = 0; k < 2; k++) {
      const dx = x + 28 * (k * 2 - 1);
      block(dx - 2, 0, 5, max(0, y - 15), night);
      block(dx - 1, 0, 2, max(0, y - 18), lilac);
    }
    pad(x, y - 50, 81);
    for (let i of [-1, 1]) {
      const dx = x + i * (27 + 8 * reveal);
      block(dx - 3, y - 37, 7, 41, night);
      block(dx - 1, y - 36, 4, 38, orange);
      block(dx - 2, y - 33, 2, 31, yellow);
      block(i === 1 ? dx - 8 : dx - 3, y + 1, 12, 6, night);
      block(i === 1 ? dx - 6 : dx - 2, y + 2, 9, 3, yellow);
    }
    const height = 121 - (1 - arrival) * 21 + 23 * ease(0.41, 0.57, u);
    const rebound = style.motion === 'smooth' ? 0 : 6 * sin(PI * sat((u - 0.57) / 0.16));
    const z = height - rebound;
    for (let j = -1; j <= 1; j += 2) {
      const dx = x + 20 * j;
      block(dx - 2, 166, 5, 9, night);
      block(dx - 1, 165, 3, 9, peach);
    }
    begin(x, z, 1);
    box(-25, -25, 51, 51, night, 5);
    box(-23, -23, 47, 47, copper, 4);
    box(-22, -22, 44, 44, yellow, 4);
    box(-19, -19, 39, 39, plum, 2);
    box(-18, -18, 37, 37, night);
    for (let a of [-1, 1]) for (let b of [-1, 1]) block(20 * a - 1, 20 * b - 1, 3, 3, egg);
    prop(scene.topic);
    end();
    marquee(x, 183);
    if (reveal > 0) burst(x, 156, (u - 0.56) * 3, yellow);
    if (u > 0.65) {
      star(88, 111, sin(t * 7) * 3 + 3);
      star(149, 129, 3 + 2 * sin(t * 6));
    }
  }
  function factory() {
    block(0, 0, 180, 320, ramp(0, 200, ['#12122c', '#303364', '#555988', '#221a45']));
    const scroll = round(t * 8);
    for (let i = -1; i < 6; i++) {
      const x = i * 40 - wrap(scroll, 40);
      block(x, 0, 38, 222, night);
      for (let j = 0; j < 14; j++) {
        const y = j * 16;
        box(x + 1, y + 1, 36, 14, '#32325a');
        block(x + 3, y + 3, 31, 9, '#171734');
        for (let k = 0; k < 3; k++) block(x + 5 + k * 3, y + 5, 2, 5, steel);
        for (let k = 0; k < 4; k++)
          block(x + 20 + k * 3, y + 5, 2, 2, (j + k + floor(now * 6)) % 4 ? teal : peach);
      }
    }
    block(0, 0, 180, 222, '#0f0e32a6');
    for (let i of [-1, 1]) {
      const x = 90 + i * 76;
      block(x - 10, 0, 21, 223, night);
      block(x - 8, 0, 17, 221, plum);
      block(x - 5, 0, 12, 221, steel);
      block(x + 3, 0, 3, 221, lilac);
      for (let j = 0; j < 8; j++) box(x - 11, 33 * j, 23, 11, night, 2);
      for (let j = 0; j < 3; j++) block(x - 6, 110 + j * 4, 13, 2, teal);
      for (let j = 0; j < 6; j++) block(x - 6, 152 + j * 4, 13, 2, yellow);
    }
    block(0, 206, 180, 114, night);
    block(0, 207, 180, 10, steel);
    block(0, 207, 180, 2, ice);
    for (let x = round(-wrap(-t * 49, 12)); x < 180; x += 12) {
      oval(x, 212, 4, 4, night);
      oval(x, 212, 2, 2, lilac);
    }
    for (let x = 3; x < 180; x += 19) {
      block(x, 221, 16, 99, plum);
      block(x + 1, 221, 3, 98, steel);
    }
  }
  function power() {
    const bright = style.motion === 'snap' ? 0.16 : 0.31;
    const live = ease(0.01, bright, u),
      y = 130 + sin(t * 3) * 3 + (1 - live) * 15;
    glow(90, 140, 102, accent + '99');
    for (const i of [-1, 1]) {
      const start = 90 + 76 * i;
      for (let k = 0; k < 2; k++) {
        const power = k ? mint : night;
        let px = start,
          py = 129;
        for (let j = 1; j <= 8; j++) {
          const dx = start - i * 7 * j,
            dy = 132 + sin(floor(t * 13) + j * 9) * 8;
          line(px, py, dx, dy, power, k ? 2 : 5);
          px = dx;
          py = dy;
        }
      }
    }
    for (let k = 0; k < 19; k++) {
      const p = wrap(t * 0.51 + k * 0.397, 1);
      const x = 28 + wrap(k * 81, 128);
      block(x, 193 - 105 * p, 1, 5 + 4 * p, k % 2 ? teal : peach);
    }
    begin(90, y, 2);
    prop(scene.topic);
    end();
    burst(90, 131, (u - 0.15) * 3, teal);
    pad(90, 192, 119);
    marquee(90, 183);
    for (let i = 0; i < 5; i++)
      star(36 + 27 * i, 105 + sin(i * 55 + t * 3) * 17, 2 + 3 * cos(4 * t + i), mint);
  }
  function profit() {
    // A conveyor carries the output of three chutes. Two cast gold, one silver.
    glow(90, 138, 93, '#ff99559c');
    for (let i = -1; i <= 1; i++) {
      const x = 90 + i * 49,
        silver = i === 1;
      begin(x, 0);
      block(-12, 0, 24, 123, night);
      block(-10, 0, 20, 121, silver ? steel : copper);
      block(-6, 0, 15, 121, silver ? lilac : orange);
      block(-5, 0, 4, 120, silver ? ice : yellow);
      box(-17, 110, 34, 19, night);
      box(-15, 112, 30, 15, silver ? lilac : orange);
      block(-15, 113, 30, 3, silver ? ice : yellow);
      block(-12, 123, 24, 6, night);
      block(-10, 124, 20, 3, silver ? mint : yellow);
      for (let j = 0; j < 5; j++) {
        const p = sat((u - 0.049 * (i + 1) - 0.113 * j) / 0.24);
        if (!p) continue;
        const y = 126 + (66 - 8 * j) * (p * p);
        if (p < 0.95) coin(0, y, 1.4, i, silver);
        else {
          box(-17, y - 4, 34, 11, night);
          box(-15, y - 2, 30, 7, silver ? steel : copper);
          block(-14, y - 2, 28, 4, silver ? ice : yellow);
          block(-9, y - 2, 5, 3, snow);
          block(-1, y - 2, 3, 3, egg);
        }
      }
      pad(0, 194, 46);
      if (!silver) star(-12, 153, round(6 * ease(0.62, 0.77, u) * abs(sin(t * 5 + i))));
      end();
    }
    cloud(90, 102 + sin(t * 3) * 2, true);
  }
  function deliveryRoom() {
    factory();
    if (awsDisclosure(scene) && scene.title === 'Operating profit') profit();
    else power();
  }
  function express() {
    const speed = t * 172;
    city('neon', speed);
    roof(speed * 0.7);
    for (let i = 0; i < 19; i++) {
      const x = wrap(i * 37 - speed * 2.4, 228) - 39;
      block(x, 88 + wrap(i * 57, 115), 7 + i, 1, i % 2 ? '#8bdeff64' : '#fc73a062');
    }
    const y = 193 - 6 * sin(4 * t) - 22 * sin(PI * u);
    const x = 49 + u * 12;
    glow(x, y, 42, '#1efefe8c');
    begin(x, y);
    for (let i = 0; i < 3; i++) {
      const len = 13 + round(8 * sin(t * 23 + i));
      block(-26 - len, 2 + i * 2, len + 6, 2, i === 1 ? snow : mint);
    }
    box(-28, -2, 63, 14, night, 5);
    box(-25, 0, 57, 9, teal, 3);
    block(-22, 1, 48, 3, mint);
    block(-21, 4, 47, 2, steel);
    for (let i of [-1, 1]) {
      oval(i * 16, 7, 6, 6, night);
      oval(i * 16, 7, 3, 3, peach);
    }
    end();
    courier(x, y - 2, 1, 'ride', good ? 'joy' : 'alert', 1);
    const dx = 127 + sin(t * 2) * 7,
      dy = 124 + sin(t * 3) * 6;
    begin(dx, dy);
    for (let i of [-1, 1]) {
      block(19 * i - 2, -26, 5, 12, night);
      const w = round(12 * abs(cos(t * 27))) + 2;
      block(i * 19 - w, -27, 2 * w, 2, ice);
    }
    box(-24, -21, 48, 10, night, 3);
    block(-18, -19, 36, 2, orange);
    box(-22, -16, 44, 40, night, 5);
    box(-20, -14, 40, 36, steel, 4);
    prop(scene.topic);
    marquee(0, 35);
    end();
  }
  function lights(x, y, p, col) {
    if (p <= 0 || p >= 1) return;
    if (p < 0.22) {
      const py = 209 - ((209 - y) * p) / 0.22;
      line(x, py, x, py + 12, col);
      star(x, py, 3);
      return;
    }
    const phase = (p - 0.22) / 0.78;
    for (let i = 0; i < 21; i++) {
      const a = (tau * i) / 21;
      const r = (1 - (1 - phase) ** 3) * (17 + (i % 2) * 13);
      const px = x + r * cos(a),
        py = y + r * sin(a) + 21 * phase * phase;
      line(px, py, px - 3 * cos(a), py - 3 * sin(a) - 4 * phase, col, phase > 0.7 ? 1 : 2);
      if (phase < 0.65) block(px, py, 2, 2, snow);
    }
  }
  function finish(close) {
    city(close ? 'neon' : 'dusk', u * 70);
    if (close) {
      glow(90, 148, 97, '#f3368399');
      for (let i = 0; i < 8; i++) {
        const a = (i * tau) / 8 + t * 0.8;
        const x = 90 + sin(a) * 71,
          y = 149 + cos(a) * 49;
        coin(x, y, 1.1, i, !good);
      }
      roof(0);
      courier(90, 222, 2, good ? 'cheer' : 'wave', flat ? 'normal' : good ? 'joy' : 'alert', round(sin(t * 4)));
    } else {
      magnification = 1.24;
      cameraY = 165;
      for (let i = 0; i < 4; i++)
        lights(
          [42, 133, 64, 148][i],
          116 + (i % 3) * 15,
          wrap(t * 0.64 + i * 0.26, 1),
          [mint, yellow, peach, ice][i],
        );
      roof(0);
      const x = 80 + 12 * ease(0, 0.23, u);
      oval(x, 207, 23, 2, night);
      courier(x, 207, 1, u < 0.25 ? 'run' : 'wave', u > 0.41 ? 'joy' : 'normal');
      if (u > 0.23) {
        begin(91, 119 + round(sin(t * 4) * 2));
        box(-19, -15, 38, 31, night, 5);
        box(-17, -13, 34, 27, egg, 4);
        for (let i = 0; i < 7; i++) block(-7, 15 + i, 8 - i, 1, night);
        heart(0, 0, 1);
        end();
      }
      star(57, 124, 3 + 2 * sin(6 * t));
    }
  }
  function draw(shot, look, seconds, globalTime) {
    scene = shot;
    style = look;
    t = seconds;
    now = globalTime ?? t;
    u = sat(t / scene.duration);
    accent = style.palette?.[0] || mint;
    const change = scene.delta ?? scene.changePct;
    good = change > 0;
    flat = change === 0;
    cameraX = 90;
    cameraY = 160;
    magnification = 1;
    switch (scene.id) {
      case 'intro':
        run();
        break;
      case 'lead':
        landing();
        break;
      case 'news':
        deliveryRoom();
        break;
      case 'second':
        express();
        break;
      default:
        finish(scene.id === 'recap');
    }
    if (masks[style.texture]) c.drawImage(masks[style.texture], 0, 0);
    // A nearest-neighbor camera follows the action without scaling the sprite rig.
    const move = scene.camera;
    const zoom = magnification + (move === 'push' ? u : move === 'pull' ? 1 - u : 0.51) * 0.078;
    const dx = move === 'slide' ? 5 * (0.5 - u) : move === 'orbit' ? 3 * sin(tau * u) : 0;
    const x = width * (0.5 - ((cameraX + dx) * zoom) / 180);
    const y = height * (0.5 - (cameraY * zoom) / 320);
    output.drawImage(board, round(x), round(y), Math.ceil(width * zoom), Math.ceil(height * zoom));
    return screen;
  }
  return { draw };
}
