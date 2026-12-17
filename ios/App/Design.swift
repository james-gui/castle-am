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
    self.presentationBackground(Color.base).presentationDragIndicator(.visible)
      .preferredColorScheme(.dark).tint(Color.mintGreen)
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
struct Cover: View {
  let item: Episode?
  @State private var art: UIImage?
  @State private var itemID = ""
  var body: some View {
    GeometryReader { proxy in
      ZStack {
        Color.raised
        if let art, itemID == item?.id {
          Image(uiImage: art).resizable().scaledToFill()
        } else {
          CastleMark().fill(Color.mintGreen).frame(width: 23, height: 21)
        }
      }.frame(width: proxy.size.width, height: proxy.size.height).clipped()
    }.task(id: item?.id) {
      guard let item else { return }
      if let file = try? await Companion.download(item, video: false),
        let image = UIImage(contentsOfFile: file.path), !Task.isCancelled
      {
        art = image
        itemID = item.id
      }
    }.accessibilityHidden(true)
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
