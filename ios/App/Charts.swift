import SwiftUI

enum Window: String, CaseIterable {
  case week = "1W"
  case month = "1M"
  case quarter = "3M"
  case half = "6M"
  case year = "YTD"
  case all = "ALL"
  var detail: String {
    switch self {
    case .week: "Past week"
    case .month: "Past month"
    case .quarter: "Past 3 months"
    case .half: "Past 6 months"
    case .year: "Year to date"
    case .all: "Full history"
    }
  }
  func offset(_ dates: [String]) -> Int {
    guard let end = dates.last, let date = DateFormatter.isoDay.date(from: end) else { return 0 }
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = .gmt
    let start: Date?
    switch self {
    case .week: start = cal.date(byAdding: .day, value: -7, to: date)
    case .month: start = cal.date(byAdding: .month, value: -1, to: date)
    case .quarter: start = cal.date(byAdding: .month, value: -3, to: date)
    case .half: start = cal.date(byAdding: .month, value: -6, to: date)
    case .year:
      start = cal.date(from: .init(year: cal.component(.year, from: date) - 1, month: 12, day: 31))
    case .all: return 0
    }
    guard let start else { return 0 }
    let target = DateFormatter.isoDay.string(from: start)
    return dates.lastIndex { $0 <= target } ?? 0
  }
}
extension DateFormatter {
  static let isoDay: DateFormatter = {
    let fmt = DateFormatter()
    fmt.locale = Locale(identifier: "en_US_POSIX")
    fmt.timeZone = .gmt
    fmt.dateFormat = "yyyy-MM-dd"
    return fmt
  }()
}

struct MarketLine: View {
  var values: [Double]
  var color: Color
  var focus: Int? = nil
  var small = false
  var body: some View {
    Canvas { ctx, frame in
      guard values.count > 1, let high = values.max(), let low = values.min() else { return }
      let pad: CGFloat = small ? 1 : 10
      let span = max(0.001, high - low)
      let points = values.enumerated().map { i, v in
        let x = CGFloat(i) / CGFloat(values.count - 1) * (frame.width - pad * 2) + pad
        let fraction = high == low ? 0.5 : (high - v) / span
        return CGPoint(x: x, y: pad + CGFloat(fraction) * (frame.height - 2 * pad))
      }
      var path = Path()
      let start = points[0]
      let last = points[points.count - 1]
      path.move(to: start)
      for p in points.dropFirst() { path.addLine(to: p) }
      if !small {
        var ref = Path()
        ref.move(to: .init(x: pad, y: start.y))
        ref.addLine(to: .init(x: last.x, y: start.y))
        ctx.stroke(
          ref, with: .color(.white.opacity(0.26)),
          style: .init(lineWidth: 0.9, lineCap: .round, dash: [2, 4]))
        var fill = path
        fill.addLine(to: CGPoint(x: last.x, y: frame.height))
        fill.addLine(to: CGPoint(x: pad, y: frame.height))
        fill.closeSubpath()
        ctx.fill(
          fill,
          with: .linearGradient(
            Gradient(colors: [color.opacity(0.21), color.opacity(0.05), color.opacity(0)]),
            startPoint: .zero, endPoint: .init(x: 0, y: frame.height)))
      }
      ctx.stroke(
        path, with: .color(color),
        style: StrokeStyle(lineWidth: small ? 1.4 : 2.25, lineCap: .round, lineJoin: .round))
      if !small {
        var anchor = last
        if let focus, points.indices.contains(focus) {
          anchor = points[focus]
          let rect = CGRect(x: anchor.x, y: 0, width: frame.width - anchor.x, height: frame.height)
          ctx.fill(Path(rect), with: .color(Color.base.opacity(0.62)))
          var ruler = Path()
          ruler.move(to: .init(x: anchor.x, y: 0))
          ruler.addLine(to: .init(x: anchor.x, y: frame.height))
          ctx.stroke(ruler, with: .color(Color.white.opacity(0.47)), lineWidth: 1.1)
        }
        for r: CGFloat in [9, 4] {
          let dot = Path(
            ellipseIn: CGRect(x: anchor.x - r, y: anchor.y - r, width: 2 * r, height: 2 * r))
          ctx.fill(dot, with: .color(color.opacity(r == 9 ? 0.22 : 1)))
        }
      }
    }
  }
}

