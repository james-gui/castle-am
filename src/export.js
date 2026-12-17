let activeJob = null,
  lastVideo = null;
function releaseFile() {
  if (lastVideo) URL.revokeObjectURL(lastVideo.url);
  lastVideo = null;
  if (activeJob) activeJob.canceled = true;
}
function videoDialog() {
  releaseFile();
  dialog(
    'Save a video',
    '<div class="saveReview"><canvas data-poster width="360" height="640"></canvas><div><h3>' +
      film.a.span.date +
      ' · ' +
      clock(Math.ceil(film.seconds)) +
      '</h3><p>' +
      count(film.a.rows.length, 'holding') +
      ' · ' +
      count(film.selected.length, 'story', 'stories') +
      '</p><small>720 × 1280 · MP4 · Narrated with captions</small></div></div><p>This video contains positions, amounts and company names. Keep it private. The file is created here on your device.</p><div id="exportbody">' +
      btn('encode', ic('Film', 18) + 'Create MP4', 'solid') +
      '</div>',
    'videoSave',
  );
}
async function encodeReel() {
  if (activeJob && !activeJob.canceled) return;
  const job = (activeJob = { canceled: false }),
    dest = $('#exportbody'),
    s = film;
  const out = new Codec.Output({
    format: new Codec.Mp4OutputFormat({ fastStart: 'in-memory' }),
    target: new Codec.BufferTarget(),
  });
  const size = 720,
    canvas = document.createElement('canvas');
  canvas.width = size;
  canvas.height = (size * 16) / 9;
  const ctx = canvas.getContext('2d', { alpha: false, willReadFrequently: true });
  const d = s.seconds,
    frames = Math.ceil(d * 30);
  dest.innerHTML =
    '<div class="progress"><span id="progress">Preparing…</span><progress value="0" max="' +
    frames +
    '"></progress>' +
    btn('dismiss', 'Cancel', 'under') +
    '</div>';

  try {
    const settings = { codec: 'avc', bitrate: 4200000 },
      audioSettings = { codec: 'aac', bitrate: 112000 };
    if (
      !(await Codec.canEncodeAudio('aac', {
        numberOfChannels: 1,
        sampleRate: 48000,
        bitrate: 112000,
      })) ||
      !(await Codec.canEncodeVideo('avc', { width: size, height: canvas.height, bitrate: 4200000 }))
    )
      throw Error('Video or audio encoding unavailable');
    const video = new Codec.CanvasSource(canvas, settings),
      track = new Codec.AudioBufferSource(audioSettings);
    out.addVideoTrack(video, { frameRate: 30 });
    out.addAudioTrack(track);
    const trimmed = await Mix.buffer(s, music);
    if (job.canceled) return;
    await out.start();
    const addVideo = async () => {
      for (let i = 0; i < frames; i++) {
        if (job.canceled) break;
        Film.paint(ctx, s, i / 30, true);
        await video.add(i / 30, 1 / 30);
        if (i % 6 === 0) {
          dest.querySelector('progress').value = i;
          dest.querySelector('#progress').textContent =
            'Creating · ' + Math.floor((i / frames) * 100) + '%';
          await new Promise((r) => setTimeout(r, 0));
        }
      }
      video.close();
    };
    await Promise.all([addVideo(), track.add(trimmed).then(() => track.close())]);
    if (job.canceled) {
      await out.cancel();
      return;
    }
    await out.finalize();
    if (job.canceled) return;
    const file = new File([out.target.buffer], 'Castle AM - ' + s.a.span.date + ' 2025' + '.mp4', {
      type: 'video/mp4',
    });
    lastVideo = { file, url: URL.createObjectURL(file) };
    const share = navigator.canShare?.({ files: [file] });
    dest.innerHTML =
      '<div class="outrow"><a class="solid" href="' +
      lastVideo.url +
      '" download="' +
      file.name +
      '">' +
      ic('Download', 17) +
      'Download · ' +
      (file.size / 1e6).toFixed(1) +
      ' MB</a>' +
      (share ? btn('share', ic('Share', 17) + 'Share…', 'soft') : '') +
      '</div><small>Your file is ready. Nothing has been sent.</small>';
  } catch (e) {
    if (!job.canceled) {
      console.error(e);
      dest.innerHTML =
        '<p>This browser could not encode H.264 and AAC. Try desktop Chrome or the offline video exporter in the source kit.</p>' +
        btn('encode', 'Try again', 'soft');
    }
    try {
      await out.cancel();
    } catch {}
  } finally {
    if (activeJob === job) activeJob = null;
  }
}
async function shareFile() {
  if (!lastVideo || !navigator.share) return;
  try {
    await navigator.share({ files: [lastVideo.file] });
  } catch (e) {
    if (e.name !== 'AbortError')
      $('#exportbody small').textContent = 'Use Download to save the clip and attach it manually.';
  }
}
