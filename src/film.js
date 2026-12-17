'use strict';
/* 450 × 800 logical points. Every object is posed from its own chapter clock,
   including moving joints and the information graphics. No frame depends on
   which frame ran before it, so export, pause and seek stay sample-accurate. */
const Film = (() => {
  const { sin, cos, abs, min, max, floor, round, PI } = Math,
    tau = PI * 2;
  const ink = '#17172a',
    night = '#18192b',
    paper = '#fffcf2',
    white = '#ffffff',
    butter = '#ffdc50',
    amber = '#ff9e26',
    indigo = '#414fff',
    mint = '#62f2ba',
    salmon = '#ff968c',
    green = '#007950',
    red = '#b72f43';
  const palettes = {
    AMZN: ['#ffe48c', '#ffba44', '#ff962e'],
    GOOGL: ['#beebff', '#75befb', '#317bfc'],
    MSFT: ['#b5f1ec', '#64d4cc', '#08bca2'],
    META: ['#cddcfe', '#86a8fb', '#3559fa'],
    CMG: ['#ffdcab', '#ff9979', '#f06239'],
    SBUX: ['#c1f3d4', '#71d9af', '#08966b'],
    AAPL: ['#eee4ff', '#c2a5fa', '#8967f5'],
    V: ['#fff2b4', '#ffd76b', '#258aff'],
    XOM: ['#ffc9be', '#ff9891', '#e64e51'],
    CVX: ['#d5ebff', '#8ec6fd', '#1b87ff'],
    NVDA: ['#e5fba7', '#abe962', '#5cbe25'],
    WORK: ['#ffe4a9', '#ffc675', '#f3923e'],
    DEAL: ['#c1eafc', '#90c5ff', '#2574e8'],
    PRICE: ['#e1def8', '#bfaff9', '#7753e2'],
    REST: ['#e8ebfe', '#cacfe8', '#797da9'],
    CASH: ['#e0efe4', '#a4dec7', '#0a9163'],
  };
  const pal = (id) => palettes[id === 'GOOG' ? 'GOOGL' : id] || ['#e5e1fa', '#c7b9ff', '#8a72fe'];
  let c;
  const clamp = (x) => min(1, max(0, x)),
    out = (x) => 1 - (1 - clamp(x)) ** 3;
  const smooth = (x) => clamp(x) ** 2 * (3 - 2 * clamp(x)),
    tween = (t, d = 0.5, fn = out) => fn(t / d);
  const bounce = (x) => 1 + 2.25 * (clamp(x) - 1) ** 3 + 1.25 * (clamp(x) - 1) ** 2;
  const rand = (i) => abs(sin(331.6 * i + 84.5) * 439.28) % 1;
  function pose(x = 0, y = 0, k = 1, r = 0, h = k) {
    c.save();
    c.translate(x, y);
    if (r) c.rotate(r);
    c.scale(k, h);
  }
  function back() {
    c.restore();
  }
  function opacity(a) {
    c.globalAlpha *= clamp(a);
  }
  function fill(f, s, w = 2.8, p) {
    if (f) {
      c.fillStyle = f;
      p ? c.fill(p) : c.fill();
    }
    if (s) {
      c.strokeStyle = s;
      c.lineWidth = w;
      p ? c.stroke(p) : c.stroke();
    }
  }
  function path(d, f, s, w) {
    fill(f, s, w, new Path2D(d));
  }
  function poly(seq, f, s, w) {
    c.beginPath();
    c.moveTo(...seq[0]);
    for (let p of seq.slice(1)) c.lineTo(...p);
    c.closePath();
    fill(f, s, w);
  }
  function line(x, y, X, Y, col = ink, w = 2.8) {
    c.beginPath();
    c.moveTo(x, y);
    c.lineTo(X, Y);
    fill(null, col, w);
  }
  function box(x, y, w, h, r, f, s, l) {
    c.beginPath();
    c.roundRect(x, y, w, h, r);
    fill(f, s, l);
  }
  function oval(x, y, w, h, f, s, l) {
    c.beginPath();
    c.ellipse(x, y, w, h, 0, 0, tau);
    fill(f, s, l);
  }
  function dot(x, y, r, f, s, l) {
    oval(x, y, r, r, f, s, l);
  }
  function clip(x, y, w, h, r = 0) {
    c.beginPath();
    c.roundRect(x, y, w, h, r);
    c.clip();
  }
  function ramp(y, h, ...cols) {
    let g = c.createLinearGradient(0, y, 0, y + h);
    cols.forEach((col, i) => g.addColorStop(i / (cols.length - 1), col));
    return g;
  }
  function setFont(size, weight = 700, family = 'DM', spacing = 0) {
    c.font = weight + ' ' + size + 'px ' + family;
    if ('letterSpacing' in c) c.letterSpacing = spacing + 'px';
    c.textBaseline = 'middle';
  }
  function txt(
    s,
    x,
    y,
    size,
    color = ink,
    width = 415,
    align = 'center',
    family = 'DM',
    weight = 750,
    spacing = -0.025,
  ) {
    s = String(s);
    setFont(size, weight, family, size * spacing);
    c.textAlign = align;
    let r = min(1, width / max(1, c.measureText(s).width));
    if (r < 1) setFont(size * r, weight, family, size * spacing * r);
    c.fillStyle = color;
    c.fillText(s, x, y);
  }
  function big(s, x, y, size, color = ink, width = 412, align = 'center') {
    txt(s, x, y, size, color, width, align, 'Bric', 800, -0.047);
  }
  function small(s, x, y, size = 13, color = ink, align = 'center', width = 395) {
    txt(s, x, y, size, color, width, align, 'DM', 820, 0.049);
  }
  function amt(d, x, y, size, color, width, align = 'center', cents = false, plus = true) {
    let str = cents && abs(d) < 100000 ? (plus ? cash(d) : dollar(d)) : moneyShort(d, plus);
    big(str, x, y, size, color, width, align);
  }
  function sparkle(x, y, r, color = white, rot = 0, s = null) {
    pose(x, y, r / 20, rot);
    path('M0 -20 Q2 -2 19 0 Q2 2 0 20 Q-2 2 -19 0 Q-2 -2 0 -20Z', color, s, 2.3);
    back();
  }
  function halo(x, y, r, color, fade) {
    let g = c.createRadialGradient(x, y, 0, x, y, r);
    g.addColorStop(0, color);
    g.addColorStop(1, fade);
    dot(x, y, r, g);
  }
  function castle(x, y, k, f) {
    pose(x, y, k);
    path(
      'M0 23 V1 Q0 0 1 0 H5 V5 H9 V0 H15 V5 H19 V0 H23 Q24 0 24 1 V23 H16 V18 A4 4 0 0 0 8 18 V23 Z',
      f,
    );
    back();
  }
  function top(a, t, light = false) {
    const color = light ? white : ink;
    castle(24, 28, 0.91, color);
    big('Castle', 51, 39.7, 22, color, 66, 'left');
    pose(135, 38, 1, -0.09);
    box(-16, -10, 32, 20, 6, light ? butter : ink);
    txt('AM', 0, 0, 13, light ? ink : white, 26, 'center', 'DM', 950);
    back();
    txt(a.span.date + ' · 2025', 426, 39, 15.7, color, 163, 'right', 'DM', 740, -0.01);
  }
  function twinkles(t, light = true) {
    for (let [i, x, y, r] of [
      [1, 40, 145, 11],
      [2, 418, 230, 8],
      [3, 29, 573, 7],
      [4, 437, 546, 9],
      [5, 360, 91, 5],
      [6, 76, 248, 5],
    ]) {
      sparkle(
        x,
        y,
        r * (0.76 + 0.23 * cos(1.67 * t + i)),
        light ? (i % 2 ? butter : white) : '#ffffffbf',
        0.23 * sin(t + i),
      );
    }
  }
  function blueNight(t) {
    box(0, 0, 450, 800, 0, ramp(0, 800, '#17172b', '#272550', '#17172b'));
    halo(40, 339, 320, '#464ad381', '#3237a500');
    halo(405, 507, 300, '#633fea55', '#543de900');
    for (let i = 0; i < 56; i++) {
      let x = rand(i + 88) * 455,
        y = rand(150 - i) * 639;
      if (x < 58 || x > 390) dot(x, y, 1 + rand(i), i % 4 === 0 ? '#ffffff66' : '#ffffff29');
    }
    twinkles(t);
  }
  function world(t, p) {
    box(0, 0, 450, 800, 0, ramp(0, 800, p[0], p[1], p[0]));
    halo(225, 311, 217, '#ffffffb4', '#ffffff00');
    pose(225, 303, 1, t * 0.045);
    for (let i = 0; i < 20; i++) {
      c.rotate(tau / 20);
      poly(
        [
          [-2, 40],
          [2, 40],
          [23, 283],
          [-21, 283],
        ],
        ramp(68, 216, '#ffffff75', '#ffffff00'),
      );
    }
    back();
    for (let s of [-1, 1]) {
      for (let j = 0; j < 17; j++)
        for (let i = 0; i < 4; i++)
          dot(
            s < 0 ? 3 + i * 10 : 447 - i * 10,
            243 + 10 * j + (i % 2) * 5,
            max(0.1, 2.2 - i * 0.4 - abs(j - 8) * 0.15),
            '#2423561a',
          );
    }
    for (let [i, x, y, r] of [
      [1, 73, 228, 14],
      [2, 388, 282, 9],
      [3, 38, 330, 9],
      [4, 365, 172, 8],
      [5, 62, 406, 11],
      [6, 392, 370, 13],
    ])
      sparkle(x, y, r * (0.83 + 0.15 * cos(2 * t + i)), white, sin(t * 0.7 + i) * 0.3);
  }
  function envelope(x, y, w, h, r, fill = paper, depth = 5) {
    box(x + 1, y + depth, w, h, r, ink);
    box(x, y, w, h, r, fill, ink, 2.8);
  }
  function cloud(x, y, k, col = white, s = ink) {
    pose(x, y, k);
    path(
      'M-62 28 C-95 28 -100 -20 -64 -25 Q-53 -55 -24 -46 C-7 -84 54 -63 52 -21 C94 -26 98 27 64 28 Z',
      col,
      s,
      4,
    );
    path('M-85 4 Q-81 22 -57 21 H64 Q78 21 84 5 Q81 26 63 26 H-61 Q-81 25 -85 4', '#9acbfb77');
    path('M-21 -34 Q-10 -55 13 -51', null, white, 6);
    back();
  }
  function googleG(x, y, k) {
    pose(x, y, k);
    const arc = (a, b, f) => {
      c.beginPath();
      c.arc(0, 0, 19, (a * PI) / 180, (b * PI) / 180);
      c.lineCap = 'butt';
      fill(null, f, 10);
      c.lineCap = 'round';
    };
    arc(149, 210, '#fbbc05');
    arc(206, 317, '#ea4335');
    arc(42, 153, '#34a853');
    arc(-2, 46, '#4285f4');
    box(1, -4, 23, 9, 0, '#4285f4');
    back();
  }
  function windowMark(x, y, k) {
    pose(x, y, k);
    ['#f35325', '#81bc06', '#05a6f0', '#ffba08'].forEach((f, i) =>
      box((i % 2) * 25 - 24, floor(i / 2) * 25 - 24, 23, 23, 1, f),
    );
    back();
  }
  function smile(x, y, k, col = ink) {
    pose(x, y, k);
    path('M-33 -4 Q0 16 30 -5 C30 1 17 13 0 13 Q-19 13 -33 -4Z', col);
    path('M18 -7 Q25 -14 36 -10 Q39 -2 29 6 Q32 -2 31 -7 Z', col);
    back();
  }
  function badge(id, x, y, size) {
    const color = pal(id)[1];
    pose(x, y, size / 46);
    box(
      -23,
      -23,
      46,
      46,
      14,
      id === 'GOOGL' || id === 'GOOG' || id === 'MSFT' ? white : color,
      ink,
      1.7,
    );
    if (id === 'GOOGL' || id === 'GOOG') googleG(0, 0, 0.64);
    else if (id === 'AMZN') {
      big('a', -1, -5, 31, ink);
      smile(0, 9, 0.38);
    } else if (id === 'MSFT') windowMark(0, 0, 0.605);
    else if (id === 'META')
      path('M0 -4 C-15 -28 -25 25 -6 6 L5 -7 C21 -25 21 24 5 4 L-2 -6', null, '#134bcb', 4.4);
    else if (id === 'REST') {
      for (let i = 0; i < 4; i++) box(-14 + (i % 2) * 16, -14 + floor(i / 2) * 16, 12, 12, 3, ink);
    } else if (id === 'CMG') {
      dot(0, 0, 17, '#932c20', white, 1.7);
      path('M-5 -9 C-15 1 -4 12 8 9 C-1 8 7 -11 -5 -9 M-3 -9 Q-1 -14 4 -10', white, white, 1.2);
    } else if (id === 'CASH') txt('$', 0, 1, 26);
    else txt(id, -0.3, 1, id.length > 2 ? 14 : 21, ink, 36, 'center', 'DM', 950);
    back();
  }
  function caption(text, kind) {
    if (!text) return;
    const maxWidth = 360;
    let size = 22;
    function wrap(s) {
      setFont(s, 760, 'DM', -s * 0.02);
      let words = text.split(' '),
        lines = [],
        line = '';
      for (let w of words) {
        if (line && c.measureText(line + ' ' + w).width > maxWidth) {
          lines.push(line);
          line = w;
        } else line += (line ? ' ' : '') + w;
      }
      if (line) lines.push(line);
      // For two lines prefer a natural, balanced line break.
      if (lines.length === 2) {
        let cost = Infinity;
        for (let i = 1; i < words.length; i++) {
          let a = words.slice(0, i).join(' '),
            b = words.slice(i).join(' '),
            w1 = c.measureText(a).width,
            w2 = c.measureText(b).width;
          let next =
            abs(w1 - w2) +
            (w1 < w2 ? 9 : 0) +
            (/ (the|of|a|an|to|just|nearly|in|an?|at|\$\d+)$/.test(a) ? 115 : 0);
          if (max(w1, w2) <= maxWidth && next < cost) {
            cost = next;
            lines = [a, b];
          }
        }
      }
      return lines;
    }
    let lines = wrap(size);
    while (lines.length > 3 && size > 17) {
      size--;
      lines = wrap(size);
    }
    const w = min(397, max(...lines.map((s) => c.measureText(s).width)) + 33),
      lh = size * 1.24,
      h = lh * lines.length + 20,
      mid = 673;
    box(
      225 - w / 2,
      mid - h / 2,
      w,
      h,
      15,
      kind ? '#121225e8' : '#101124',
      kind ? '#ffffff20' : null,
      1.2,
    );
    lines.forEach((s, i) =>
      txt(
        s,
        225,
        mid + 1 + (i - (lines.length - 1) / 2) * lh,
        size,
        white,
        w - 24,
        'center',
        'DM',
        760,
        -0.02,
      ),
    );
  }

  // A parcel starts on a belt. Two hinged flaps rotate apart. The racks telescope
  // out of the same box and the cloud rises directly from its networking ports.
  function carton(x, y, k, open = 0, inside = () => {}, roll = 0) {
    pose(x, y, k, roll);
    const L = [-104, -39],
      R = [49, -20],
      B = [104, -53],
      A = [-50, -72];
    const F = [-27, -29.5],
      G = [27, -62.5];
    const theta = open * 2.53;
    const hinge = (point, side) => [
      point[0] + side * 76.5 * cos(theta),
      point[1] + side * 9.5 * cos(theta) - 76.5 * sin(theta),
    ];
    poly([L, R, B, A], '#683416', ink, 3);
    // Front-left corner seam and interior are occluded by the payload.
    if (open > 0.003) {
      poly([A, B, [88, -76 - 24 * open], [-55, -89 - 17 * open]], '#e79338', ink, 3);
      poly([A, L, hinge(L, 1), hinge(A, 1)], '#fac267', ink, 3);
      poly([hinge(B, -1), hinge(R, -1), R, B], '#e6943a', ink, 3);
      inside();
    }
    poly([R, B, [104, 58], [49, 94]], ramp(-40, 126, '#d87922', '#e49130'), ink, 3.6);
    poly([L, R, [49, 94], [-104, 74]], ramp(-38, 130, '#ffca74', '#efa040'), ink, 3.6);
    poly(
      [
        [-104, 62],
        [49, 82],
        [49, 91],
        [-104, 72],
      ],
      '#db8938',
    );
    line(-102, -35, 47, -16, '#ffe091', 2.5);
    pose(-27, 23, 1, 0.126);
    smile(0, 9, 1.35);
    back();
    poly(
      [
        [-45, -31],
        [-12, -27],
        [-12, -1],
        [-18, -4],
        [-22, 0],
        [-27, -5],
        [-33, -1],
        [-38, -6],
        [-45, -2],
      ],
      ink,
    );
    for (let i = 0; i < 9; i++)
      line(-40 + i * 3, -23 + i * 0.38, -40 + i * 3, -10 + i * 0.38, '#617698', i % 2 ? 1.5 : 0.6);
    // Side label follows the side plane's shear.
    c.save();
    c.transform(1, -0.64, 0, 1, 61, -7);
    box(0, 0, 32, 48, 1, paper, ink, 1.6);
    for (let i = 0; i < 10; i++) line(4 + i * 2.5, 23, 4 + i * 2.5, 41, ink, i % 3 ? 1.3 : 2);
    box(3, 4, 8, 8, 1, ink);
    line(15, 5, 28, 5, ink, 1.8);
    line(15, 10, 25, 10, ink, 1.5);
    line(3, 17, 27, 17, ink, 2);
    back();
    if (open <= 0.003) {
      poly([L, R, B, A], '#ffe1a0', ink, 3.6);
      poly(
        [
          [-45, -31],
          [-12, -27],
          [43, -60],
          [10, -64],
        ],
        ink,
      );
      for (let i = 0; i < 3; i++)
        line(-32 + i * 15, -33 - i * 9, -19 + i * 15, -31 - i * 9, '#526386', 2);
      poly(
        [
          [9, -28],
          [35, -25],
          [70, -46],
          [46, -50],
        ],
        paper,
        ink,
        1.2,
      );
      for (let i = 0; i < 6; i++)
        line(22 + i * 4, -33 + i * 0.5, 41 + i * 4, -44 + i * 0.5, ink, i % 2 ? 1 : 2);
    } else {
      let a = hinge(L, 1),
        b = hinge(R, -1);
      poly([L, [L[0] + 17, L[1] + 2], [a[0] + 14, a[1]], a], '#f8bd5e', ink, 2.8);
      poly([R, B, hinge(B, -1), b], '#ffc564', ink, 3);
      line(R[0] + 4, R[1] - 6, b[0] + 1, b[1] + 3, '#ffe1a3', 3);
    }
    back();
  }
  function rack(x, y, k, n, t, col = '#2466e9') {
    pose(x, y, k);
    for (let j = 0; j < n; j++) {
      let Y = -23 * j;
      poly(
        [
          [-63, Y - 17],
          [47, Y - 17],
          [64, Y - 27],
          [-45, Y - 27],
        ],
        '#a9d7ff',
        ink,
        2.8,
      );
      poly(
        [
          [47, Y - 17],
          [64, Y - 27],
          [64, Y - 6],
          [47, Y + 4],
        ],
        '#234386',
        ink,
        2.8,
      );
      box(-63, Y - 17, 110, 21, 4, col, ink, 2.8);
      box(-57, Y - 12, 54, 11, 3, ink);
      for (let a = 0; a < 7; a++) line(-52 + a * 7, Y - 9, -52 + a * 7, Y - 4, '#5e7398', 1.7);
      dot(35, Y - 6.5, 4, sin(j * 1.8 + t * 6) > -0.32 ? mint : butter, ink, 1.5);
      dot(21, Y - 6.5, 3.8, sin(j * 2 + t * 4) > -0.16 ? butter : '#b7ceff', ink, 1.5);
    }
    back();
  }
  function belt(t, y) {
    box(-10, y + 8, 480, 51, 12, '#595b83', ink, 3.8);
    box(-10, y - 2, 480, 17, 7, '#c5c9df', ink, 3.7);
    box(-10, y + 53, 480, 11, 2, '#373755', ink, 3.1);
    for (let i = 0; i < 11; i++) {
      let x = i * 47 - 15;
      dot(x, y + 34, 14, '#9d9fbe', ink, 3);
      pose(x, y + 34, 1, t * 1.8);
      dot(0, 0, 6, '#d9d9ed', ink, 1.7);
      line(-3, 0, 3, 0, ink, 2);
      back();
      line(((x + t * 25) % 510) - 32, y + 1, ((x + t * 25) % 510) - 38, y + 12, ink, 2);
    }
  }
  function packageScene(t, a, b, u) {
    const intro = tween(t, 0.53, bounce),
      opens = tween(t - (u != null ? u + 0.52 : a - 0.41), 0.54, smooth),
      lift = tween(t - a + 0.12, 0.74, bounce);
    const profit = tween(t - b + 0.05, 0.67, smooth);
    const center = 225 - 260 * (1 - intro) - 78 * profit,
      Y = 309 + 69 * lift - 11 * profit;
    const scale = 1.095 - 0.38 * lift - 0.076 * profit;
    pose(0, 0);
    clip(0, 152, 450, 300, 0);
    belt(t, 402 + 42 * lift);
    oval(center, 401 + 40 * lift, 122 - 36 * lift, 12, '#80441f77');
    const shake = u != null && t > u && t < u + 0.58 ? sin((t - u) * 31) * 0.043 : 0;
    carton(
      center,
      Y - 3 * abs(sin(t * 4)),
      scale,
      opens,
      () => {
        pose(0, -43);
        opacity(tween(lift, 0.3));
        rack(0, 0, 0.93, 1 + floor(min(3, lift * 3.72)), t);
        for (let i = 0; i < 3; i++) {
          let y = -104 + ((t * 64 + i * 13) % 36);
          dot(-18 + i * 18, y, 3.2, mint, ink, 1);
        }
        cloud(0, -146 + 4 * sin(t * 2.4), 1.29 * lift, white);
        big('AWS', -1, -158 + 4 * sin(t * 2.4), 46, ink, 133);
        back();
      },
      shake + 0.025 * (1 - intro),
    );
    back();
    if (profit > 0.005) {
      pose(326, 306, 0.93 * profit, -0.055);
      envelope(-61, -103, 122, 202, 18, paper, 4);
      small('PROFIT', 0, -83, 14, ink);
      for (let j = 0; j < 3; j++) {
        let y = 55 - 53 * j;
        dot(0, y, 21, '#ebe8e3', '#bfbcc7', 2);
        txt('$', 0, y, 21, '#a6a4b5');
        if (j < 2) {
          const e = tween(t - b - 0.38 - j * 0.34, 0.62, bounce);
          if (e > 0) cashCoin(-149 * (1 - e), y - 55 * sin(PI * e), 1.05 * e, t + j);
        }
      }
      back();
    }
    if (opens > 0.3) {
      for (let i = 0; i < 9; i++) {
        const z = clamp((t - (u != null ? u + 0.72 : a - 0.25) - 0.04 * (i % 4)) / 1.14);
        sparkle(
          225 + Math.cos(i * 2.1) * (91 + 75 * z),
          345 - 133 * z + 30 * cos(i),
          10 * sin(z * PI),
          i % 2 ? white : ink,
        );
      }
    }
  }
  function cashCoin(x, y, k, t, col = butter) {
    pose(x, y, k, 0.12 * sin(t));
    dot(1, 4, 21, '#e48522', ink, 2.4);
    dot(0, 0, 21, col, ink, 2.4);
    dot(0, 0, 16, null, '#db7c26', 1.8);
    txt('$', 0, 0, 26, ink, 24);
    path('M-15 -7 Q-13 -12 -9 -14', null, white, 2.9);
    back();
  }
  function coins(x, y, k, n) {
    pose(x, y, k);
    for (let i = 0; i < n; i++) {
      const h = -i * 8;
      box(-30, h - 4, 60, 12, 5, '#ee8e28', ink, 2);
      for (let j = 0; j < 10; j++) line(-25 + j * 5.5, h, -25 + j * 5.5, h + 5, '#ffd454', 1.4);
      oval(0, h - 4, 30, 7.5, butter, ink, 2);
      oval(0, h - 4, 20, 4.5, null, '#e79820', 1.6);
    }
    back();
  }
  function taxScene(t, a, b) {
    const e = tween(t, 0.55, bounce),
      drop = tween(t - a + 0.02, 0.58),
      stamp = tween(t - a - 0.78, 0.32, bounce),
      fall = tween(t - b + 0.1, 0.67, smooth);
    oval(231, 416, 146, 15, '#38437740');
    pose(219 - 51 * drop, 311 + 9 * (1 - e), e, -0.105 + 0.024 * sin(t * 1.7));
    box(-99, -87, 203, 204, 22, '#3551dd', ink, 4);
    box(-100, -99, 203, 201, 22, '#6078fa', ink, 4);
    box(-80, -80, 163, 58, 12, '#daf3e5', ink, 3);
    box(-73, -73, 148, 7, 4, '#29305d29');
    txt(
      fall > 0.65 ? '$2.71B' : stamp > 0.65 ? '−$15.93B' : drop > 0.2 ? '$18.64B' : 'META',
      -3,
      -47,
      27,
      ink,
      140,
      'center',
      'Mono',
      600,
    );
    for (let i = 0; i < 12; i++) {
      let x = -80 + (i % 4) * 42,
        y = -8 + floor(i / 4) * 33;
      box(x, y + 4, 35, 24, 6, '#243476', ink, 2.1);
      box(x, y, 35, 23, 6, [3, 7, 11].includes(i) ? '#ffad85' : paper, ink, 2.1);
      txt('789−456+123='[i], x + 17, y + 12, 18, ink);
    }
    back();
    // This was a non-cash charge. Print an accounting entry on paper.
    if (drop > 0.001) {
      pose(325, 312, 0.91 * drop, 0.112);
      path(
        'M-61 -89 L-49 -82 L-37 -89 L-25 -82 L-13 -89 L-1 -82 L11 -89 L23 -82 L35 -89 L47 -82 L60 -89 V97 L48 90 L36 97 L24 90 L12 97 L0 90 L-12 97 L-24 90 L-36 97 L-48 90 L-61 97 Z',
        paper,
        ink,
        3.5,
      );
      small('META', 0, -60, 17);
      for (let j = 0; j < 4; j++)
        line(-43, -36 + 13 * j, 41 - 12 * (j % 2), -36 + 13 * j, '#787891', 3);
      for (let k = 0; k < 17; k++) line(-43 + 5 * k, 54, -43 + 5 * k, 72, ink, k % 2 ? 1.6 : 3);
      box(-48, 10, 96, 33, 3, fall > 0.52 ? '#c9f4e3' : '#ffd8d5');
      txt(fall > 0.52 ? '$2.71B' : '−$15.93B', 0, 27, 20, ink, 89);
      back();
    }
    if (stamp > 0.001) {
      pose(303, 189 + 8 * stamp, 1.12 - 0.26 * stamp + 0.08 * sin(PI * fall), -0.12 + 0.12 * fall);
      opacity(stamp);
      box(-94, -33, 188, 66, 9, '#fff6ef', ink, 3.5);
      box(-88, -27, 176, 54, 6, null, red, 3);
      txt(fall > 0.48 ? 'NON-CASH' : 'TAX CHARGE', 0, 2, 26, red, 163, 'center', 'DM', 950, 0.005);
      back();
    }
    if (stamp > 0.1 && stamp < 1)
      for (let i = 0; i < 5; i++) sparkle(170 + i * 50, 190 - 19 * cos(i), 13 * sin(PI * stamp), white);
  }
  function storefront(x, y, k, lit, id = 'CMG') {
    pose(x, y, k);
    const roof = id === 'CMG' ? '#c94428' : '#09956a',
      tint = id === 'CMG' ? '#ffab61' : '#4ab596';
    box(-102, -123, 204, 127, 4, '#ffefd7', ink, 3.6);
    box(-105, -142, 210, 47, 7, roof, ink, 3.6);
    box(-98, -136, 196, 34, 4, null, paper, 1.5);
    txt(id === 'CMG' ? 'CHIPOTLE' : 'COFFEE', 0, -118, 23, paper, 186, 'center', 'Black', 400, 0.003);
    box(-91, -72, 105, 60, 4, lit ? '#ffd262' : '#88c9dd', ink, 3.2);
    box(28, -72, 60, 76, 4, '#7cc3df', ink, 3.3);
    line(57, -70, 57, 0, ink, 3);
    line(66, -30, 66, -16, ink, 3.8);
    for (let i = 0; i < 3; i++) line(-70 + 26 * i, -60, -90 + 26 * i, -29, '#ffffff98', 6);
    for (let i = 0; i < 9; i++) {
      let x = -108 + 24 * i;
      box(x, -102, 24, 30, [0, 0, 9, 9], i % 2 === 0 ? tint : white, ink, 2.7);
    }
    box(-109, 0, 218, 10, 4, '#d3b59a', ink, 3);
    if (lit) {
      dot(-37, -43, 21, roof, ink, 2.4);
      small('OPEN', -37, -42, 11, white, 'center', 36);
    }
    back();
  }
  function restaurant(t, a, b) {
    const enter = tween(t, 0.48, bounce),
      expand = tween(t - a + 0.1, 0.75, smooth),
      focus = tween(t - b, 0.52, smooth);
    line(19, 404, 431, 404, ink, 3);
    for (let i of [-1, 1]) {
      let scale = tween(t - a - (i < 0 ? 0.3 : 0.64), 0.68, bounce);
      pose(0, 0);
      opacity(1 - 0.54 * focus);
      storefront(225 + i * 143, 395, 0.62 * scale, true);
      back();
    }
    storefront(225, 397, (1.19 - expand * 0.39 + 0.14 * focus) * enter, true);
    if (expand > 0.08) {
      const y = 206 + 10 * (1 - expand) + 2 * sin(t * 1.65);
      pose(225, y, 0.97 * expand, -0.043);
      envelope(-104, -20, 208, 40, 13, butter, 3);
      txt('84 new locations', 0, 1, 22, ink, 190);
      back();
    } else {
      cloud(340, 229, 0.45);
      cloud(98, 278, 0.34);
    }
    for (let i = 0; i < 3; i++) {
      let x = 151 + i * 75;
      line(x, 418, x + 33, 418, '#ffffffc9', 4);
    }
  }

  function building(x, y, k, f, cols, rows, darken = 0) {
    pose(x, y, k);
    let w = cols * 25 + 12,
      h = rows * 28 + 17;
    poly(
      [
        [0, -h],
        [w, -h],
        [w + 16, -h - 10],
        [16, -h - 10],
      ],
      paper,
      ink,
      2.8,
    );
    poly(
      [
        [w, -h],
        [w + 16, -h - 10],
        [w + 16, -10],
        [w, 0],
      ],
      '#46496d',
      ink,
      2.8,
    );
    box(0, -h, w, h, 2, f, ink, 3.2);
    for (let j = 0; j < rows; j++)
      for (let i = 0; i < cols; i++) {
        let x = i * 25 + 11,
          y = -h + 10 + j * 28,
          z = clamp((darken - rand(j * cols + i)) / 0.13);
        box(x, y, 16, 19, 2, '#5ba5df', ink, 2);
        line(x + 5, y + 6, x + 10, y + 4, '#c6eafd', 2.4);
        if (z) {
          pose();
          opacity(z);
          box(x + 1, y + 1, 14, 17, 1, '#44475c');
          back();
        }
      }
    back();
  }
  function workforce(t, a, b) {
    const s = tween(t, 0.75),
      dim = 0.68 * tween(t - a, 0.98, smooth),
      badgeIn = tween(t - b + 0.14, 0.58, bounce);
    cloud(151 - 6 * t, 274, 0.56);
    cloud(325 + 1.9 * t, 224, 0.46);
    oval(227, 408, 167, 14, '#76482f40');
    pose(0, 409, 1, 0, 0.9 * s);
    building(78, -3, 0.79, '#e7b578', 3, 6, dim);
    building(267, -7, 0.91, '#e7b578', 3, 5, dim);
    building(145, 5, 1, '#ffdfa6', 5, 7, dim);
    box(171, -253, 81, 45, 6, paper, ink, 3);
    big('a', 211, -238, 32);
    smile(211, -222, 0.54);
    back();
    if (badgeIn > 0) {
      pose(288, 321, badgeIn, 0.146);
      envelope(-63, -69, 126, 138, 14, paper, 5);
      box(-20, -78, 40, 18, 4, ink);
      dot(0, -76, 4, paper);
      big('90', 0, -19, 59, ink, 98);
      small('DAYS', 0, 18, 17);
      line(-36, 42, 36, 42, ink, 2);
      back();
    }
  }
  function azureDeal(t, a, b) {
    const s = tween(t, 0.56, bounce),
      sig = tween(t - a - 0.28, 1.05, smooth),
      shift = tween(t - b, 0.7, smooth);
    oval(222, 413, 139, 13, '#27398431');
    pose(186 + 40 * shift, 307 + 12 * sin(t * 1.3), s, -0.1 + 0.026 * sin(t * 1.2));
    envelope(-85, -112, 170, 215, 12, paper, 6);
    windowMark(-48, -79, 0.65);
    small('AZURE', 14, -80, 18, ink, 'center', 88);
    for (let i = 0; i < 3; i++)
      line(-60, -44 + 14 * i, 57 - (i % 2) * 34, -44 + 14 * i, '#888ca4', 3.7);
    line(-60, 62, 60, 62, '#888ca4', 2.1);
    pose();
    clip(-62, 0, 123 * sig, 69);
    path(
      'M-55 40 Q-23 -5 -46 42 C-56 62 -24 44 -18 16 Q-12 -1 -17 42 Q-16 54 0 28 C12 11 -2 57 22 29 Q33 14 29 37 L54 31',
      null,
      indigo,
      4,
    );
    back();
    pose(-57 + 115 * sig, 45 - 13 * sin(sig * 41), 1, 0.61);
    poly(
      [
        [-10, -32],
        [10, -32],
        [0, 0],
      ],
      amber,
      ink,
      3,
    );
    box(-10, -145, 20, 114, 5, indigo, ink, 3);
    box(-10, -139, 20, 21, 3, butter, ink, 2);
    back();
    back();
    cloud(318, 288 - 78 * shift + 3 * sin(t * 1.3), 0.97);
    txt('Azure', 319, 273 - 78 * shift + 3 * sin(t * 1.3), 24, ink, 98);
  }
  function cloudTech(id, t, a, b) {
    let g = id === 'GOOGL',
      enter = tween(t, 0.58, bounce),
      grow = tween(t - a + 0.14, 0.72, bounce);
    oval(223, 411, 132, 17, '#313b7444');
    const dy = sin(t * 1.8) * 4;
    pose(225, 395, enter);
    rack(0, 0, 1.41, 2 + round(grow * 1.9), t, g ? '#4483fa' : '#128a98');
    for (let j = 0; j < 3; j++) line(-27 + j * 27, -66, -27 + j * 27, -100 - 80 * grow, ink, 2.1);
    back();
    pose(225, 296 - 53 * grow + dy, enter);
    cloud(0, 0, 1.41);
    if (g) googleG(0, -21, 1.65);
    else windowMark(0, -22, 1.61);
    back();
    if (t > b) {
      for (let i = 0; i < 2; i++) {
        let p = tween(t - b - 0.12 * i, 0.55, bounce);
        cloud(225 + (i ? 1 : -1) * 126, 326 + 12 * sin(i + t), 0.47 * p);
      }
    }
  }
  function telecom(t, a, b) {
    const enter = tween(t, 0.67, bounce),
      wave = tween(t - a, 0.66),
      move = tween(t - b, 0.78, smooth);
    oval(223, 408, 139, 16, '#354d2440');
    pose(250, 405, enter);
    for (let i = 0; i < 5; i++) {
      let w = 13 + i * 6;
      line(-w, -170 + 34 * i, w + 6, -136 + i * 34, ink, 3);
      line(w, -170 + 34 * i, -w - 6, -136 + i * 34, ink, 3);
    }
    for (let s of [-1, 1]) {
      line(0, -187, s * 43, 0, ink, 10);
      line(0, -187, s * 43, 0, '#888cad', 4);
    }
    dot(0, -188, 11, ink);
    dot(0, -188, 5, mint);
    for (let j = 1; j < 4; j++)
      for (let s of [-1, 1]) {
        pose(0, -188, s, 0, 1);
        opacity(0.2 + 0.77 * wave * (0.5 + 0.5 * cos(j - t * 4)));
        c.beginPath();
        c.arc(0, 0, 16 + 18 * j, -0.8, 0.8);
        fill(null, ink, 5.5);
        back();
      }
    back();
    pose(164 + 48 * move, 322 + 7 * sin(t * 1.6), enter * (1 - 0.25 * move), -0.14 + 0.14 * move);
    for (let i = 0; i < 8; i++) {
      let x = -43 + i * 12;
      line(x, -69, x, 69, ink, 7);
      line(-69, x, 69, x, ink, 7);
      line(x, -69, x, 69, butter, 3);
      line(-69, x, 69, x, butter, 3);
    }
    envelope(-57, -57, 114, 114, 12, '#425356');
    box(-41, -41, 82, 82, 7, '#a4df48', ink, 3);
    big('AI', 0, 2, 50);
    back();
  }
  function pump(t, a, b) {
    let p = 0.32 * sin(t * 2.34),
      e = tween(t, 0.65, bounce);
    oval(216, 410, 157, 12, '#3251724d');
    pose(223, 396, e);
    for (let d of [-1, 1]) {
      line(0, -135, d * 53, 0, ink, 12);
      line(0, -135, d * 53, 0, '#8593b4', 6);
    }
    line(-20, -65, 20, -65, ink, 7);
    line(-35, -41, 35, -41, ink, 7);
    dot(-72, -45, 38, '#52687b', ink, 4);
    dot(-72, -45, 26, '#8eabca', ink, 3);
    let wheelX = -72 + 23 * cos(2.34 * t),
      wheelY = -45 + 23 * sin(t * 2.34);
    line(wheelX, wheelY, -97 * cos(p), -135 - 97 * sin(p), ink, 8);
    line(wheelX, wheelY, -97 * cos(p), -135 - 97 * sin(p), '#c8def1', 4);
    dot(wheelX, wheelY, 5, butter, ink, 2.4);
    line(108 * cos(p), -135 + 100 * sin(p), 108 * cos(p), -1, ink, 4.1);
    pose(0, -135, 1, p);
    box(-109, -8, 215, 16, 3, '#2f6dce', ink, 3);
    path('M88 -27 Q126 -15 105 45 L85 43Z', '#ff714c', ink, 4);
    dot(0, 0, 10, butter, ink, 3);
    back();
    box(-132, -5, 269, 14, 5, '#718098', ink, 3);
    back();
    const d = tween(t - a + 0.02, 0.64, bounce);
    pose(318, 361, 0.95 * d);
    box(-36, -39, 72, 90, 10, '#40516e', ink, 3.3);
    oval(0, -36, 36, 11, '#8693b6', ink, 3);
    for (let y of [-21, 26]) box(-39, y, 78, 7, 3, '#7a92bd', ink, 2);
    path('M0 -12 C-35 26 33 27 0 -12', butter);
    back();
  }
  function shareCount(t, a, b) {
    const k = tween(t, 0.63, bounce),
      joined = tween(t - b, 0.72, smooth);
    oval(220, 413, 141, 14, '#c05f644b');
    for (let i = 0; i < 3; i++) {
      let old = 1 - joined;
      pose(
        225 + (i - 1) * (65 + 29 * old),
        297 + abs(i - 1) * 16,
        k * (i === 1 ? 1.03 : 1 - 0.88 * joined),
        (i - 1) * 0.2 * old,
      );
      envelope(-61, -89, 122, 181, 8, paper);
      box(-54, -82, 108, 162, 4, null, red, 1.7);
      small('XOM', 0, -49, 19, red);
      for (let y of [-22, -8, 6]) line(-31, y, 31, y, '#9894af', 3);
      cashCoin(0, 46, 1.05, t);
      back();
    }
    coins(293, 405, 1.03, 9 - round(tween(t - a, 0.9) * 3));
  }
  function cafe(t, a, b) {
    const k = tween(t, 0.66, bounce);
    oval(224, 412, 120, 16, '#3f6b5255');
    pose(205, 325, k * 0.9, -0.09 + 0.056 * sin(t * 1.6));
    for (let i = -1; i <= 1; i++) {
      let q = sin(t * 2 + i) * 8;
      path(
        'M' + i * 31 + ' -118 q' + (-20 + q) + ' -15 0 -28 q' + (20 + q) + ' -15 2 -30',
        null,
        '#ffffffb2',
        7,
      );
    }
    poly(
      [
        [-76, -84],
        [76, -84],
        [51, 96],
        [-51, 96],
      ],
      paper,
      ink,
      4,
    );
    poly(
      [
        [-72, -53],
        [72, -53],
        [58, 47],
        [-58, 47],
      ],
      '#078862',
      ink,
      3,
    );
    box(-80, -110, 160, 23, 7, '#36454e', ink, 3.2);
    box(-86, -91, 172, 18, 7, '#576975', ink, 3.5);
    dot(0, -3, 37, paper, ink, 2.3);
    pose(0, -4, 0.77, 0.53);
    oval(0, 0, 22, 32, '#9d5827', ink, 3);
    path('M1 -32 C-24 -4 23 4 0 32', null, paper, 5);
    back();
    back();
    cashCoin(304, 298 - 33 * tween(t - a, 0.63) + 4 * cos(t * 2), 1.65, t);
    if (t > b - 0.18) {
      pose(313, 348, 0.95 * tween(t - b + 0.18, 0.6, bounce), 0.13);
      envelope(-52, -51, 104, 102, 5, paper);
      small('ORDER', 0, -26, 15);
      for (let i of [0, 1, 2]) line(-33, -3 + i * 14, 33, -3 + i * 14, '#5f7881', 3);
      back();
    }
  }
  function handset(t, a, b) {
    let enter = tween(t, 0.56, bounce);
    oval(231, 417, 108, 12, '#5a409040');
    pose(222, 307 + 4 * sin(t * 1.86), enter, -0.11 + 0.06 * sin(t * 1.46));
    box(-78, -120, 156, 244, 25, '#7760a5', ink, 4);
    box(-82, -124, 156, 244, 25, ink);
    box(-75, -116, 142, 230, 21, ramp(-116, 220, '#f3eaff', '#a280fc'));
    box(-30, -110, 50, 13, 7, ink);
    big('$', -5, -51, 65, ink);
    for (let i = 0; i < 4; i++) {
      let h = 36 + i * 4 + tween(t - a - i * 0.14, 0.65) * (6 + i * 13);
      box(-58 + i * 29, 86 - h, 20, h, 5, i === 3 ? mint : paper, ink, 2);
    }
    back();
    sparkle(325, 251 + sin(t * 2) * 5, 23, white, 0.2, ink);
  }
  function tapping(t, a, b) {
    const e = tween(t, 0.55, bounce),
      tap = (1 - cos(t * 2.45)) / 2;
    oval(211, 414, 116, 11, '#814e1f33');
    pose(193, 321, e, -0.17);
    box(-74, -99, 148, 202, 20, '#575c82', ink, 4);
    box(-74, -108, 148, 198, 20, '#8289ae', ink, 4);
    box(-60, -89, 120, 78, 9, '#a4fadb', ink, 3);
    path('M-22 -48 L-7 -33 L25 -66', null, green, 9);
    for (let i = 0; i < 12; i++)
      box(-58 + (i % 4) * 30, 3 + floor(i / 4) * 24, 24, 17, 4, i === 11 ? mint : paper, ink, 2.5);
    back();
    pose(301 - 29 * tap, 247 - 22 * tap, e, 0.29 - 0.09 * tap);
    envelope(-92, -56, 184, 112, 13, '#204dcc', 4);
    box(-74, -16, 36, 26, 5, butter, ink, 2);
    line(-71, -6, -42, -6, ink, 1);
    txt('VISA', 46, 29, 26, paper, 74, 'center', 'Black', 400, 0);
    back();
    for (let i = 0; i < 3; i++) {
      pose(222, 247, 1, 0.28);
      opacity(0.15 + 0.85 * tap);
      c.beginPath();
      c.arc(0, 0, 23 + i * 13, PI * 0.72, PI * 1.35);
      fill(null, white, 4);
      back();
    }
  }
  function priceTags(t, row, m) {
    const appear = tween(t, 0.69, bounce),
      show = tween(t - m + 0.26, 0.61, bounce);
    for (let i of [0, 1]) {
      const x = i ? 301 : 146,
        k = i ? show : appear;
      pose(x, 306 + sin(t * 1.4 + i) * 6, k, i ? 0.1 : -0.1);
      envelope(-82, -82, 164, 163, 20, i ? pal(row.id)[0] : paper);
      small(i ? 'AT END' : 'AT START', 0, -45, 14);
      if (row.parts.length === 1)
        big(dollar(i ? row.parts[0].to : row.parts[0].from), 0, -2, 32, ink, 148);
      else big(moneyShort(row.value + (i ? row.delta : 0), false), 0, -2, 33, ink, 148);
      small(row.parts.length === 1 ? 'PER SHARE' : 'POSITION', 0, 39, 12);
      back();
    }
    pose(224, 302, show);
    dot(0, 0, 22, ink);
    path('M-10 0H10M2 -8L10 0L2 8', null, white, 3);
    back();
  }

  // Each metric is tied to a reviewed field. Bars share a quantitative scale
  // within a chart. Unrelated units get text-only facts instead of false axes.
  function stats(r) {
    const { a, b, key } = r;
    const YOY = 'vs. a year earlier';
    const paired = (title, one, two, domain = 40) => ({
      title,
      sub: YOY,
      rows: [
        [one, rate(a, String(a).includes('.') ? 1 : 0), a / domain],
        [two, rate(b, String(b).includes('.') ? 1 : 0), b / domain],
      ],
    });
    switch (key) {
      case 'AMZN':
        return {
          title: 'Amazon’s cloud business',
          sub: 'Q3 2025',
          rows: [
            ['Share of sales', a + '%', a / 100],
            ['Share of operating profit', b + '%', b / 100],
          ],
          note: 'Reported profit includes $4.3B in special charges.',
        };
      case 'META':
        return {
          title: 'Meta’s profit',
          sub: 'Q3 2025',
          rows: [
            ['Without the charge', '$' + a + 'B', a / 20],
            ['Reported', '$' + b + 'B', b / 20],
          ],
          note: 'Meta’s estimate excludes the $15.93B tax charge.',
        };
      case 'CMG':
        return paired('Sales growth', 'All restaurants', 'Comparable restaurants', 8);
      case 'GOOGL':
        return paired('Revenue growth', 'Google Cloud', 'All of Alphabet');
      case 'MSFT':
        return paired('Revenue growth', 'Azure & other cloud', 'All of Microsoft');
      case 'AAPL':
        return paired('Apple’s results', 'Revenue', 'Adjusted earnings per share', 15);
      case 'V':
        return paired('Visa’s results', 'Transactions processed', 'Net revenue', 15);
      case 'SBUX':
        return {
          title: 'US stores',
          sub: YOY,
          rows: [
            ['Average order', rate(a, 0), 0.85],
            ['Number of orders', rate(b, 0), -0.85],
          ],
          note: 'Comparable store sales were flat.',
        };
      case 'CVX':
        return {
          title: 'Chevron',
          sub: YOY,
          rows: [
            ['Oil & gas production', rate(b, 0), b / 24],
            ['Profit', rate(a, 1), a / 24],
          ],
        };
      case 'XOM':
        return paired('ExxonMobil', 'Profit', 'Earnings per share', 15);
      case 'WORK':
        return {
          title: 'Amazon’s plan',
          sub: 'Oct 28, 2025',
          plain: true,
          rows: [
            ['Corporate roles to cut', '≈14,000'],
            ['Internal job search', '90 days'],
          ],
          note: 'Most affected staff were offered this window.',
        };
      case 'DEAL':
        return {
          title: 'OpenAI × Microsoft',
          sub: 'Oct 28, 2025',
          plain: true,
          rows: [
            ['Extra Azure purchases', '$250B'],
            ['Microsoft’s stake in OpenAI', '≈27%'],
          ],
          note: 'Ownership on a diluted basis at the time.',
        };
      case 'NVDA':
        return {
          title: 'Nvidia × Nokia',
          sub: 'Oct 28, 2025',
          plain: true,
          rows: [
            ['Planned investment', '$1B'],
            ['Price per share', '$6.01'],
          ],
          note: 'Subject to closing conditions.',
        };
      default:
        return null;
    }
  }
  function chart(t, ch) {
    let m = stats(ch.row.news);
    envelope(21, 442, 408, 162, 22, paper, 4);
    txt(m.title, 40, 468, 21, ink, m.sub === 'vs. a year earlier' ? 193 : 254, 'left', 'DM', 900);
    txt(m.sub, 410, 468, 15, '#535467', 150, 'right', 'DM', 620);
    line(40, 488, 410, 488, '#dcdad8', 1.5);
    const signed = m.rows[0][2] * m.rows[1][2] < 0;
    for (let i = 0; i < 2; i++) {
      let [label, val, f] = m.rows[i],
        y = 513 + i * 52,
        start = ch.beats[i ? 'b' : 'a'],
        anim = tween(t - start + 0.04, 0.54);
      if (i && anim <= 0) continue;
      pose(0, 6 * (1 - anim));
      opacity(i ? tween(t - start + 0.08, 0.22) : 1);
      let col = f < 0 ? red : f > 0 && signed ? green : ink;
      txt(label, 40, y + (m.plain ? 5 : 0), 18.4, ink, 253, 'left', 'DM', 710);
      big(val, 410, y + (m.plain ? 6 : 0), 27, col, 111, 'right');
      if (!m.plain) {
        const x0 = signed ? 225 : 40,
          end = abs(f) * anim * (signed ? 185 : 370);
        let fg = f < 0 ? '#f36c5d' : signed ? '#00b987' : i ? indigo : pal(ch.id)[2];
        box(40, y + 17, 370, 9, 5, '#dedfe8');
        if (end > 0.5) box(x0 - (signed && f < 0 ? end : 0), y + 17, end, 9, min(5, end / 2), fg);
        if (signed) line(225, y + 15, 225, y + 28, ink, 1.5);
      }
      back();
    }
    if (m.note && t > ch.beats.b - 0.09)
      txt(m.note, 225, 623, 14, ink, 407, 'center', 'DM', 675, -0.01);
  }
  function priceBlock(r, a) {
    envelope(21, 452, 408, 140, 22, paper, 4);
    let move = r.delta;
    small(
      abs(move) < 0.005 ? 'YOUR CHANGE' : move > 0 ? 'YOUR GAIN' : 'YOUR LOSS',
      42,
      486,
      14,
      ink,
      'left',
      176,
    );
    small('STOCK MOVE', 408, 486, 14, ink, 'right', 154);
    line(239, 478, 239, 566, '#dad8d7', 1.6);
    const col = abs(move) < 0.005 ? ink : move > 0 ? green : red;
    amt(move, 42, 537, 53, col, 179, 'left');
    big(rate(r.pctChange), 408, 537, 39, col, 149, 'right');
  }
  function company(f, ch, t) {
    const r = ch.row,
      { a, b, move, unbox } = ch.beats,
      id = ch.id;
    world(t, pal(id));
    top(f.a, t);
    badge(r.id, 49, 105, 50);
    big(displayName(r), 85, 101, 36, ink, 213, 'left');
    big(pct(r.weight), 424, 95, 28, ink, 110, 'right');
    txt('of your portfolio', 424, 120, 15, ink, 122, 'right', 'DM', 700);
    box(23, 144, 404, 6, 3, '#12122422');
    box(23, 144, max(1, (404 * r.weight) / 100), 6, 3, ink);
    switch (id) {
      case 'AMZN':
        packageScene(t, a, b, unbox);
        break;
      case 'META':
        taxScene(t, a, b);
        break;
      case 'CMG':
        restaurant(t, a, b);
        break;
      case 'WORK':
        workforce(t, a, b);
        break;
      case 'DEAL':
        azureDeal(t, a, b);
        break;
      case 'GOOGL':
      case 'MSFT':
        cloudTech(id, t, a, b);
        break;
      case 'NVDA':
        telecom(t, a, b);
        break;
      case 'CVX':
        pump(t, a, b);
        break;
      case 'XOM':
        shareCount(t, a, b);
        break;
      case 'SBUX':
        cafe(t, a, b);
        break;
      case 'AAPL':
        handset(t, a, b);
        break;
      case 'V':
        tapping(t, a, b);
        break;
      default:
        priceTags(t, r, move);
    }
    let reveal = ch.row.news ? tween(t - a + 0.28, 0.38, smooth) : 0;
    if (reveal < 1) {
      pose(0, 18 * reveal);
      opacity(1 - reveal);
      priceBlock(r, f.a);
      back();
    }
    if (reveal > 0) {
      pose(0, 20 * (1 - reveal));
      opacity(reveal);
      chart(t, ch);
      back();
    }
  }
  function treasury(f) {
    const { a } = f;
    if (a.rows.length <= 4) return a.rows;
    const first = a.rows.slice(0, 3),
      rest = a.rows.slice(3);
    return [
      ...first,
      {
        id: 'REST',
        name: 'Other ' + rest.length,
        weight: sumOf(rest, (r) => r.weight),
        delta: sumOf(rest, (r) => r.delta),
        value: sumOf(rest, (r) => r.value),
      },
    ];
  }
  function movement(a) {
    return abs(a) < 0.005 ? white : a > 0 ? mint : salmon;
  }
  function ledgerCover(a, t, isEnd) {
    const gain = a.delta,
      hero = movement(gain);
    big(isEnd ? 'Your final balance' : 'Your portfolio', 225, 104, 32, white, 383);
    if (!isEnd) {
      let pop = 1 + 0.035 * sin(clamp(t / 0.68) * PI);
      pose(225, 179, pop);
      amt(gain, 0, 1, 91, hero, 384);
      back();
      const info = moneyShort(a.start, false) + '  →  ' + moneyShort(a.end, false);
      setFont(21, 670, 'DM', -0.52);
      let dw = min(232, c.measureText(info).width),
        left = 225 - (dw + 130) / 2;
      txt(info, left, 249, 21, white, 232, 'left', 'DM', 670);
      box(left + dw + 17, 228, 113, 39, 20, hero);
      txt(rate(a.ret), left + dw + 73, 248, 20, ink, 97, 'center', 'DM', 890);
    } else {
      amt(a.end, 225, 176, 75, white, 395, 'center', true, false);
      const s = cash(gain) + '   ·   ' + rate(a.ret);
      txt(s, 225, 238, 27, hero, 376, 'center', 'DM', 820);
    }
  }
  const displayName = (r) => (r.issuer === 'GOOGL' ? 'Google' : r.name);
  function treemap(f, t, focus) {
    const a = f.a,
      [one, two, three] = a.rows;
    const x = 23,
      y = 328,
      w = 404,
      h = 257,
      gap = 6,
      w1 = round(((w - gap) * one.weight) / 100),
      x2 = x + w1 + gap,
      w2 = w - w1 - gap,
      h2 = round(((h - gap) * two.weight) / (two.weight + three.weight)),
      h3 = h - h2 - gap;
    const lead = f.selected[0];
    const cards = [
      [one, x, y, w1, h],
      [two, x2, y, w2, h2],
      [three, x2, y + h2 + gap, w2, h3],
    ];
    for (let [i, [r, l, top, w, h]] of cards.entries()) {
      const palet = pal(r.id),
        on = lead === r,
        e = tween(t - 0.075 * i, 0.51, bounce);
      let cy = top + h / 2;
      pose(l + w / 2, cy + 8 * (1 - e), 0.969 + 0.031 * e + focus * (on ? 0.022 : -0.013));
      box(
        -w / 2,
        -h / 2,
        w,
        h,
        18,
        r.id === 'GOOGL' ? '#bddeff' : palet[1],
        on && focus > 0.3 ? paper : null,
        3.6,
      );
      if (i === 0) {
        if (r.id === 'AMZN') {
          oval(1, 9, w * 0.31, 7, '#ad521f42');
          carton(
            0,
            -48 + 3 * sin(t * 1.9),
            min(0.653, w / 271),
            0,
            undefined,
            0.015 * sin(2 * t) - 0.042,
          );
        } else badge(r.id, 0, -53 + sin(t * 2) * 2, 85);
        txt(displayName(r), 0, 42, 22, ink, w - 18, 'center', 'DM', 800);
        big(pct(r.weight), 0, 87, 52, ink, w - 14);
      } else {
        let k = min(49, w * 0.28, h * 0.54);
        let z = -w / 2 + 14 + k * 0.5;
        badge(r.id, z, 0, k);
        let tx = z + k * 0.5 + 9,
          width = w - 31 - k;
        txt(displayName(r), tx, -h * 0.145, 19.4, ink, width, 'left', 'DM', 790);
        big(pct(r.weight), tx, h * 0.14, min(42, h * 0.37), ink, width, 'left');
      }
      if (focus > 0.001) {
        if (on) {
          pose(i === 0 ? 0 : w * 0.14, i === 0 ? -h * 0.39 : -h * 0.45, focus, -0.06);
          let d = i === 0 ? min(72, w * 0.46) : 44;
          box(-d, -22, 2 * d, 44, 12, night, white, 2);
          big(moneyShort(r.delta), 0, 1, i === 0 ? 33 : 23, movement(r.delta), d * 2 - 10);
          back();
        } else {
          opacity(focus * 0.265);
          box(-w / 2, -h / 2, w, h, 18, ink);
        }
      }
      back();
    }
  }
  function allocationList(f, t, rows) {
    let n = rows.length,
      h = n > 3 ? 62 : 73;
    for (let [i, r] of rows.entries()) {
      let a = tween(t - 0.08 * i, 0.55),
        y = 331 + i * (h + 6),
        w = 397;
      pose(15 * (1 - a), y);
      box(26, 0, w, h, 16, '#ffffff14', '#ffffff25', 1);
      let k = h * 0.64;
      badge(r.id, 59, h * 0.5, k);
      txt(displayName(r), 94, h * 0.39, 19.5, white, 205, 'left', 'DM', 720);
      big(pct(r.weight), 406, h * 0.49, 26, white, 87, 'right');
      box(94, h * 0.72, 201, 6, 3, '#ffffff22');
      box(94, h * 0.72, max(1, (r.weight / 100) * 201 * a), 6, 3, pal(r.id)[1]);
      back();
    }
  }
  function breadth(f, t) {
    const { a } = f,
      y = 333,
      N = a.impact.length;
    // One tile per holding for large books, sorted by magnitude of dollar impact.
    // Larger books are grouped into up to 100 tiles for the preview.
    small('HOW YOUR STOCKS MOVED', 225, 298, 15, '#d9dbf9');
    let k = min(100, N),
      cols = k > 20 ? 20 : min(k, 10),
      rows = Math.ceil(k / cols),
      d = min(19, 387 / cols);
    const by = rows === 1 ? y + 19 : y;
    for (let i = 0; i < k; i++) {
      const dotRow = a.impact[floor((i * N) / k)],
        s = tween(t - i * 0.003, 0.35, bounce);
      let x = 225 - (cols * d) / 2 + ((i % cols) + 0.5) * d;
      pose(x, by + floor(i / cols) * d, s);
      box(-7, -7, 14, 14, 4, movement(dotRow.delta));
      back();
    }
    const h = by + (rows - 0.5) * d + 23;
    txt(a.up + ' up', 164, h, 19, mint, 110, 'right');
    txt(a.down + ' down', 286, h, 19, salmon, 110, 'left');
    if (a.n > a.up + a.down) txt(a.n - a.up - a.down + ' flat', 225, h, 16, white, 92);
    else line(202, h, 248, h, '#c4c4e0', 1.3);
    let n = f.selected.length;
    for (let i = 0; i < n; i++) {
      let r = f.selected[i],
        e = tween(t - i * 0.1 - 0.18, 0.5, bounce);
      pose(225 + (i + 0.5 - n / 2) * 129, 529 + 11 * (1 - e), 0.78 + 0.22 * e);
      box(-61, -53, 122, 106, 16, pal(r.id)[1]);
      badge(r.id, 0, -25, 38);
      txt(displayName(r), 0, 8, 16, ink, 112);
      big(moneyShort(r.delta), 0, 32, 25, ink, 108);
      back();
    }
  }
  function overview(f, ch, t) {
    let { a } = f;
    blueNight(t);
    top(a, t, true);
    ledgerCover(a, t, false);
    const v = treasury(f),
      special =
        v.length === 3 && v[0].weight >= 36 && v[0].weight <= 58 && min(v[1].weight, v[2].weight) > 16;
    let focus = ch.beats.hook ? tween(t - ch.beats.hook + 0.25, 0.52) : 0;
    const many = a.n >= 10 && a.n <= 100 && focus > 0 && f.selected.length >= 1;
    if (!many || focus < 1) {
      pose(0, -19 * (many ? focus : 0));
      opacity(many ? 1 - focus : 1);
      let label = a.rows.some((r) => r.id === 'CASH')
        ? count(a.rows.length, 'holding')
        : count(a.n, 'stock');
      small('STARTING MIX   /   ' + label.toUpperCase(), 225, 298, 14.5, '#dcddfe');
      if (special) treemap(f, t, focus);
      else allocationList(f, t, v);
      back();
    }
    if (many) {
      pose(0, 19 * (1 - focus));
      opacity(focus);
      breadth(f, t - ch.beats.hook + 0.3);
      back();
    }
  }
  function total(f, ch, t) {
    const { a, lines } = f;
    blueNight(t);
    top(a, t, true);
    ledgerCover(a, t, true);
    const h = lines.length < 4 ? 75 : 64;
    const n = tween(t - ch.beats.net + 0.17, 0.42);
    small('HOLDING', 34, 292, 13.5, '#cbcbef', 'left');
    small('GAIN / LOSS', 415, 292, 13.5, '#cbcbef', 'right');
    const rounded = sumOf(lines, (r) => Number(r.delta.toFixed(2)));
    if (abs(a.delta - rounded) >= 0.005) txt('Figures rounded', 225, 292, 12.5, '#c0c2d6', 122);
    for (let [i, r] of lines.entries()) {
      let e = tween(t - i * 0.102, 0.52),
        y = 317 + i * (h + 7),
        isOther = !f.selected.includes(r);
      pose(24 * (1 - e), y);
      opacity(0.7 + 0.3 * e);
      box(
        23,
        0,
        404,
        h,
        17,
        isOther && n < 0.7 ? '#ffffff21' : '#ffffff13',
        isOther && n < 0.7 ? '#ffffff52' : '#ffffff21',
        1,
      );
      badge(r.id, 60, h / 2, 43);
      txt(displayName(r), 97, h * 0.48, 21.5, white, 162, 'left', 'DM', 740);
      amt(r.delta, 409, h * 0.48, 27, movement(r.delta), 139, 'right', true);
      back();
    }
    if (n > 0) {
      pose(0, 6 * (1 - n));
      opacity(n);
      line(53, 264, 397, 264, '#ffffff24', 1.7);
      back();
    }
  }

  function at(f, t) {
    return f.chapters.find((q) => q.stop > t) || f.chapters.at(-1);
  }
  function scene(f, ch, t) {
    if (ch.id === 'OPEN') overview(f, ch, t);
    else if (ch.id === 'END') total(f, ch, t);
    else company(f, ch, t);
  }
  function progress(f, t, light) {
    const margin = 25,
      gap = 5,
      n = f.chapters.length,
      track = 450 - 2 * margin - gap * (n - 1),
      fraction = light ? '#ffffff4c' : '#12132c38';
    let x = margin;
    for (let [i, ch] of f.chapters.entries()) {
      let w = (ch.duration / f.seconds) * track;
      box(x, 761, w, 4, 2, fraction);
      const portion = w * clamp((t - ch.start) / ch.duration);
      if (portion > 0.1) box(x, 761, portion, 4, min(2, portion / 2), light ? white : ink);
      x += w + gap;
    }
  }
  function begin(ctx) {
    c = ctx;
    c.save();
    c.setTransform(c.canvas.width / 450, 0, 0, c.canvas.height / 800, 0, 0);
    c.lineJoin = 'round';
    c.lineCap = 'round';
  }
  function paint(ctx, f, time, cc = true, showProgress = true) {
    begin(ctx);
    let t = min(f.seconds - 0.00001, max(0, time)),
      ch = at(f, t),
      local = t - ch.start;
    const light = !ch.row,
      cut = tween(local, 0.295, smooth);
    if (ch.index && cut < 1) {
      const previous = f.chapters[ch.index - 1];
      scene(f, previous, previous.duration);
      c.save();
      c.beginPath();
      c.arc(225, 344, 534 * cut, 0, tau);
      c.clip();
      scene(f, ch, local);
      back();
    } else scene(f, ch, local);
    const p =
      ch.pieces.find((q, i) => t < (ch.pieces[i + 1]?.at ?? ch.stop) - 0.054) || ch.pieces.at(-1);
    if (cc && p && local > 0.056) caption(p.actual, light);
    if (showProgress) {
      small('HISTORICAL REPLAY   /   SAMPLE PORTFOLIO', 225, 739, 11.7, light ? '#c4c6e4' : '#3f3d47');
      progress(f, t, light);
    }
    back();
  }
  function montage(f, t) {
    const a = f.a,
      n = f.selected.length;
    blueNight(t);
    top(a, t, true);
    small(
      a.period === 'week' ? 'THE WEEKLY REEL' : 'YOUR ' + a.span.label.toUpperCase() + ' REEL',
      225,
      112,
      16.5,
      butter,
    );
    let head = count(a.rows.length, a.rows.length === a.n ? 'stock' : 'holding');
    big(head + '.', 225, 186, 77, white, 392);
    big(n + ' big moves.', 225, 256, 67, butter, 399);
    const hero = (j) => {
      const r = f.selected[j],
        middle = n === 3 && j === 1,
        angle = j - (n - 1) * 0.5;
      const x = 225 + angle * (n === 2 ? 175 : 127),
        y = 435 + abs(angle) * 39;
      pose(x, y, n === 2 ? 1.06 : middle ? 1.02 : 0.93, angle * (n === 2 ? 0.25 : 0.165));
      const p = pal(r.id);
      box(-78, -123 + 8, 156, 246, 19, '#121124');
      box(-78, -123, 156, 246, 19, p[1], ink, 3.5);
      box(-68, -113, 136, 226, 14, null, '#ffffff75', 2);
      if (r.id === 'AMZN') carton(-1, -37, 0.525, 0, undefined, -0.07);
      else if (r.id === 'CMG') storefront(0, -4, 0.53, true);
      else if (r.id === 'MSFT') windowMark(0, -40, 1.67);
      else if (r.issuer === 'GOOGL') googleG(0, -41, 1.68);
      else badge(r.id, 0, -40, 84);
      small(r.id, 0, 42, 17, ink);
      big(
        moneyShort(r.delta),
        n === 3 ? angle * 12 : 0,
        76,
        n === 3 && angle ? 31 : 35,
        ink,
        n === 3 && angle ? 92 : 122,
      );
      back();
    };
    hero(0);
    hero(n - 1);
    if (n === 3) hero(1);
    sparkle(90, 350, 22, white, 0.15);
    sparkle(396, 554, 14, butter, 0.17);
    const rest = f.other.parts.length;
    txt(
      rest ? count(rest, 'other holding') + ' in your recap' : 'Every holding, accounted for',
      225,
      639,
      21,
      white,
      382,
    );
  }
  function poster(ctx, f, seconds = 1.2) {
    const ch = f.chapters[1];
    if (!ch.row) {
      paint(ctx, f, 1, false, false);
      return;
    }
    begin(ctx);
    const r = ch.row,
      id = ch.id,
      t = seconds;
    if (f.selected.length > 1) {
      montage(f, t);
      back();
      return;
    }
    world(t, pal(id));
    top(f.a, t);
    const heading = {
      AMZN: ['Inside', 'Amazon'],
      WORK: ['Amazon’s', 'job cuts'],
      DEAL: ['Big cloud', 'deal'],
      META: ['Meta’s', 'tax bill'],
      GOOGL: ['Beyond', 'search'],
      MSFT: ['Microsoft’s', 'cloud'],
      SBUX: ['Coffee', 'math'],
      CMG: ['Chipotle’s', 'new stores'],
      XOM: ['Exxon’s', 'earnings'],
      CVX: ['More oil,', 'less profit'],
      NVDA: ['Chips meet', 'cell towers'],
      V: ['More taps', 'for Visa'],
      AAPL: ['Apple’s', 'quarter'],
      PRICE: [r.name, 'in focus'],
    }[id];
    small(
      'YOUR ' + (f.a.period === 'week' ? 'WEEKLY' : f.a.span.label.toUpperCase()) + ' REEL',
      225,
      103,
      15,
    );
    big(heading[0], 225, 162, 76, ink, 389);
    big(heading[1], 225, 232, 79, ink, 392);
    pose(0, 135);
    const mock = { ...ch, beats: { a: 0.1, b: 0.65, move: 0.1 }, row: r };
    if (id === 'AMZN') packageScene(1.5 + sin(t) * 0.16, 0.24, 10);
    else {
      c.save();
      clip(0, 153, 450, 285);
      company(f, mock, 1.8 + (t % 1.8));
      back();
    }
    back();
    pose(225, 634, 1, -0.035);
    envelope(-171, -32, 342, 64, 16, paper, 4);
    badge(r.id, -137, 0, 42);
    txt(r.code + '   /   ' + pct(r.weight) + ' of your mix', 20, 1, 22, ink, 242);
    back();

    back();
  }
  function icon(ctx, id) {
    c = ctx;
    c.save();
    c.lineJoin = 'round';
    c.lineCap = 'round';
    c.setTransform(c.canvas.width / 48, 0, 0, c.canvas.height / 48, 0, 0);
    c.clearRect(0, 0, 48, 48);
    badge(id, 24, 24, 45);
    back();
  }
  return { paint, poster, at, icon, pal, stats };
})();
