import AVFoundation
import Combine
import Foundation

private struct Failure: Error, CustomStringConvertible {
  let description: String
  init(_ description: String) { self.description = description }
}

@main @MainActor
private struct PlaybackTests {
  static func main() async {
    DispatchQueue.global().asyncAfter(deadline: .now() + 60) {
      FileHandle.standardError.write(Data("Playback test timed out.\n".utf8))
      exit(1)
    }
    do {
      guard let episode = Episode.included.first(where: { $0.id == "morning" }),
        episode.bundledFolder != nil, episode.duration > 15
      else { throw Failure("Missing bundled morning episode.") }
      try await Probe().run(episode)
    } catch {
      FileHandle.standardError.write(Data("Playback test failed. \(error)\n".utf8))
      exit(1)
    }
  }
}

@MainActor
private final class Probe {
  private let movie = Projection()
  private let center = NotificationCenter.default
  private let session = AVAudioSession.sharedInstance()
  private var position: Double { movie.player.currentTime().seconds }
  private var paused: Bool {
    !movie.playing && !movie.intended && !movie.preparing
      && movie.player.timeControlStatus == .paused
  }

  private func check(_ ok: Bool, _ message: String) throws {
    guard ok && !movie.failed && movie.muted && movie.player.isMuted else {
      let status = movie.player.timeControlStatus.rawValue
      throw Failure(
        "\(message) (media=\(position), displayed=\(movie.time), playing=\(movie.playing), "
          + "intended=\(movie.intended), preparing=\(movie.preparing), done=\(movie.done), "
          + "failed=\(movie.failed), muted=\(movie.player.isMuted), AVPlayer state=\(status))")
    }
  }

  private func wait(_ message: String, _ condition: () -> Bool) async throws {
    let deadline = ContinuousClock.now + .seconds(10)
    while !condition() {
      try check(ContinuousClock.now < deadline, message)
      try await Task.sleep(for: .milliseconds(20))
    }
    try check(true, message)
  }

  private func assertPaused(_ reason: String) async throws {
    try await wait("Did not pause after \(reason).") { paused }
    let start = position
    try await Task.sleep(for: .milliseconds(250))
    try check(
      paused && abs(position - start) < 0.04 && !movie.done,
      "Resumed without a tap after \(reason).")
  }

  private func resume(_ reason: String) async throws {
    let start = position
    movie.toggle()
    try await wait("One tap did not resume after \(reason).") {
      movie.playing && movie.intended && !movie.preparing
        && movie.player.timeControlStatus == .playing
        && position > start + 0.20 && movie.time > start + 0.12
    }
    try check(position < start + 2, "Unexpected playback jump after \(reason).")
    print("Passed \(reason) and one-tap resume.")
  }

  private func routeChange(_ reason: AVAudioSession.RouteChangeReason) {
    center.post(
      name: AVAudioSession.routeChangeNotification, object: session,
      userInfo: [
        AVAudioSessionRouteChangeReasonKey: NSNumber(value: reason.rawValue),
        AVAudioSessionRouteChangePreviousRouteKey: session.currentRoute,
      ])
  }

  func run(_ episode: Episode) async throws {
    movie.muted = true
    movie.player.volume = 0
    defer { movie.stop() }
    let checkpoint = 7.25
    movie.load(episode, at: checkpoint, autoplay: false)
    try await assertPaused("loading a saved checkpoint")
    try check(
      abs(position - checkpoint) < 0.08 && abs(movie.time - checkpoint) < 0.08,
      "AVPlayer or the progress display missed the saved checkpoint.")
    guard let first = movie.player.currentItem else {
      throw Failure("Missing initial AVPlayerItem.")
    }
    let frames = AVPlayerItemVideoOutput(pixelBufferAttributes: nil)
    first.add(frames)
    try await resume("loading a saved checkpoint")
    try await wait("AVPlayer did not decode video from the bundled reel.") {
      frames.hasNewPixelBuffer(forItemTime: movie.player.currentTime())
    }
    first.remove(frames)
    print("Passed real video decoding.")

    routeChange(.newDeviceAvailable)
    let before = position
    try await wait("Connecting an output incorrectly paused playback.") {
      movie.playing && movie.intended && position > before + 0.16
    }
    routeChange(.oldDeviceUnavailable)
    try await assertPaused("losing an audio output")
    try await resume("losing an audio output")

    // A pause outside Projection must update both the control and its playback intent.
    movie.player.pause()
    try await assertPaused("an external AVPlayer pause")
    try await resume("an external AVPlayer pause")

    center.post(
      name: AVAudioSession.interruptionNotification, object: session,
      userInfo: [
        AVAudioSessionInterruptionTypeKey: NSNumber(
          value: AVAudioSession.InterruptionType.began.rawValue)
      ])
    try await assertPaused("an audio interruption")
    center.post(
      name: AVAudioSession.interruptionNotification, object: session,
      userInfo: [
        AVAudioSessionInterruptionTypeKey: NSNumber(
          value: AVAudioSession.InterruptionType.ended.rawValue),
        AVAudioSessionInterruptionOptionKey: NSNumber(
          value: AVAudioSession.InterruptionOptions.shouldResume.rawValue),
      ])
    try await assertPaused("ending the interruption")
    try await resume("an audio interruption")

    // The scrubber remembers an earlier play intent. Route loss must revoke that too.
    movie.drag(0.45)
    routeChange(.oldDeviceUnavailable)
    try await Task.sleep(for: .milliseconds(150))
    movie.release()
    try await assertPaused("disconnecting while scrubbing")
    try check(abs(position - episode.duration * 0.45) < 0.08, "The scrub target was lost.")
    try await resume("disconnecting while scrubbing")

    let saved = movie.time
    movie.stop()
    movie.load(episode, at: saved)
    try check(
      movie.intended && movie.time == saved,
      "The new player lost the checkpoint or autoplay intent.")
    try await wait("A new AVPlayerItem did not continue from the saved checkpoint.") {
      movie.playing && movie.player.timeControlStatus == .playing
        && position > saved + 0.20 && movie.time > saved + 0.12
    }
    try check(position < saved + 2, "Resuming a checkpoint skipped ahead.")
    guard let item = movie.player.currentItem, item !== first else {
      throw Failure("The previous AVPlayerItem survived a reload.")
    }
    print("Passed autoplay from the saved checkpoint after a reload.")

    var ended = false
    let end = center.publisher(for: .AVPlayerItemDidPlayToEndTime, object: item)
      .receive(on: DispatchQueue.main).sink { _ in ended = true }
    defer { end.cancel() }
    movie.seek(episode.duration - 1.2, resume: true)
    try await wait("The final segment did not play.") {
      movie.playing && !movie.done && position > episode.duration - 1.15
    }
    try await wait("The reel did not finish naturally.") { ended && paused && movie.done }
    try check(
      movie.progress == 1 && movie.time == episode.duration, "The finished timeline is incorrect.")
    movie.toggle()
    try await wait("One tap did not replay from the beginning.") {
      !movie.done && movie.playing && movie.intended && position > 0.15 && position < 2
        && movie.time < 2
    }
    movie.stop()
    try check(
      movie.player.currentItem == nil && !movie.playing && !movie.intended,
      "Stop kept the reel active.")
    print("Passed natural completion, one-tap replay and cleanup.")
  }
}
