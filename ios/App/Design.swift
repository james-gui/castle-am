import SafariServices
import SwiftUI

extension Color {
  static let base = Color(hex: "090B0D")
  static let panel = Color(hex: "15181B")
  static let raised = Color(hex: "202428")
  static let hint = Color(hex: "989FA6")
  static let labelSoft = Color(hex: "BEC5CA")
  static let mintGreen = Color(hex: "62EEB3")
  static let loss = Color(hex: "FF857E")
  static let line = Color.white.opacity(0.09)
  static func movement(_ value: Double) -> Color {
    value > 0 ? .mintGreen : value < 0 ? .loss : .labelSoft
  }
  init(hex: String) {
    let raw = Int(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
    self.init(
      red: Double(raw >> 16 & 255) / 255, green: Double(raw >> 8 & 255) / 255,
      blue: Double(raw & 255) / 255)
  }
}

struct CastleMark: Shape {
  func path(in rect: CGRect) -> Path {
    var p = Path()
    p.move(to: .init(x: 0, y: 0))
    for (x, y) in [
      (25, 0), (25, 24), (38, 24), (38, 0), (62, 0), (62, 24), (75, 24), (75, 0), (100, 0),
      (100, 94), (68, 94), (68, 68),
    ] {
      p.addLine(to: .init(x: x, y: y))
    }
    p.addCurve(
      to: .init(x: 32, y: 68), control1: .init(x: 68, y: 44), control2: .init(x: 32, y: 44))
    p.addLine(to: .init(x: 32, y: 94))
    p.addLine(to: .init(x: 0, y: 94))
    p.closeSubpath()
    return p.applying(.init(scaleX: rect.size.width / 100, y: rect.size.height / 94))
  }
}
struct Wordmark: View {
  var body: some View {
    HStack(spacing: 7) {
      CastleMark().fill(Color.mintGreen).frame(width: 24, height: 22.5)
      Text("Castle").font(.system(size: 25, weight: .bold)).tracking(-1)
      Text("AM").font(.system(size: 11, weight: .bold)).tracking(0.25).foregroundStyle(
        Color.mintGreen
      ).offset(x: -3, y: -4)
    }.accessibilityElement(children: .combine).accessibilityLabel("Castle AM")
  }
}
struct SoftPress: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.opacity(configuration.isPressed ? 0.72 : 1)
      .scaleEffect(configuration.isPressed ? 0.98 : 1)
      .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
  }
}
struct ActionStyle: ButtonStyle {
  var filled = true
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: 16, weight: .semibold))
      .frame(maxWidth: .infinity, minHeight: 52)
      .foregroundStyle(filled ? Color.base : Color.white)
      .background(filled ? Color.mintGreen : Color.raised, in: Capsule())
      .scaleEffect(configuration.isPressed ? 0.98 : 1)
      .opacity(configuration.isPressed ? 0.8 : 1)
      .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
  }
}
struct RoundAction: View {
  let title: String, icon: String
  var selected = false
  var size: CGFloat = 40
  var onTap: () -> Void
  init(
    _ title: String, _ icon: String, selected: Bool = false, size: CGFloat = 40,
    action: @escaping () -> Void
  ) {
    self.title = title
    self.icon = icon
    self.selected = selected
    self.size = size
    onTap = action
  }
  var body: some View {
    Button(action: onTap) {
      Image(systemName: icon).font(.system(size: size * 0.415, weight: .medium))
        .foregroundStyle(selected ? Color.mintGreen : Color.white)
        .frame(width: size, height: size)
        .background(
          selected ? Color.mintGreen.opacity(0.12) : Color.white.opacity(0.07), in: Circle()
        )
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(Rectangle())
    }.buttonStyle(SoftPress()).accessibilityLabel(title)
  }
}
struct Overline: View {
  let title: String
  init(_ title: String) { self.title = title }
  var body: some View {
    Text(title.uppercased()).font(.system(size: 11, weight: .bold)).tracking(1.1)
  }
}
struct Hairline: View {
  var body: some View { Rectangle().fill(Color.line).frame(height: 0.65) }
}
struct Heading: View {
  let title: String
  init(_ title: String) { self.title = title }
  var body: some View { Text(title).font(.system(size: 21, weight: .semibold)).tracking(-0.55) }
}
struct PageTitle: View {
  let title: String
  init(_ title: String) { self.title = title }
  var body: some View {
    Text(title).font(.system(size: 31, weight: .bold)).tracking(-1.0).frame(
      maxWidth: .infinity, alignment: .leading)
  }
}
struct SmallNote: View {
  let title: String
  init(_ title: String) { self.title = title }
  var body: some View {
    Text(title).font(.footnote).foregroundStyle(Color.hint).lineSpacing(3)
      .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
  }
}
extension View {
  func tile(_ radius: CGFloat = 20) -> some View {
    background(Color.panel, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
      .overlay {
        RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(
          Color.white.opacity(0.045), lineWidth: 1
        ).allowsHitTesting(false)
      }
  }
  func castleSheet() -> some View {
    self.modifier(BriefPresentation()).presentationBackground(Color.base).presentationDragIndicator(
      .visible
    )
    .preferredColorScheme(.dark).tint(Color.mintGreen)
  }
}
/// Do not start a movie behind a still-presented SwiftUI sheet.
private struct BriefPresentation: ViewModifier {
  @EnvironmentObject private var library: Library
  @Environment(\.dismiss) private var dismiss
  @State private var key = UUID()
  func body(content: Content) -> some View {
    content.onAppear { library.openedSheet(key) }
      .onChange(of: library.deliveryPending) { _, pending in if pending { dismiss() } }
      .onDisappear { library.closedSheet(key) }
  }
}

struct SheetTop: View {
  @Environment(\.dismiss) private var dismiss
  let title: String
  init(_ title: String) { self.title = title }
  var body: some View {
    HStack {
      Text(title).font(.system(size: 22, weight: .semibold)).tracking(-0.6)
      Spacer()
      RoundAction("Close", "xmark", size: 34) { dismiss() }
    }.padding(.top, 16).padding(.leading, 20).padding(.trailing, 14).padding(.bottom, 7)
  }
}
extension Episode {
  var displayTitle: String {
    replay && lead == "AMZN" ? "How Amazon lifted your portfolio" : title
  }
}

extension SharedLook {
  var symbol: String {
    switch self {
    case .dimensional: "cube"
    case .ink: "pencil.and.outline"
    case .pixel: "circle.grid.3x3.fill"
    case .editorial: "chart.bar.xaxis"
    }
  }
  var subtitle: String {
    switch self {
    case .dimensional: "Cinematic 3D"
    case .ink: "Hand-drawn illustration"
    case .pixel: "Pixel art"
    case .editorial: "Charts and type"
    }
  }
  var tone: Color {
    switch self {
    case .dimensional: Color(hex: "8DCDFB")
    case .ink: Color(hex: "F7B994")
    case .pixel: Color(hex: "D9EB76")
    case .editorial: .mintGreen
    }
  }
}

/// A static guilloché inspired by engraved banknotes. Artwork stays out of the data plots.
struct Engraving: View {
  var look: SharedLook = .editorial
  var accent: Color = .mintGreen
  var body: some View {
    Canvas { context, size in
      let side = min(size.height, size.width)
      let count = side < 90 ? 35 : 88
      context.translateBy(x: size.width * 0.5, y: size.height * 0.5)
      context.scaleBy(x: side, y: side)
      context.rotate(by: .degrees(-26))
      for i in 0..<count {
        let t = Double(i) / Double(count) * 2.0 * Double.pi
        let d: Double =
          switch look {
          case .dimensional: 0.31 + 0.032 * sin(3 * t)
          case .editorial: 0.32 + 0.046 * cos(2 * t)
          case .pixel: 0.303 + 0.033 * cos(4 * t)
          case .ink: 0.31 + 0.046 * sin(3 * t)
          }
        let a = 0.12 + 0.045 * sin(2 * t + 1)
        let b = 0.218 + 0.04 * cos(3 * t - 0.6)
        var line = context
        line.translateBy(x: d * cos(t), y: d * sin(t) * 0.83)
        line.rotate(by: .radians(t + 0.48 + 0.5 * sin(2 * t)))
        let ellipse = Path(ellipseIn: .init(x: -a, y: -b, width: 2 * a, height: 2 * b))
        let brightness = 0.52 + 0.35 * cos(2 * t - 1.5)
        line.stroke(
          ellipse,
          with: .linearGradient(
            Gradient(colors: [
              accent.opacity(0.18), accent.opacity(brightness), accent.opacity(0.34),
            ]),
            startPoint: .init(x: 0, y: -b), endPoint: .init(x: 0, y: b)),
          lineWidth: side < 90 ? 0.013 : 0.005)
      }
    }.accessibilityHidden(true)
  }
}

struct BriefPoster: View {
  let item: Episode?
  let market: Market
  var expanded = false
  var saved = 0.0
  var waiting = false
  var morning = false
  private var action: String {
    guard let item else { return "Create reel" }
    if morning {
      if saved <= 0 { return "Watch  ·  " + item.watchTime }
      return "Resume  ·  " + timeText(ceil(max(0, item.duration - saved))) + " left"
    }
    return (saved > 0 ? "Resume" : "Play") + "  ·  " + item.watchTime
  }
  var body: some View {
    let day = item?.asOf ?? market.asOf
    let historical = item?.replay ?? market.replay
    VStack(alignment: .leading, spacing: expanded ? 16 : 10) {
      HStack(spacing: 6) {
        Image(systemName: "waveform").font(.system(size: 14, weight: .semibold))
        Overline(morning ? (historical ? "Morning replay" : "Morning reel") : historical ? "Replay" : "Daily brief")
        if expanded {
          Text("·").font(.caption.bold())
          Overline(dateLabel(day))
        }
      }.foregroundStyle(Color.mintGreen)
      Text(item?.displayTitle ?? "What moved your portfolio?")
        .font(.system(size: expanded ? 25 : 19, weight: .semibold)).tracking(
          expanded ? -0.65 : -0.38
        )
        .multilineTextAlignment(.leading).lineSpacing(1).fixedSize(
          horizontal: false, vertical: true
        )
        .frame(maxWidth: expanded ? 215 : 205, alignment: .leading)
      HStack(spacing: 7) {
        if waiting {
          ProgressView().controlSize(.small).tint(.black)
        } else {
          Image(systemName: item == nil ? "plus" : "play.fill").font(
            .system(size: 11, weight: .bold))
        }
        Text(action)
          .font(.system(size: expanded ? 15 : 13, weight: .semibold)).monospacedDigit()
      }.padding(.horizontal, expanded ? 17 : 14).frame(height: expanded ? 40 : 34)
        .foregroundStyle(Color.base).background(Color.mintGreen, in: Capsule()).padding(
          .top, expanded ? 8 : 2)
    }.padding(expanded ? 21 : 17).frame(maxWidth: .infinity, alignment: .leading)
      .background {
        GeometryReader { p in
          let side = p.size.height * 1.27
          Engraving(look: item?.style.look ?? .editorial)
            .frame(width: side, height: side)
            .position(x: p.size.width * 0.9, y: p.size.height * 0.54)
            .mask(
              LinearGradient(
                stops: [.init(color: .clear, location: 0.58), .init(color: .white, location: 0.8)],
                startPoint: .leading, endPoint: .trailing))
        }
      }
      .background(Color(hex: "121F1D"))
      .overlay(alignment: .bottomLeading) {
        if saved > 0, let item {
          GeometryReader { p in
            Color.mintGreen.frame(width: p.size.width * min(1, saved / item.duration), height: 3)
          }.frame(height: 3)
        }
      }
      .clipShape(.rect(cornerRadius: 21, style: .continuous))
      .overlay {
        RoundedRectangle(cornerRadius: 21, style: .continuous).strokeBorder(
          Color.white.opacity(0.075))
      }
  }
}

struct ReelIcon: View {
  let look: SharedLook
  var body: some View {
    Engraving(look: look, accent: look.tone).padding(3).background(look.tone.opacity(0.09))
      .clipShape(.rect(cornerRadius: 12, style: .continuous))
  }
}

struct SourceRow: View {
  let item: Article
  @State private var open = false
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Text(item.source).font(.caption.weight(.semibold)).foregroundStyle(Color.mintGreen)
        Text(dateLabel(item.publishedAt)).font(.caption).foregroundStyle(Color.hint)
        Spacer()
        Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .semibold))
          .foregroundStyle(Color.hint)
      }
      Text(item.title).font(.system(size: 16, weight: .semibold)).lineSpacing(2).fixedSize(
        horizontal: false, vertical: true)
      if !item.summary.isEmpty && item.summary != item.title {
        Text(item.summary).font(.subheadline).lineSpacing(3).foregroundStyle(Color.labelSoft)
          .fixedSize(horizontal: false, vertical: true)
      }
    }.frame(maxWidth: .infinity, alignment: .leading).padding(16).tile(16)
      .contentShape(Rectangle()).onTapGesture {
        if let url = URL(string: item.url), url.scheme == "https" { open = true }
      }.accessibilityElement(children: .combine).accessibilityAddTraits(.isLink)
      .sheet(isPresented: $open) {
        if let url = URL(string: item.url) { WebSource(url: url).ignoresSafeArea() }
      }
  }
}

struct WebSource: UIViewControllerRepresentable {
  var url: URL
  func makeUIViewController(context: Context) -> SFSafariViewController {
    SFSafariViewController(url: url)
  }
  func updateUIViewController(_ vc: SFSafariViewController, context: Context) {}
}
