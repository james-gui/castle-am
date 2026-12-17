import AVFoundation
import ImageIO

// Walk both streams to EOF. A valid MP4 header alone can hide a truncated film.
private func decode(_ asset: AVAsset, track: AVAssetTrack, settings: [String: Any],
                    consume: (CMSampleBuffer) throws -> Void) throws {
    let reader = try AVAssetReader(asset: asset)
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
    output.alwaysCopiesSampleData = false
    reader.add(output)
    try check(reader.startReading(), "Cannot start decoder")
    while let sample = output.copyNextSampleBuffer() {
        try consume(sample)
    }
    if let error = reader.error { throw error }
    try check(reader.status == .completed, "Media ended unexpectedly")
}

func checkMedia(_ reel: Episode) async throws {
    let movie = try await Companion.download(reel, video: true)
    let poster = try await Companion.download(reel, video: false)
    let asset = AVURLAsset(url: movie, options: [
        AVURLAssetReferenceRestrictionsKey: AVAssetReferenceRestrictions.forbidAll.rawValue
    ])
    let videos = try await asset.loadTracks(withMediaType: .video)
    let sounds = try await asset.loadTracks(withMediaType: .audio)
    try check(videos.count == 1 && sounds.count == 1, "\(reel.id) missing audio or video")
    let video = videos[0], sound = sounds[0]
    let size = try await video.load(.naturalSize)
    let fps = try await video.load(.nominalFrameRate)
    let duration = try await asset.load(.duration).seconds
    try check(size.width >= 360 && size.width * 16 == size.height * 9, "\(reel.id) vertical frame")
    try check(fps >= 12 && abs(duration - reel.duration) < 1 / Double(fps) + 0.001, "\(reel.id) duration")
    let picture = try await video.load(.formatDescriptions).first
    let audio = try await sound.load(.formatDescriptions).first
    try check(picture?.mediaSubType.rawValue == kCMVideoCodecType_H264 &&
              audio?.mediaSubType.rawValue == kAudioFormatMPEG4AAC, "\(reel.id) H.264/AAC")
    let stream = audio?.audioStreamBasicDescription
    try check(stream?.mSampleRate == 48000 && stream?.mChannelsPerFrame == 2, "\(reel.id) 48 kHz stereo")
    guard let source = CGImageSourceCreateWithURL(poster as CFURL, nil),
          CGImageSourceGetType(source) as String? == "public.jpeg",
          let cover = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary),
          CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete
    else { throw CheckError(description: "Unreadable cover for \(reel.id)") }
    try check(CGSize(width: cover.width, height: cover.height) == size, "\(reel.id) poster dimensions")

    var frames = 0
    let pixels = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange]
    try decode(asset, track: video, settings: pixels) { sample in
        try check(sample.imageBuffer != nil, "\(reel.id) missing frame \(frames)")
        frames += 1
    }
    try check(frames == Int(ceil(reel.duration * Double(fps))), "\(reel.id) incomplete video")
    var samples = 0, peak = 0, separation = 0
    let pcm: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16,
                              AVLinearPCMIsFloatKey: false, AVLinearPCMIsNonInterleaved: false]
    try decode(asset, track: sound, settings: pcm) { sample in
        guard let data = sample.dataBuffer else { throw CheckError(description: "\(reel.id) missing PCM") }
        var values = [Int16](repeating: 0, count: sample.numSamples * 2)
        let status = values.withUnsafeMutableBytes {
            CMBlockBufferCopyDataBytes(data, atOffset: 0, dataLength: $0.count, destination: $0.baseAddress!)
        }
        try check(status == noErr, "\(reel.id) PCM decode")
        for i in stride(from: 0, to: values.count, by: 2) {
            let left = Int(values[i]), right = Int(values[i+1])
            peak = max(peak, abs(left), abs(right))
            separation = max(separation, abs(left - right))
        }
        samples += sample.numSamples
    }
    // The dry narration is dual mono. Only the score adds panned instruments.
    try check(abs(Double(samples) / 48000 - reel.duration) < 0.05, "\(reel.id) incomplete narration")
    try check(peak > 1000 && peak < 32767 && (separation > 100) == reel.music,
              "\(reel.id) silent, clipped or inconsistent with the music switch")
    print("\(reel.id) · \(frames) frames · \(Int(size.width))×\(Int(size.height)) · \(reel.watchTime) · \(reel.voice)")
}
