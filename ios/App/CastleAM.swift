import SwiftUI

@main
struct CastleAMApp: App {
  @UIApplicationDelegateAdaptor(Notifications.self) private var delegate
  @StateObject private var library = Library()
  var body: some Scene {
    WindowGroup {
      CastleHome().environmentObject(library).preferredColorScheme(.dark)
    }
  }
}

struct CastleHome: View {
  @EnvironmentObject private var library: Library
  @Environment(\.scenePhase) private var phase
  @State private var active = false
  var body: some View {
    VStack(spacing: 0) {
      ZStack {
        Color.base
        switch library.page {
        case .portfolio: Portfolio()
        case .reels: ReelLibrary()
        case .settings: SettingsView()
        }
      }.frame(maxWidth: .infinity, maxHeight: .infinity)
      if library.running || library.ready != nil {
        RenderStatus().padding(.horizontal, 14).padding(.bottom, 8)
      }
      Hairline()
      HStack(spacing: 0) {
        ForEach(SectionID.allCases, id: \.self) { tab in
          let selected = library.page == tab
          Button {
            library.page = tab
          } label: {
            VStack(spacing: 5) {
              Image(systemName: tab.icon).font(.system(size: 20, weight: .medium)).frame(height: 23)
                .symbolVariant(selected ? .fill : .none)
              Text(tab.rawValue).font(.system(size: 11, weight: selected ? .semibold : .medium))
            }.foregroundStyle(selected ? Color.mintGreen : Color.hint)
              .frame(maxWidth: .infinity, minHeight: 54).contentShape(Rectangle())
          }.buttonStyle(SoftPress()).accessibilityAddTraits(selected ? .isSelected : [])
        }
      }.padding(.horizontal, 4).padding(.top, 4)
    }.background(Color.base.ignoresSafeArea())
      .tint(Color.mintGreen).foregroundStyle(.white)
      .sensoryFeedback(.selection, trigger: library.page)
      .overlay(alignment: .top) {
        if let banner = library.banner {
          Text(banner).font(.subheadline.weight(.medium)).lineSpacing(2)
            .padding(.horizontal, 17).padding(.vertical, 13).background(
              .regularMaterial, in: RoundedRectangle(cornerRadius: 17)
            )
            .padding(.horizontal, 14).padding(.top, 5).shadow(
              color: .black.opacity(0.5), radius: 12
            )
            .onTapGesture { withAnimation { library.banner = nil } }.transition(
              .move(edge: .top).combined(with: .opacity))
        }
      }
      .onChange(of: phase, initial: true) { _, state in
        if state == .active && !active {
          active = true
          library.activate()
        } else if state != .active {
          active = false
          library.deactivate()
        }
      }
      .onReceive(NotificationCenter.default.publisher(for: Notifications.action)) { _ in
        Task { await library.openReminder() }
      }
      .onChange(of: library.deliveryPending) { _, pending in
        if pending {
          library.makingReel = false
          library.playback = nil
        }
      }
      .onOpenURL { url in
        guard url.scheme == "castleam" else { return }
        if url.host == "daily" { Task { await library.openDaily() } }
        if url.host == "studio" {
          library.page = .reels
          library.makingReel = true
        }
      }
      .sheet(isPresented: $library.makingReel, onDismiss: resumeAfterDismissal) {
        Studio().castleSheet().onAppear { library.deliveryBlocked = true }
      }
      .fullScreenCover(
        item: $library.playback,
        onDismiss: resumeAfterDismissal
      ) { item in
        ReelPlayer(item: item, start: library.seekingChapter)
          .onAppear { library.deliveryBlocked = true }
          .environmentObject(library).preferredColorScheme(.dark).foregroundStyle(.white).tint(
            .white)
      }
  }
  private func resumeAfterDismissal() {
    library.deliveryBlocked = false
    Task {
      await library.resumeDelivery()
      if library.playback == nil && !library.deliveryPending { await library.drain() }
    }
  }
}
struct RenderStatus: View {
  @EnvironmentObject private var library: Library
  @State private var cancelling = false
  var body: some View {
    Group {
      if let item = library.ready {
        HStack {
          Button {
            Task { await library.play(item) }
          } label: {
            HStack(spacing: 11) {
              ReelIcon(look: item.style.look).frame(width: 40, height: 40)
              VStack(alignment: .leading, spacing: 2) {
                Text("Your reel is ready").font(.system(size: 15, weight: .semibold))
                Text(item.style.name + "   ·   " + item.watchTime).font(.caption).foregroundStyle(
                  Color.labelSoft)
              }
              Spacer()
              Image(systemName: "play.fill").foregroundStyle(Color.base).frame(
                width: 32, height: 32
              ).background(Color.mintGreen, in: Circle())
            }.contentShape(Rectangle())
          }.buttonStyle(SoftPress())
          RoundAction("Dismiss", "xmark", size: 30) { library.ready = nil }
        }
      } else {
        let job = library.working
        HStack(spacing: 12) {
          ZStack {
            Circle().stroke(Color.line, lineWidth: 3)
            Circle().trim(from: 0, to: job?.progress ?? 0).stroke(
              Color.mintGreen, style: .init(lineWidth: 3, lineCap: .round)
            ).rotationEffect(.degrees(-90))
            Image(systemName: "film").font(.system(size: 14)).foregroundStyle(Color.mintGreen)
          }.frame(width: 33, height: 33)
          VStack(alignment: .leading, spacing: 3) {
            Text(job?.phase ?? "Starting your reel").font(.system(size: 15, weight: .semibold))
            Text("Rendering on your Mac").font(.caption).foregroundStyle(Color.hint)
          }
          Spacer()
          Text("\(Int((job?.progress ?? 0)*100))%").font(.subheadline.weight(.semibold))
            .monospacedDigit()
          RoundAction("Cancel render", "xmark", size: 30) { cancelling = true }
        }.animation(.linear(duration: 0.25), value: job?.progress)
      }
    }.padding(.leading, 12).padding(.trailing, 4).padding(.vertical, 6).tile(18)
      .confirmationDialog(
        "Stop making this reel?", isPresented: $cancelling, titleVisibility: .visible
      ) {
        Button("Stop rendering", role: .destructive) { Task { await library.cancel() } }
        Button("Keep rendering", role: .cancel) {}
      }
  }
}
