'use strict';
// Assemble the same recorded clips on the same sample grid for preview,
// downloaded MP4 and the optional command-line offline renderer.
const Mix = (() => {
  const sr = 48000;
  let memo,
    decoder,
    cache = new Map();
  const samples = (s) => Math.round(s * sr);
  function loadTake(id) {
    if (cache.has(id)) return cache.get(id);
    if (!decoder) decoder = new OfflineAudioContext(1, 1, sr);
    const take = BANK[id],
      raw = atob(take.data),
      bytes = new Uint8Array(raw.length);
    for (let i = 0; i < bytes.length; i++) bytes[i] = raw.charCodeAt(i);
    const promise = decoder.decodeAudioData(bytes.buffer).then((decoded) => {
      const from = samples(take.offset);
      return decoded.getChannelData(0).slice(from, from + samples(take.length));
    });
    cache.set(id, promise);
    if (cache.size > 42)
      for (let k of cache.keys())
        if (!k.startsWith('~')) {
          cache.delete(k);
          break;
        }
    return promise;
  }
  async function render(f, music) {
    const tracks = [];
    const push = (key, t, gain) => tracks.push({ sound: loadTake(key), time: samples(t), gain });
    if (music) push('~bed', 0, 0.83);
    for (let cue of f.cues) for (let clip of cue.clips) push(clip.key, cue.at + clip.dt, 1);
    for (let c of f.chapters) {
      if (!music) continue;
      if (c.id === 'OPEN') push('~lift', 0.02, 0.8);
      else if (c.id === 'END') push('~finish', c.start + c.beats.net - 0.15, 0.8);
      else {
        push('~tap', c.start, 0.76);
        push(c.id === 'AMZN' ? '~lift' : '~tick', c.start + c.beats.a - 0.14, 0.79);
        if (c.beats.b) push(c.id === 'META' ? '~stamp' : '~tap', c.start + c.beats.b, 0.76);
      }
    }
    let out = decoder.createBuffer(1, Math.ceil(f.seconds * sr), sr),
      data = out.getChannelData(0);
    for (let tr of tracks) {
      let src = await tr.sound;
      for (let j = Math.max(0, -tr.time); j < Math.min(src.length, data.length - tr.time); j++) {
        data[j + tr.time] += src[j] * tr.gain;
      }
    }
    for (let i = 0; i < data.length; i++) {
      data[i] =
        Math.tanh(data[i] * 1.12) * 0.934 * Math.min(1, i / 560, (data.length - i) / (sr * 0.65));
    }
    return out;
  }
  function buffer(f, music = true) {
    if (!memo || memo.f !== f || memo.music !== music) memo = { f, music, result: render(f, music) };
    return memo.result;
  }
  function wav(buf) {
    let data = buf.getChannelData(0),
      bytes = new Uint8Array(44 + 2 * data.length),
      dv = new DataView(bytes.buffer);
    const label = (at, v) => {
      for (let i = 0; i < v.length; i++) bytes[at + i] = v.charCodeAt(i);
    };
    const u16 = (at, v) => dv.setUint16(at, v, true),
      u32 = (at, v) => dv.setUint32(at, v, true);
    label(0, 'RIFF');
    u32(4, bytes.length - 8);
    label(8, 'WAVEfmt ');
    u32(16, 16);
    u16(20, 1);
    u16(22, 1);
    u32(24, sr);
    u32(28, sr * 2);
    u16(32, 2);
    u16(34, 16);
    label(36, 'data');
    u32(40, data.length * 2);
    for (let i = 0; i < data.length; i++) dv.setInt16(44 + i * 2, Math.round(data[i] * 32767), true);
    return new Blob([bytes], { type: 'audio/wav' });
  }
  return { buffer, wav };
})();
