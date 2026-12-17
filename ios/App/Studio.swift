import AVFoundation
import SwiftUI

struct Studio: View {
  @EnvironmentObject private var library: Library
  @State private var add = false
  @State private var edition = false
  @State private var voiceOptions = false
  private var style: ReelStyle { library.options.style }
  private var preview: Episode? { Episode.included.first { $0.style.look == style.look } }
  private var active: Int { library.references.filter { $0.enabled && !$0.failed }.count }
  var body: some View {
    VStack(spacing: 0) {
      ScrollView {
        VStack(alignment: .leading, spacing: 19) {
          HStack {
            PageTitle("Studio")
            Button {
              edition = true
            } label: {
              HStack(spacing: 6) {
                Text(library.current.replay ? "Replay" : "Latest close")
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
              }.font(.system(size: 13, weight: .medium)).padding(.horizontal, 12).frame(height: 34)
                .background(Color.panel, in: Capsule())
            }.buttonStyle(SoftPress())
          }
          Button {
            add = true
          } label: {
            HStack(spacing: 12) {
              Image(systemName: "plus").font(.system(size: 19, weight: .medium)).frame(
                width: 42, height: 42
              ).background(Color.mintGreen.opacity(0.12), in: Circle()).foregroundStyle(
                Color.mintGreen)
              VStack(alignment: .leading, spacing: 4) {
                Text("Add a reference").font(.system(size: 17, weight: .semibold))
                Text("Shorts, Reels, TikTok, videos or stills").font(.system(size: 13))
                  .foregroundStyle(Color.labelSoft).lineLimit(2)
              }
              Spacer(minLength: 2)
              Image(systemName: "chevron.right").font(.system(size: 14, weight: .medium))
                .foregroundStyle(Color.hint)
            }.padding(15).tile(18).contentShape(Rectangle())
          }.buttonStyle(SoftPress())
          if !library.references.isEmpty || library.analysing { inbox }
          VStack(alignment: .leading, spacing: 13) {
            HStack {
              Heading("Animation")
              Spacer()
              if let preview {
                Button {
                  Task { await library.play(preview) }
                } label: {
                  HStack(spacing: 6) {
                    Image(systemName: "play.fill").font(.system(size: 10))
                    Text("Play sample").font(.system(size: 14, weight: .medium))
                  }.foregroundStyle(Color.mintGreen).frame(height: 32)
                }
              }
            }
            LazyVGrid(
              columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12
            ) {
              ForEach(SharedLook.allCases, id: \.rawValue) { look in
                let item = Episode.included.first { $0.style.look == look }
                let selected = style.look == look && !library.activeMix
                Button {
                  library.pick(look)
                } label: {
                  VStack(alignment: .leading, spacing: 0) {
                    Cover(item: item).frame(height: 91)
                    HStack(spacing: 4) {
                      Text(look.title).font(.system(size: 15, weight: .semibold))
                        .minimumScaleFactor(0.83).lineLimit(1)
                      Spacer(minLength: 0)
                      Image(systemName: selected ? "checkmark.circle.fill" : "circle").font(
                        .system(size: 17)
                      ).foregroundStyle(selected ? Color.mintGreen : Color.hint)
                    }.padding(.horizontal, 11).frame(height: 41)
                  }.background(Color.panel).clipShape(.rect(cornerRadius: 17, style: .continuous))
                    .overlay {
                      RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(
                        selected ? Color.mintGreen : Color.line, lineWidth: selected ? 1.7 : 0.8)
                    }
                }.buttonStyle(SoftPress()).accessibilityAddTraits(selected ? .isSelected : [])
              }
            }
          }
          Button {
            voiceOptions = true
          } label: {
            HStack {
              Image(systemName: "waveform").foregroundStyle(Color.mintGreen).frame(width: 24)
              VStack(alignment: .leading, spacing: 4) {
                Text("Voice & length").font(.system(size: 16, weight: .semibold))
                Text(
                  library.options.voice.capitalized + "  ·  "
                    + (library.options.length == "quick" ? "Quick" : "Full") + "  ·  "
                    + (library.options.music ? "Music on" : "Voice only")
                ).font(.system(size: 13)).foregroundStyle(Color.labelSoft)
              }
              Spacer()
              Image(systemName: "chevron.right").font(.system(size: 14, weight: .medium))
                .foregroundStyle(Color.hint)
            }.padding(15).tile(16)
          }.buttonStyle(SoftPress())
          if let error = library.generationError {
            SmallNote(error)
          } else if !library.connected {
            SmallNote(Companion.offline)
          }
        }.padding(.horizontal, 20).padding(.top, 17).padding(.bottom, 17)
      }.scrollIndicators(.hidden)
      if !library.running {
        Button {
          library.generate()
        } label: {
          HStack(spacing: 8) {
            Image(systemName: "play.rectangle.fill")
            Text("Create reel")
            Text("·")
            Text(dateLabel(library.current.asOf, year: false))
          }
        }.buttonStyle(ActionStyle()).padding(.horizontal, 20).padding(.vertical, 10)
      }
    }.task { await library.drain() }
      .sheet(isPresented: $add) { AddReference().castleSheet() }
      .sheet(item: $library.inspected) { ref in AddReference(existing: ref).castleSheet() }
      .sheet(isPresented: $edition) { EditionSheet().castleSheet() }
      .sheet(isPresented: $voiceOptions) { VoiceSheet().castleSheet() }
  }
  var inbox: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Heading("References")
        Spacer()
        if active > 0 {
          Button {
            library.mix()
          } label: {
            HStack(spacing: 5) {
              if library.activeMix { Image(systemName: "checkmark").font(.caption.bold()) }
              Text(library.activeMix ? "Mix on" : "Use mix").font(.subheadline.weight(.medium))
            }.foregroundStyle(Color.mintGreen).frame(height: 32)
          }
        }
      }
      if library.analysing {
        HStack {
          ProgressView()
          Text("Analyzing YouTube style…").font(.footnote)
        }
      }
      VStack(spacing: 0) {
        ForEach(library.references) { item in
          HStack(spacing: 10) {
            Button {
              library.inspected = item
            } label: {
              HStack(spacing: 11) {
                if item.failed {
                  Image(systemName: "bookmark").frame(width: 39, height: 42).background(
                    Color.raised, in: .rect(cornerRadius: 10))
                } else {
                  Cover(item: Episode.included.first { $0.style.look == item.style.look }).frame(
                    width: 39, height: 42
                  ).clipShape(.rect(cornerRadius: 10))
                }
                VStack(alignment: .leading, spacing: 4) {
                  Text(item.name).font(.system(size: 15, weight: .medium)).lineLimit(1)
                  Text(item.provider + " · " + (item.failed ? "Choose a look" : item.style.name))
                    .font(.footnote).foregroundStyle(item.failed ? Color.orange : Color.hint)
                    .lineLimit(1)
                }
                Spacer(minLength: 1)
              }.contentShape(Rectangle())
            }.buttonStyle(SoftPress())
            if !item.failed {
              Button {
                library.toggle(item.id)
              } label: {
                Image(systemName: item.enabled ? "checkmark.circle.fill" : "circle").font(
                  .system(size: 22)
                ).foregroundStyle(item.enabled ? Color.mintGreen : Color.hint).frame(
                  width: 39, height: 43)
              }.accessibilityLabel((item.enabled ? "Exclude " : "Include ") + item.name)
            } else {
              Button {
                library.inspected = item
              } label: {
                Image(systemName: "chevron.right").frame(width: 39, height: 43).foregroundStyle(
                  Color.hint)
              }
            }
          }.padding(.vertical, 10)
          if item.id != library.references.last?.id { Hairline() }
        }
      }.padding(.leading, 13).padding(.trailing, 7).tile(17)
      if library.activeMix {
        HStack {
          ForEach(Array(style.palette.enumerated()), id: \.offset) { _, rgb in
            Circle().fill(Color(hex: rgb)).frame(width: 13, height: 13).overlay(
              Circle().stroke(Color.line))
          }
          Text(
            style.name + " · " + style.motion.capitalized + " · "
              + String(format: "%.2f×", style.pace)
          ).font(.footnote.weight(.medium))
        }
        SmallNote(
          "The most recent five selected references shape motion, palette and pacing. Choose a preset below to leave the mix."
        )
      }
    }
  }
}

