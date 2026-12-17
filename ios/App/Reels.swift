import SwiftUI

struct ReelLibrary: View {
  @EnvironmentObject private var library: Library
  @State private var delete: Episode?
  @State private var export: Episode?
  @State private var details: Episode?
  @State private var jump: (Episode, Double)?
  @State private var filter = "all"
  @State private var add = false
  #if CASTLE_PHONE
    private var removalMessage: String {
      library.dailyFolder == nil
        ? "Delete this saved close and reel from your iPhone?"
        : "Delete this close and reel and disconnect the daily folder? The original file stays in Files."
    }
  #else
    private let removalMessage = "Delete this reel from this Mac and simulator?"
  #endif
  var first: Episode? {
    if filter == "saved" { return library.films.first }
    if filter == "samples" { return Episode.included.first }
    return library.preferred ?? library.all.first
  }
  struct Day: Identifiable {
    let id: String
    let movies: [Episode]
  }
  func days(except featured: Episode) -> [Day] {
    let rows = library.films.filter { $0.id != featured.id }
    let table = Dictionary(grouping: rows) { $0.provider + $0.asOf }
    var seen = Set<String>()
    return rows.compactMap { movie in
      let key = movie.provider + movie.asOf
      guard seen.insert(key).inserted else { return nil }
      return Day(id: key, movies: table[key] ?? [])
    }
  }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 20) {
        HStack {
          PageTitle("Reels")
          Button {
            library.makingReel = true
          } label: {
            HStack(spacing: 6) {
              #if CASTLE_PHONE
                Image(systemName: "slider.horizontal.3").font(.system(size: 13, weight: .semibold))
                Text("Morning style").font(.system(size: 14, weight: .semibold))
              #else
                Image(systemName: "plus").font(.system(size: 13, weight: .semibold))
                Text("New reel").font(.system(size: 14, weight: .semibold))
              #endif
            }.padding(.horizontal, 15).frame(height: 35)
              .background(Color.panel, in: Capsule()).frame(minHeight: 44).contentShape(Capsule())
          }.buttonStyle(SoftPress())
        }
        if let item = first {
          let saved = library.savedTimes[item.id] ?? 0
          VStack(spacing: 12) {
            Button {
              Task { await library.play(item, from: saved) }
            } label: {
              BriefPoster(
                item: item, market: library.current, expanded: true, saved: saved,
                waiting: library.pendingPlay == item.id)
            }.buttonStyle(SoftPress())
              .accessibilityLabel(
                (saved > 0 ? "Resume " : "Play ") + item.displayTitle + ", " + item.watchTime)
            HStack(spacing: 10) {
              Button {
                add = true
              } label: {
                HStack(spacing: 7) {
                  Image(systemName: "link").font(.system(size: 14, weight: .medium))
                  Text("Add reference").font(.system(size: 14, weight: .medium))
                }.frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()).tile(15)
              }.buttonStyle(SoftPress())
              Button {
                details = item
              } label: {
                HStack(spacing: 7) {
                  Image(systemName: "text.alignleft").font(.system(size: 14, weight: .medium))
                  Text("Transcript").font(.system(size: 14, weight: .medium))
                }.frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()).tile(15)
              }.buttonStyle(SoftPress()).accessibilityLabel("Transcript and sources")
              menu(item).frame(width: 44, height: 44).tile(15)
            }
          }
        }
        HStack(spacing: 8) {
          tab("all", "All")
          tab("saved", "My reels")
          tab("samples", "Replays")
        }.padding(.top, 4)
        if let item = first {
          if filter != "samples" {
            ForEach(days(except: item)) { day in
              if let edition = day.movies.first {
                let same = item.asOf == edition.asOf && item.provider == edition.provider
                section(
                  same ? "Other versions" : dateLabel(edition.asOf), day.movies,
                  story: same ? nil : edition.displayTitle)
              }
            }
          }
          if filter != "saved" {
            section("Earnings replays", Episode.included.filter { $0.id != item.id })
          }
          if filter == "saved" && library.films.count == 1 {
            #if CASTLE_PHONE
              SmallNote(
                library.dailyFolder == nil
                  ? "Import a new brief in Market data to replace this saved close."
                  : "Your daily folder is checked before your next morning reel.")
            #else
              SmallNote("Reels you create will appear here.")
            #endif
          }
        } else {
          VStack(alignment: .center, spacing: 14) {
            Engraving().frame(width: 100, height: 100)
            Heading("Your first reel")
            #if CASTLE_PHONE
              ImportPhoneBrief()
            #else
              Text("Choose a voice and style for your portfolio update.").font(.subheadline)
                .foregroundStyle(Color.labelSoft).multilineTextAlignment(.center)
              Button("Create a reel") { library.makingReel = true }.buttonStyle(ActionStyle())
                .padding(.top, 8)
            #endif
            Button("Add a reference") { add = true }.foregroundStyle(Color.mintGreen).frame(
              minHeight: 44)
          }.padding(24).tile()
        }
        if let error = library.generationError { SmallNote(error) }
      }.padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 28)
    }.scrollIndicators(.hidden).refreshable { await library.sync() }
      .sheet(isPresented: $add) { AddReference().castleSheet() }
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
        removalMessage,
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
      )
      .padding(.horizontal, 16).frame(height: 33).background(
        active ? Color.white : Color.panel, in: Capsule()
      )
      .frame(minHeight: 44).contentShape(Capsule())
    }.buttonStyle(SoftPress()).accessibilityAddTraits(active ? .isSelected : [])
  }
  @ViewBuilder func section(_ title: String, _ episodes: [Episode], story: String? = nil)
    -> some View
  {
    if !episodes.isEmpty {
      VStack(alignment: .leading, spacing: 0) {
        Heading(title).padding(.bottom, 5)
        if let story {
          Text(story).font(.subheadline).foregroundStyle(Color.labelSoft).padding(.bottom, 4)
        }
        ForEach(episodes) { item in
          HStack(spacing: 6) {
            Button {
              Task { await library.play(item, from: library.savedTimes[item.id] ?? 0) }
            } label: {
              HStack(spacing: 13) {
                ReelIcon(look: item.style.look).frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 5) {
                  Text(item.style.name)
                    .font(.system(size: 16, weight: .semibold)).tracking(-0.2)
                    .lineLimit(2).multilineTextAlignment(.leading)
                  Text(
                    (item.bundledFolder == nil
                      ? (item.length == "quick" ? "Quick" : "Full") : dateLabel(item.asOf))
                      + "  ·  " + item.watchTime
                  )
                  .font(.system(size: 13)).foregroundStyle(Color.labelSoft)
                  Text(
                    (item.bundledFolder == nil
                      ? (item.music ? "Music" : "Voice only") : item.style.look.subtitle)
                      + "  ·  " + item.voice.capitalized
                  )
                  .font(.system(size: 13)).foregroundStyle(Color.hint)
                }
                Spacer(minLength: 1)
              }.contentShape(Rectangle())
            }.buttonStyle(SoftPress())
            menu(item)
          }.padding(.vertical, 14)
          if item.id != episodes.last?.id { Hairline().padding(.leading, 69) }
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
        library.makingReel = true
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
    }.accessibilityLabel(
      "More actions for " + item.style.name + ", " + dateLabel(item.asOf) + ", " + item.watchTime)
  }
}
