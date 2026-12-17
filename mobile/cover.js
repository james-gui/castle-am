// Inserted inside the illustrator closure by the mobile build.
function cover(ctx, f, style, t) {
  c = ctx;
  c.save();
  c.setTransform(c.canvas.width / 400, 0, 0, c.canvas.height / 272, 0, 0);
  c.lineJoin = c.lineCap = 'round';
  const r = f.selected[0],
    id = r.id;
  const cool = style.key !== 'base',
    bg = style.world || pal(id);
  box(0, 0, 400, 272, 0, ramp(0, 272, bg[0], bg[1], bg[0]));
  pose(200, 145, 1, t * 0.025);
  for (let i = 0; i < 24; i++) {
    c.rotate(tau / 24);
    poly(
      [
        [0, 0],
        [-15, 290],
        [15, 290],
      ],
      '#ffffff40',
    );
  }
  back();
  for (let i = 0; i < 65; i++) dot(rand(i + 13) * 400, rand(i - 9) * 272, 1.2, ink + '20');
  for (let [i, x, y] of [
    [0, 48, 111],
    [1, 326, 72],
    [2, 342, 194],
    [3, 132, 64],
    [4, 58, 213],
  ]) {
    sparkle(x, y, 10 + sin(t * 2 + i) * 3, i % 2 ? ink : white, 0.17 * t);
  }
  function cloud(x, y, k) {
    pose(x, y, k);
    path('M-39 20a19 19 0 1 1 3-38a30 30 0 0 1 58-4a23 23 0 1 1 13 42Z', white, ink, 3.8);
    back();
  }
  const bob = sin(t * 1.7) * 4;
  oval(200, 237, 108, 10, '#18192b27');
  if (id === 'AMZN') {
    cloud(99 + cos(t) * 6, 161 - bob, 0.82);
    cloud(295 + cos(t) * 4, 121 + bob, 0.93);
    carton(196, 137 + bob, 1.01, 0, undefined, -0.22 + 0.03 * cos(t));
  } else {
    pose(200, 141 + bob, 1, -0.16);
    badge(id, 0, 0, 164);
    back();
  }
  pose(301, 201 - bob, 1, -0.12);
  envelope(-60, -22, 120, 44, 22, r.delta >= 0 ? mint : salmon, 4);
  big(moneyShort(r.delta), 0, 1, 25, ink, 99);
  back();
  pose(86, 68 + bob, 1, -0.16);
  envelope(-41, -17, 82, 34, 10, paper, 3);
  small(id, 0, 1, 17, ink);
  back();
  back();
}
function punch(p, t, style) {
  const words = p.actual.split(' '),
    cnt = Math.ceil(words.length / 4);
  const index = min(cnt - 1, floor(clamp((t - p.at) / p.length) * cnt));
  const line = words
    .slice(round((index * words.length) / cnt), round(((index + 1) * words.length) / cnt))
    .join(' ');
  pose(225, 675, 1, index % 2 ? 0.026 : -0.026);
  envelope(-201, -35, 402, 70, 13, style.color, 6);
  big(line.toUpperCase(), 0, 2, 32, ink, 366);
  back();
}
