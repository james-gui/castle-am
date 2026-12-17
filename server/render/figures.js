// Only the cited replay has the AWS sales and operating-profit breakdown.
export function awsDisclosure(s) {
  return s.id === 'news' && s.symbol === 'AMZN' &&
    s.source?.id === 'disclosure-AMZN-2025-10-30' && /^AWS\s*\//.test(s.label);
}

export function closeLabel(history) {
  return 'LAST ' + history.length + ' CLOSES';
}

// The headline compares the last two closes. Keep the rest of the line neutral
// so a single down day never colors a rising month red (or vice versa).
export function sparkline(c, history, progress, x, y, w, h, {
  line, rise, fall, width = 3, radius = 5, outline,
}) {
  if (!history || history.length < 2) return;
  const last = history.length - 1;
  const low = Math.min(...history), high = Math.max(...history);
  // Give tiny moves breathing room instead of expanding a one-cent dip to
  // the full height of the chart. A flat series stays centered.
  const span = Math.max(high - low, Math.abs(history[0]) * 0.01) || 1;
  const mid = (low + high) / 2;
  const px = i => x + w * i / last;
  const py = i => y + h * (0.5 + (mid - history[i]) / span);
  const end = Math.max(0, Math.min(1, progress)) * last;
  const change = history[last] - history[last - 1];
  const daily = change > 0 ? rise : change < 0 ? fall : line;
  const path = new Path2D();
  let tipX = x, tipY = py(0);
  path.moveTo(tipX, tipY);
  for (let i = 0; i < end; i++) {
    const f = Math.min(1, end - i);
    tipX = px(i + f);
    tipY = py(i) + (py(i + 1) - py(i)) * f;
    path.lineTo(tipX, tipY);
  }
  c.save();
  c.lineJoin = c.lineCap = 'round';
  if (outline) {
    c.strokeStyle = outline;
    c.lineWidth = width + 4;
    c.stroke(path);
  }
  c.strokeStyle = line;
  c.lineWidth = width;
  c.stroke(path);
  const finalInterval = end > last - 1;
  if (finalInterval) {
    const segment = new Path2D();
    segment.moveTo(px(last - 1), py(last - 1));
    segment.lineTo(tipX, tipY);
    c.strokeStyle = daily;
    c.stroke(segment);
  }
  c.fillStyle = finalInterval ? daily : line;
  c.beginPath();
  c.arc(tipX, tipY, radius, 0, Math.PI * 2);
  c.fill();
  c.globalAlpha *= 0.2;
  c.beginPath();
  c.arc(tipX, tipY, radius * 2, 0, Math.PI * 2);
  c.fill();
  c.restore();
}