@MainActor
private final class VoicePreview: NSObject, ObservableObject, AVAudioPlayerDelegate {
  @Published private(set) var playing = false
  @Published private(set) var error: String?
  private var player: AVAudioPlayer?

  func toggle(_ name: String) {
    if playing {
      stop()
      return
    }
    error = nil
    guard
      let url = Bundle.main.url(
        forResource: name, withExtension: "m4a", subdirectory: "VoiceSamples")
    else {
      error = "This preview is missing. You can still make a reel."
      return
    }
    do {
      let sound = try AVAudioPlayer(contentsOf: url)
      player = sound
      sound.delegate = self
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(.playback, mode: .spokenAudio)
      try session.setActive(true)
      guard sound.play() else { throw URLError(.cannotDecodeContentData) }
      playing = true
    } catch {
      stop()
      self.error = "Couldn’t play the sample. Check your audio output and try again."
    }
  }

  func stop() {
    guard let player else { return }
    player.delegate = nil
    player.stop()
    self.player = nil
    playing = false
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
  }

  nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    let finished = ObjectIdentifier(player)
    Task { @MainActor [weak self] in
      guard let self, let current = self.player, ObjectIdentifier(current) == finished else {
        return
      }
      self.stop()
      if !flag { self.error = "Couldn’t finish the preview. Try again." }
    }
  }
}

