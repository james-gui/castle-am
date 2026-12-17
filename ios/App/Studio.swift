import AVFoundation
import SwiftUI

/// Creation is a contextual sheet. The portfolio and the feed stay visible behind it.
struct Studio: View {
  @EnvironmentObject private var library: Library
  @Environment(\.dismiss) private var dismiss
  @State private var add = false
  @State private var edition = false
  @State private var voice = false
  @State private var sample: Episode?
  @Environment(\.dynamicTypeSize) private var textSize
  // Keep a short setup within thumb reach. The reel library stays visible above it.
  private var sheetSizes: Set<PresentationDetent> {
    #if CASTLE_PHONE
      return [.large]
    #else
      let count = library.references.count
      guard count < 3, textSize <= .xLarge, library.generationError == nil,
        !library.analysing
      else { return [.large] }
      let content: CGFloat = count == 0 ? 504 : 602 + CGFloat(count - 1) * 63
      let offlineNote: CGFloat = library.connected || library.running ? 0 : 40
      return [.height(content + offlineNote), .large]
    #endif
  }
  private var style: ReelStyle { library.options.style }
  private var active: [Inspiration] { library.references.mixSelection }
  private var profile: String { library.activeMix ? "My mix" : style.name }
  private var playsInlineSample: Bool {
    #if CASTLE_PHONE
      true
    #else
      library.connected
    #endif
  }
  private var preview: Episode? { Episode.included.first { $0.style.look == style.look } }
  var body: some View {
    VStack(spacing: 0) {
      #if CASTLE_PHONE
        SheetTop("Morning style")
      #else
        SheetTop("New reel")
      #endif
      ScrollView {
        VStack(alignment: .leading, spacing: 24) {
          let market = library.current
          Button {
            edition = true
          } label: {
            HStack(spacing: 14) {
              VStack(alignment: .leading, spacing: 5) {
                Text(market.replay ? "Earnings replay" : library.closeLabel).font(
                  .system(size: 18, weight: .semibold)
                ).tracking(-0.3)
                Text(dateLabel(market.asOf) + "  ·  \(market.holdings.count) holdings")
                  .font(.subheadline).foregroundStyle(Color.labelSoft)
              }
              Spacer()
              HStack(spacing: -8) {
                ForEach(market.impact.prefix(3)) { stock in
                  Emblem(symbol: stock.symbol, side: 30).overlay(
                    Circle().strokeBorder(Color.base, lineWidth: 2))
                }
              }
              Image(systemName: "chevron.up.chevron.down").font(
                .system(size: 12, weight: .semibold)
              ).foregroundStyle(Color.hint)
            }.frame(minHeight: 52).contentShape(Rectangle())
          }.buttonStyle(SoftPress())
          VStack(alignment: .leading, spacing: 0) {
            Button {
              voice = true
            } label: {
              preference(
                "waveform", "Voice & length",
                library.options.voice.capitalized + " · "
                  + (library.options.length == "quick" ? "Quick" : "Full"))
            }.buttonStyle(SoftPress())
            Hairline().padding(.leading, 37)
            Menu {
              if !active.isEmpty {
                Button {
                  library.mix()
                } label: {
                  Label("My mix", systemImage: library.activeMix ? "checkmark" : "square.stack")
                }
                Divider()
              }
              ForEach(SharedLook.allCases, id: \.rawValue) { look in
                Button {
                  library.pick(look)
                } label: {
                  Label(
                    look.title,
                    systemImage: (!library.activeMix && look == style.look)
                      ? "checkmark" : look.symbol)
                  Text(look.subtitle)
                }
              }
            } label: {
              preference("circle.lefthalf.filled", "Visual style", profile, menu: true)
            }.tint(.white)
          }.padding(.horizontal, 15).tile(18)
          HStack(spacing: 7) {
            Circle().fill(Color(hex: style.palette.first ?? "#62EEB3")).frame(width: 8, height: 8)
            Text(
              library.activeMix
                ? "Based on \(active.count) " + (active.count == 1 ? "reference" : "references")
                : style.look.subtitle
            )
            .font(.footnote).foregroundStyle(Color.labelSoft)
            Spacer()
            if playsInlineSample, let demo = preview {
              Button {
                sample = demo
              } label: {
                Label("Play sample", systemImage: "play.fill").font(.footnote.weight(.semibold))
                  .foregroundStyle(Color.mintGreen).frame(minHeight: 40).contentShape(Rectangle())
              }.buttonStyle(SoftPress()).accessibilityLabel("Play \(style.name) sample")
            }
          }.padding(.horizontal, 3).padding(.top, -19)
          VStack(alignment: .leading, spacing: 9) {
            if !library.references.isEmpty {
              HStack {
                Heading("References")
                Spacer()
                Button {
                  add = true
                } label: {
                  Label("Add", systemImage: "plus").font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.mintGreen)
                    .frame(minHeight: 44)
                }.accessibilityLabel("Add a reference")
              }
            }
            if library.analysing {
              HStack {
                ProgressView()
                Text("Analyzing YouTube style…").font(.footnote)
              }
            }
            if library.references.isEmpty {
              Button {
                add = true
              } label: {
                HStack(spacing: 13) {
                  Image(systemName: "plus.circle").font(.system(size: 20))
                    .foregroundStyle(Color.mintGreen).frame(width: 25)
                  VStack(alignment: .leading, spacing: 4) {
                    Text("Add a reference").font(.system(size: 16, weight: .medium))
                    Text("Use the style of a Short, Reel or video.").font(.footnote)
                      .foregroundStyle(
                        Color.hint)
                  }
                  Spacer()
                  Image(systemName: "chevron.right").font(.caption).foregroundStyle(Color.hint)
                }.padding(15).tile(17)
              }.buttonStyle(SoftPress()).accessibilityLabel("Add a reference")
            } else {
              VStack(spacing: 0) {
                ForEach(library.references) { reference in
                  referenceRow(reference)
                  if reference.id != library.references.last?.id {
                    Hairline().padding(.leading, 47)
                  }
                }
              }
              if !active.isEmpty {
                SmallNote(
                  library.activeMix
                    ? "Your mix uses up to five references, with your latest pick first."
                    : "Tap a circle to switch from this preset to your mix."
                )
              }
            }
          }.padding(.top, -12)
          if let error = library.generationError {
            SmallNote(error)
          }
        }.padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 20)
      }.scrollIndicators(.hidden)
      #if CASTLE_PHONE
        PhoneStyleControls()
      #else
        if !library.connected && !library.running {
          SmallNote(Companion.previewNote).padding(.horizontal, 20).padding(.top, 8)
        }
        Button {
          if library.running {
            dismiss()
            return
          }
          if library.connected {
            library.generate()
            dismiss()
          } else {
            sample = preview
          }
        } label: {
          if library.running {
            Text("View progress")
          } else if !library.connected {
            Label("Play sample", systemImage: "play.fill")
              .accessibilityLabel("Play \(style.name) sample")
          } else {
            Text("Create reel")
          }
        }.buttonStyle(ActionStyle()).padding(.horizontal, 20).padding(.vertical, 12)
      #endif
    }.presentationDetents(sheetSizes)
      .presentationContentInteraction(.scrolls)
      .sensoryFeedback(.success, trigger: library.references.map(\.id))
      .task { await library.drain() }
      .sheet(isPresented: $add) { AddReference().castleSheet() }
      .sheet(item: $library.inspected) { AddReference(existing: $0).castleSheet() }
      .sheet(isPresented: $edition) { EditionSheet().castleSheet() }
      .sheet(isPresented: $voice) { VoiceSheet().castleSheet() }
      .fullScreenCover(item: $sample, onDismiss: { Task { await library.drain() } }) { item in
        ReelPlayer(item: item, start: 0, preview: true)
          .environmentObject(library).preferredColorScheme(.dark).foregroundStyle(.white).tint(
            .white)
      }
  }
  func preference(_ icon: String, _ name: String, _ detail: String, menu: Bool = false) -> some View
  {
    HStack(spacing: 10) {
      Image(systemName: icon).font(.system(size: 17)).foregroundStyle(Color.labelSoft).frame(
        width: 23)
      Text(name).font(.system(size: 16, weight: .medium)).foregroundStyle(.white)
      Spacer(minLength: 0)
      Text(detail).font(.system(size: 14)).foregroundStyle(Color.labelSoft).lineLimit(1)
        .minimumScaleFactor(0.85)
      Image(systemName: menu ? "chevron.up.chevron.down" : "chevron.right").font(
        .system(size: 12, weight: .semibold)
      ).foregroundStyle(Color.hint)
    }.frame(minHeight: 60).contentShape(Rectangle())
  }
  func referenceRow(_ item: Inspiration) -> some View {
    let used = library.activeMix && active.contains { $0.id == item.id }
    let type = item.provider + " · " + (item.failed ? "Choose a look" : item.style.name)
    let detail = type == item.name ? item.style.description : type
    return HStack(spacing: 8) {
      Button {
        library.inspected = item
      } label: {
        HStack(spacing: 11) {
          Image(
            systemName: item.failed
              ? "bookmark" : item.link != nil ? "link" : item.provider == "Still" ? "photo" : "film"
          )
          .font(.system(size: 16, weight: .medium)).foregroundStyle(
            item.failed ? Color.orange : Color.labelSoft
          )
          .frame(width: 36, height: 36).background(Color.panel, in: Circle())
          VStack(alignment: .leading, spacing: 4) {
            Text(item.name).font(.system(size: 15, weight: .medium)).lineLimit(1)
            Text(
              detail
                + (library.activeMix && item.enabled && !used && !item.failed ? " · Standby" : "")
            )
            .font(.footnote).foregroundStyle(item.failed ? Color.orange : Color.hint).lineLimit(1)
          }
          Spacer(minLength: 1)
        }.contentShape(Rectangle())
      }.buttonStyle(SoftPress())
      Button {
        if item.failed {
          library.inspected = item
        } else {
          library.toggleReference(item.id)
        }
      } label: {
        Image(systemName: item.failed ? "chevron.right" : used ? "checkmark.circle.fill" : "circle")
          .font(.system(size: item.failed ? 14 : 22)).foregroundStyle(
            used ? Color.mintGreen : Color.hint
          )
          .frame(width: 44, height: 44).contentShape(Rectangle())
      }.accessibilityLabel((item.failed ? "Review " : used ? "Exclude " : "Include ") + item.name)
        .accessibilityAddTraits(used ? .isSelected : [])
    }.padding(.vertical, 9)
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
