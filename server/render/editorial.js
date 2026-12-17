// Floating physical print study.
import { awsDisclosure, closeLabel, sparkline } from './figures.js';

const { sin, cos, PI, min, max, abs } = Math,
  tau = 2 * PI;
const clamp = (n) => max(0, min(1, n)),
  smooth = (n) => 1 - (1 - clamp(n)) ** 3;
export function createLayer(w, h) {
  const canvas = document.createElement('canvas');
  canvas.width = w;
  canvas.height = h;
  const c = canvas.getContext('2d', { alpha: false });
  const pos = (x, y, r = 0, s = 1) => {
    c.save();
    c.translate(x, y);
    c.rotate(r);
    c.scale(s, s);
  };
  const done = () => c.restore();
  function stroke(path, ink, width = 1) {
    c.strokeStyle = ink;
    c.lineWidth = width;
    c.stroke(path);
  }
  function fill(path, col) {
    c.fillStyle = col;
    c.fill(path);
  }
  function arc(x, y, r, start = 0, end = tau) {
    let p = new Path2D();
    p.arc(x, y, r, start, end);
    return p;
  }
  function rect(x, y, width, height, curve = 0) {
    let p = new Path2D();
    p.roundRect(x, y, width, height, curve);
    return p;
  }
  function text(t, y, sz, col, maxW = 390, face = 'Mono', space = 0) {
    c.font = (face === 'DM' ? 850 : 400) + ' ' + sz + 'px ' + face;
    c.textAlign = 'center';
    c.textBaseline = 'middle';
    c.fillStyle = col;
    c.letterSpacing = space + 'px';
    c.fillText(t, 0, y, maxW);
  }
  const logo = {
    NVDA: 'GPU',
    TSLA: 'EV',
    JPM: 'JPM',
    GOOGL: 'G',
    META: '∞',
    AMZN: 'a',
    MSFT: 'MS',
    AAPL: 'A',
  };
  const silver = '#e6e8ee',
    black = '#111517';
  function draw(s, style, t, g) {
    c.setTransform(w / 450, 0, 0, h / 800, 0, 0);
    c.lineJoin = 'round';
    c.lineCap = 'round';
    const accent = style.palette[0],
      backdrop = '#111414',
      u = t / s.duration,
      enter = smooth(t * 1.7);
    const portfolio = s.id === 'intro' || s.id === 'outro';
    const stock = s.id === 'lead' || s.id === 'second';
    const subject = portfolio ? 'PORTFOLIO' : s.id === 'recap' ? 'OTHER HOLDINGS' : s.symbol;
    const detail = s.id === 'recap' ? 'DAILY CHANGE' :
      s.id === 'news' ? (s.source ? 'COMPANY NEWS' : 'POSITION') : 'DAILY CLOSES';
    const bg = c.createRadialGradient(210, 350, 20, 225, 345, 450);
    bg.addColorStop(0, '#2c3436');
    bg.addColorStop(0.65, backdrop);
    bg.addColorStop(1, '#060809');
    c.fillStyle = bg;
    c.fillRect(0, 0, 450, 800);
    pos(225, 370);
    const v =
      style.motion === 'spring'
        ? enter + sin(10 * t) * Math.exp(-t * 4) * 0.2
        : style.motion === 'snap'
          ? smooth(4 * t)
          : enter;
    for (let i = -6; i <= 6; i++) {
      fill(rect(44 * i, -400, 0.75, 800), '#a9a9ad1c');
      for (let j = -4; j <= 4; j++) fill(arc(44 * i, 44 * j, 1.1), '#e0e6de35');
    }
    for (let i = -9; i < 10; i++) fill(rect(-225, 44 * i, 450, 0.75), '#a9a9ad1c');
    for (const side of [-1, 1]) {
      pos(side * 201, 0, (side * Math.PI) / 2);
      text(
        side > 0 ? detail : 'CASTLE   /   ' + subject,
        0,
        9,
        '#f8fafa91',
        260,
        'Mono',
        2,
      );
      done();
    }
    pos(
      s.camera === 'slide' ? 9 * sin(t * 1.25) : 0,
      0,
      s.camera === 'orbit' && s.id === 'news' ? 0.09 * sin(1.4 * t) : 0,
      (0.85 + v * 0.15) * (s.camera === 'pull' ? 1.03 - 0.075 * u : 0.995 + 0.055 * u),
    );
    if (s.id === 'news' && s.stat.includes('%')) {
      const n = clamp((parseFloat(s.stat.replace(/[^0-9.]/g, '')) || 0) / 100);
      const aws = awsDisclosure(s);
      const measure = s.label.split('/').at(-1).trim();
      const gauge = aws ? accent : measure === 'SHARE OF NET LOSS' ? '#ff917d' :
        measure === 'SHARE OF NET GAIN' ? '#82f9c9' : '#bbd7ff';
      for (let i = 0; i < 100; i++) {
        let f = clamp((t - 0.2 - i * 0.004) * 3);
        pos(0, 0, (tau * i) / 100);
        const share = clamp(100 * n * enter - i);
        fill(rect(-3, -147, 6, 27 * f, 2), '#fafafa36');
        if (share > 0) fill(rect(-3, -147, 6, 54 * f * share, 2), gauge);
        done();
      }
      for (let r = 1; r < 33; r++)
        stroke(arc(0, 0, 60 + r * 0.93), r % 3 ? '#fafafa18' : '#fafafa44', 0.6);
      text(s.symbol, -9, 24, silver, 128, 'DM', -0.8);
      text(aws ? 'Q3  /  25' : s.stat, 15, 11, gauge, 108, 'Mono', 1);
      text(aws ? 'AMAZON WEB SERVICES' : measure, 165, 11, silver, 320, 'Mono', 2);
    } else if (s.parts) {
      const maxval = max(...s.parts.map((v) => abs(v.change))) || 1;
      const halfSpan = (s.parts.length - 1) * 23.5;
      for (let [i, row] of s.parts.entries()) {
        const y = i * 47 - halfSpan,
          progress = smooth(t * 2 - 0.14 * i);
        const v = row.change / maxval;
        pos(-133, y);
        text(row.symbol, 0, 15, silver, 62, 'DM');
        done();
        fill(rect(-91, y - 9, 240, 18, 4), '#fcfcff0e');
        if (v) fill(rect(29, y - 9, 120 * v * progress, 18, 4), v < 0 ? '#ff8b75' : '#73edb4');
      }
      fill(rect(28, -halfSpan - 28, 1, 2 * halfSpan + 56), '#e8eeedba');
    } else if (portfolio) {
      pos(0, -41, 0.05 * sin(g), 0.86);
      for (let i = 0; i < 62; i++) {
        const r = i / 61;
        const theta = (t * 0.87 + i * 0.031) * (s.delta >= 0 ? 1 : -1);
        const point = new Path2D();
        for (let j = 0; j <= 160; j++) {
          const rad = (tau * j) / 160;
          let k =
            (87 + sin(rad * 3 + theta) * 13 + sin(4 * rad - g) * 8) * (0.5 + r * 0.94) * (0.5 + 0.5 * v);
          let x = k * cos(rad),
            y = k * sin(rad) + 29 * (r - 0.5);
          if (!j) point.moveTo(x, y);
          else point.lineTo(x, y);
        }
        stroke(point, i % 6 === 0 ? silver + 'b0' : accent + '99', 0.6);
      }
      fill(arc(0, 0, 42), '#151818');
      stroke(arc(0, 0, 42), accent, 1.7);
      text(String(s.stockCount), -5, 41, silver, 70, 'DM');
      text(s.stockCount === 1 ? 'STOCK' : 'STOCKS', 18, 9, accent, 73, 'Mono', 0.75);
      done();
      if (s.history?.length > 1) {
        fill(rect(-174, 69, 348, 112, 13), '#101617e6');
        sparkline(c, s.history, smooth(t * 0.85), -153, 87, 306, 50, {
          line: '#cfdaed', rise: '#82f9c9', fall: '#ff917d',
        });
        text('PORTFOLIO  ·  ' + closeLabel(s.history), 160, 12, silver, 328, 'Mono', 1.2);
      }
    } else {
      for (let i = 0; i < 7; i++) {
        const r = (6 - i) / 6;
        // Keep plotted closes level. A rotated flat price line can look like a gain.
        const tilt = -0.18 + sin(1.8 * t + 0.2) * 0.06;
        pos(25 * r, -6 - 44 * r, stock ? tilt * r : tilt, 0.93 - r * 0.046);
        const y = 10 + 37 * r;
        const g = c.createLinearGradient(-139, 0, 139, 0);
        g.addColorStop(0, i === 6 ? '#dfebe4' : '#333c3b');
        g.addColorStop(0.64, i === 6 ? '#f6f7f4' : '#5e7770');
        g.addColorStop(1, i === 6 ? '#bcc3bd' : accent);
        fill(rect(-134, y - 98, 268, 178, 14), g);
        stroke(rect(-134, y - 98, 268, 178, 14), '#ffffffb8', 0.85);
        if (i === 6) {
          pos(0, y - 10);
          text(s.symbol, -63, 13, black, 249, 'Mono', 0.75);
          text(logo[s.symbol] || '$', -8, 76, black, 212, 'DM', -4);
          if (stock) {
            sparkline(c, s.history, smooth(t * 0.9), -111, 26, 222, 43, {
              line: '#34516b', rise: '#007049', fall: '#b02823',
            });
          } else {
            fill(rect(-109, 36, 218, 1), '#22323760');
            const credit = s.source ? s.source.source.toUpperCase() : 'POSITION VALUE';
            text(credit, 58, 12, black, 220, 'Mono', 1.4);
          }
          done();
        }
        done();
      }
      const caption = stock && s.history?.length > 1 ? closeLabel(s.history) :
        !s.source ? 'PRIOR CLOSE' : s.title === 'Quarterly filing' ? 'QUARTERLY FILING' : 'COMPANY NEWS';
      text(caption, 156, 12, silver, 326, 'Mono', 1.7);
    }
    done();
    done();
    return canvas;
  }
  return { draw };
}