struct Balance: View {
  var label: String
  var dates: [String]
  var values: [Double]
  var hideable = false
  var height: CGFloat = 150
  var impact: (() -> Void)?
  @EnvironmentObject private var library: Library
  @State private var range: Window = .quarter
  @State private var cursor: Int?
  private var start: Int { range.offset(dates) }
  private var series: [Double] { Array(values.dropFirst(start)) }
  private var end: Int { max(0, min(cursor ?? (series.count - 1), series.count - 1)) }
  private var selected: Double { series.isEmpty ? 0 : series[end] }
  private var delta: Double { selected - (series.first ?? 0) }
  private var relative: Double { delta / max(0.01, series.first ?? 0) * 100 }
  private var color: Color { .movement((series.last ?? 0) - (series.first ?? 0)) }
  private var hidden: Bool { hideable && library.usePrivacy }
  private var timeLabel: String {
    if cursor != nil, dates.indices.contains(end + start) { return dateLabel(dates[end + start]) }
    return range == .all && !dates.isEmpty ? "Since " + dateLabel(dates.first!) : range.detail
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 7) {
        Text(label).font(.system(size: 15, weight: .medium)).foregroundStyle(Color.labelSoft)
        if hideable {
          Button {
            library.usePrivacy.toggle()
            UserDefaults.standard.set(library.usePrivacy, forKey: "privacy")
          } label: {
            Image(systemName: hidden ? "eye.slash" : "eye").font(.system(size: 15, weight: .medium))
              .frame(width: 32, height: 26).contentShape(Rectangle())
          }.accessibilityLabel(hidden ? "Show balances" : "Hide balances").foregroundStyle(
            Color.hint)
        }
        Spacer(minLength: 3)
        if let impact {
          let day = library.current
          let move = Color.movement(day.change)
          Button(action: impact) {
            HStack(spacing: 4) {
              Text("1D").font(.system(size: 11, weight: .bold))
              Text(hidden ? percent(day.changePct) : money(day.change, signed: true))
                .font(.system(size: 13, weight: .semibold)).monospacedDigit()
              Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold))
            }.frame(height: 27).padding(.horizontal, 10)
              .background(move.opacity(0.12), in: Capsule()).foregroundStyle(move)
              .lineLimit(1).minimumScaleFactor(0.75)
          }.buttonStyle(SoftPress()).accessibilityLabel(
            "Daily impact, " + (hidden ? percent(day.changePct) : money(day.change, signed: true)))
        }
      }
      Text(hidden ? "•••••••" : money(selected))
        .font(.system(size: 46, weight: .semibold)).tracking(-1.8)
        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        .padding(.top, 1)
        .contentTransition(.numericText(value: selected))
      HStack(spacing: 7) {
        HStack(spacing: 4) {
          Image(
            systemName: delta == 0
              ? "arrow.right" : delta > 0 ? "arrow.up.right" : "arrow.down.right"
          ).font(
            .system(size: 13, weight: .bold))
          if !hidden { Text(money(abs(delta))).monospacedDigit() }
          Text(hidden ? percent(relative) : "(" + percent(relative, plus: false) + ")")
            .monospacedDigit()
        }.foregroundStyle(Color.movement(delta))
        Text(timeLabel).foregroundStyle(Color.hint)
      }.font(.system(size: 14, weight: .medium)).lineLimit(1).minimumScaleFactor(0.75).padding(
        .top, 3)
      GeometryReader { geo in
        MarketLine(values: series, color: color, focus: cursor)
          .contentShape(Rectangle())
          .simultaneousGesture(
            DragGesture(minimumDistance: 10).onChanged { gesture in
              guard
                abs(gesture.translation.width) > abs(gesture.translation.height) || cursor != nil
              else { return }
              let f = min(1, max(0, (gesture.location.x - 10) / max(1, geo.size.width - 20)))
              cursor = Int((CGFloat(max(0, series.count - 1)) * f).rounded())
            }.onEnded { _ in cursor = nil }
          )
          .accessibilityRepresentation {
            // The adjustable value is the position in the series. Only the label can contain money.
            let last = max(0, series.count - 1)
            let title =
              "Closing prices, " + timeLabel + ", " + (hidden ? "Hidden" : money(selected))
            Slider(
              value: Binding(
                get: { Double(end) },
                set: { value in
                  guard value.isFinite else { return }
                  let index = Int(min(Double(last), max(0, value.rounded())))
                  cursor = index < last ? index : nil
                }),
              in: 0...Double(max(1, last)), step: 1
            ) { Text(title) }
            .accessibilityHint("Adjust by one trading day.")
            .disabled(last == 0)
          }
      }.frame(height: height).padding(.horizontal, -9).padding(.top, 15).padding(.bottom, 10)
      HStack(spacing: 3) {
        ForEach(Window.allCases, id: \.self) { v in
          let active = range == v
          Button {
            cursor = nil
            withAnimation(.easeInOut(duration: 0.16)) { range = v }
          } label: {
            Text(v.rawValue).font(.system(size: 13, weight: .semibold)).foregroundStyle(
              active ? Color.mintGreen : Color.hint
            )
            .frame(maxWidth: .infinity, minHeight: 32)
            .background(active ? Color.mintGreen.opacity(0.115) : .clear, in: Capsule())
            .frame(minHeight: 42).contentShape(Rectangle())
          }.accessibilityAddTraits(active ? .isSelected : [])
        }
      }
    }.sensoryFeedback(.selection, trigger: cursor).sensoryFeedback(.selection, trigger: range)
  }
}