struct VoiceSheet: View {
  @Environment(\.scenePhase) private var phase
  @StateObject private var preview = VoicePreview()
  @EnvironmentObject private var library: Library
  @Environment(\.dismiss) private var dismiss
  var body: some View {
    VStack(spacing: 0) {
      SheetTop("Voice & length")
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          Heading("Narrator")
          Picker("Narrator", selection: $library.options.voice) {
            Text("Heart").tag("heart")
            Text("Michael").tag("michael")
          }.pickerStyle(.segmented)
          Button {
            preview.toggle(library.options.voice)
          } label: {
            HStack(spacing: 12) {
              Image(systemName: preview.playing ? "stop.fill" : "play.fill")
                .font(.system(size: 13, weight: .bold))
                .frame(width: 34, height: 34)
                .background(Color.mintGreen.opacity(0.14), in: Circle())
                .foregroundStyle(Color.mintGreen)
              VStack(alignment: .leading, spacing: 3) {
                Text(
                  preview.playing
                    ? "Stop preview" : "Listen to " + library.options.voice.capitalized
                )
                .font(.system(size: 15, weight: .semibold))
                Text(
                  library.options.voice == "heart"
                    ? "Bright and conversational" : "Measured and clear"
                )
                .font(.footnote).foregroundStyle(Color.labelSoft)
              }
              Spacer()
              Image(systemName: "waveform").symbolEffect(
                .variableColor.iterative, isActive: preview.playing
              )
              .foregroundStyle(preview.playing ? Color.mintGreen : Color.hint)
            }.frame(minHeight: 44).contentShape(Rectangle())
          }.buttonStyle(SoftPress())
          if let error = preview.error { SmallNote(error) }
          Toggle("Background music", isOn: $library.options.music).font(.headline).tint(
            Color.mintGreen
          )
          .padding(16).tile(16)
          Heading("Story length")
          Picker("Story length", selection: $library.options.length) {
            Text("Quick").tag("quick")
            Text("Full").tag("full")
          }.pickerStyle(.segmented)
          SmallNote(
            library.options.length == "quick"
              ? "The lead story and your balance. Usually 15–30 seconds."
              : "The lead, another mover and the remaining holdings. Usually 25–45 seconds.")
          Button("Done") { dismiss() }.buttonStyle(ActionStyle()).padding(.top, 8)
        }.padding(.horizontal, 20).padding(.vertical, 15)
      }
    }.presentationDetents([.fraction(0.78), .large])
      .onDisappear { preview.stop() }
      .onChange(of: library.options.voice) { _, _ in preview.stop() }
      .onChange(of: phase) { _, value in if value != .active { preview.stop() } }
      .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification))
    {
      if $0.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
        == AVAudioSession.InterruptionType.began.rawValue
      {
        preview.stop()
      }
    }
      .onChange(of: library.options) { _, _ in library.saveOptions() }
  }
}
