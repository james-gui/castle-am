import SwiftUI

struct ReelLibrary: View {
  @EnvironmentObject private var library: Library
  @State private var delete: Episode?
  @State private var export: Episode?
  @State private var details: Episode?
  @State private var jump: (Episode, Double)?
  @State private var filter = "all"
  var first: Episode? {
    if filter == "saved" { return library.films.first }
    if filter == "samples" { return Episode.included.first }
    return library.preferred ?? library.all.first
  }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 19) {
        HStack {
          PageTitle("Reels")
          RoundAction("Create a reel", "plus", selected: true, size: 36) { library.page = .studio }
        }
        HStack(spacing: 7) {
          tab("all", "All")
          tab("saved", "My reels")
          tab("samples", "Replays")
        }
        if let item = first {
          lead(item)
          if filter != "samples" {
            section("My reels", library.films.filter { $0.id != item.id })
          }
          if filter != "saved" {
            section("Earnings replays", Episode.included.filter { $0.id != item.id })
          }
        } else {
          VStack(alignment: .center, spacing: 14) {
            Image(systemName: "film.stack").font(.system(size: 35)).foregroundStyle(Color.mintGreen)
            Heading("Your first reel")
            Text("Choose a look and voice in Studio to turn this close into a personal video.")
              .font(.subheadline).foregroundStyle(Color.labelSoft).multilineTextAlignment(.center)
            Button("Create in Studio") { library.page = .studio }.buttonStyle(ActionStyle())
              .padding(.top, 12)
          }.padding(24).tile()
        }
      }.padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 28)
    }.scrollIndicators(.hidden).refreshable { await library.sync() }
      .sheet(
        item: $details,
        onDismiss: {
          guard let (episode, time) = jump else { return }
          jump = nil
          Task { await library.play(episode, from: time) }
        }
      ) { item in
        Transcript(item: item, current: -1) { time in
          jump = (item, time)
          details = nil
        }.castleSheet()
      }
      .sheet(item: $export, onDismiss: { Task { await library.drain() } }) { ExportSheet(item: $0) }
      .confirmationDialog(
        "Delete this reel from this Mac and simulator?",
        isPresented: Binding(get: { delete != nil }, set: { if !$0 { delete = nil } }),
        titleVisibility: .visible
      ) {
        if let delete {
          Button("Delete reel", role: .destructive) { Task { await library.removeEpisode(delete) } }
        }
        Button("Cancel", role: .cancel) {}
      }
  }
  func tab(_ id: String, _ title: String) -> some View {
    let active = filter == id
    return Button {
      filter = id
    } label: {
      Text(title).font(.system(size: 14, weight: .medium)).foregroundStyle(
        active ? Color.base : Color.labelSoft
      ).padding(.horizontal, 16).frame(height: 34).background(
        active ? Color.white : Color.panel, in: Capsule())
    }.buttonStyle(SoftPress()).accessibilityAddTraits(active ? .isSelected : [])
  }
  func lead(_ item: Episode) -> some View {
    let saved = library.savedTimes[item.id] ?? 0
    return VStack(alignment: .leading, spacing: 14) {
      Button {
        Task { await library.play(item, from: saved) }
      } label: {
        ZStack(alignment: .bottomLeading) {
          Cover(item: item)
          LinearGradient(
            colors: [Color.clear, Color.black.opacity(0.72)], startPoint: .center, endPoint: .bottom
          )
          VStack {
            HStack {
              Text(item.style.name).font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 10).frame(height: 27).background(
                  .black.opacity(0.65), in: Capsule())
              Spacer()
            }
            Spacer()
            HStack {
              HStack(spacing: 7) {
                Image(systemName: "play.fill").font(.system(size: 12))
                Text(saved > 0 ? "Resume" : "Play").font(.system(size: 15, weight: .semibold))
              }.padding(.horizontal, 18).frame(height: 38).foregroundStyle(Color.base).background(
                Color.white, in: Capsule())
              Spacer()
              Text(item.watchTime).font(.footnote.weight(.semibold)).monospacedDigit()
                .padding(.horizontal, 8).frame(height: 24).background(
                  .black.opacity(0.65), in: Capsule())
            }
          }.padding(14)
          if saved > 0 {
            GeometryReader { p in
              Color.mintGreen.frame(width: p.size.width * min(1, saved / item.duration), height: 3)
            }.frame(height: 3)
          }
        }.frame(height: 218).clipShape(.rect(cornerRadius: 20, style: .continuous))
      }.buttonStyle(SoftPress())
      HStack(alignment: .top) {
        VStack(alignment: .leading, spacing: 6) {
          Text(item.title).font(.system(size: 21, weight: .semibold)).tracking(-0.5)
          Text(item.label + "  ·  " + dateLabel(item.asOf)).font(.subheadline).foregroundStyle(
            Color.hint)
        }
        Spacer()
        menu(item)
      }
    }
  }
  @ViewBuilder func section(_ title: String, _ episodes: [Episode]) -> some View {
    if !episodes.isEmpty {
      VStack(alignment: .leading, spacing: 0) {
        Heading(title).padding(.vertical, 9)
        ForEach(episodes) { item in
          HStack(spacing: 6) {
            Button {
              Task { await library.play(item, from: library.savedTimes[item.id] ?? 0) }
            } label: {
              HStack(spacing: 12) {
                Cover(item: item).frame(width: 74, height: 86).clipShape(.rect(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 4) {
                  Text(item.style.name).font(.system(size: 16, weight: .semibold))
                  Text(dateLabel(item.asOf) + "  ·  " + item.watchTime).font(.system(size: 13))
                    .foregroundStyle(Color.labelSoft)
                  Text(
                    (item.length == "quick" ? "Quick" : "Full") + "  ·  " + item.voice.capitalized
                  ).font(.system(size: 13)).foregroundStyle(Color.hint)
                }
                Spacer(minLength: 1)
              }.contentShape(Rectangle())
            }.buttonStyle(SoftPress())
            menu(item)
          }.padding(.vertical, 12)
          Hairline()
        }
      }
    }
  }
  func menu(_ item: Episode) -> some View {
    Menu {
      Button {
        Task { await library.play(item) }
      } label: {
        Label("Play from start", systemImage: "play")
      }
      Button {
        details = item
      } label: {
        Label("Transcript & sources", systemImage: "text.alignleft")
      }
      Button {
        Task {
          do {
            _ = try await Companion.download(item, video: true)
            export = item
          } catch { library.announce(Companion.message(error)) }
        }
      } label: {
        Label("Share video", systemImage: "square.and.arrow.up")
      }
      Button {
        library.options.style = item.style
        library.options.voice = item.voice
        library.options.music = item.music
        library.options.length = item.length
        library.activeMix = false
        library.saveOptions()
        library.page = .studio
      } label: {
        Label("Use these settings", systemImage: "slider.horizontal.3")
      }
      if item.bundledFolder == nil {
        Button(role: .destructive) {
          delete = item
        } label: {
          Label("Delete reel", systemImage: "trash")
        }
      }
    } label: {
      Image(systemName: "ellipsis").foregroundStyle(Color.white).font(
        .system(size: 18, weight: .medium)
      )
      .frame(width: 37, height: 43).contentShape(Rectangle())
    }.accessibilityLabel("More actions for " + item.style.name)
  }
}
