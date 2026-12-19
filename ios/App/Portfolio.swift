import SwiftUI

struct Emblem: View {
  let symbol: String
  var side: CGFloat = 40
  var body: some View {
    ZStack {
      Circle().fill(background)
      switch symbol {
      case "AAPL":
        Image(systemName: "apple.logo").font(.system(size: side * 0.57)).foregroundStyle(
          Color.black
        ).offset(y: -1)
      case "AMZN":
        Text("a").font(.system(size: side * 0.68, weight: .bold, design: .serif)).foregroundStyle(
          Color.white
        ).offset(y: -side * 0.10)
        Canvas { c, r in
          var path = Path()
          path.move(to: .init(x: r.width * 0.24, y: r.height * 0.68))
          path.addQuadCurve(
            to: .init(x: r.width * 0.76, y: r.height * 0.67),
            control: .init(x: r.width * 0.5, y: r.height * 0.89))
          path.addLine(to: .init(x: r.width * 0.69, y: r.height * 0.67))
          c.stroke(
            path, with: .color(.orange),
            style: .init(lineWidth: r.width / 23, lineCap: .round, lineJoin: .round))
        }
      case "MSFT":
        Grid(horizontalSpacing: side * 0.035, verticalSpacing: side * 0.035) {
          GridRow {
            Color(hex: "F25022")
            Color(hex: "7FBA00")
          }
          GridRow {
            Color(hex: "00A4EF")
            Color(hex: "FFB900")
          }
        }.frame(width: side * 0.51, height: side * 0.51)
      case "GOOGL":
        Canvas { ctx, r in
          let middle = CGPoint(x: r.width / 2, y: r.height / 2)
          let weight = side * 0.118
          let parts: [(Double, Double, String)] = [
            (40, 145, "34A853"), (145, 210, "FBBC05"), (210, 315, "EA4335"), (0, 41, "4285F4"),
          ]
          for (a, b, color) in parts {
            var p = Path()
            p.addArc(
              center: middle, radius: side * 0.214, startAngle: .degrees(a), endAngle: .degrees(b),
              clockwise: false)
            ctx.stroke(p, with: .color(Color(hex: color)), lineWidth: weight)
          }
          ctx.fill(
            Path(.init(x: side * 0.5, y: side * 0.46, width: side * 0.272, height: weight)),
            with: .color(Color(hex: "4285F4")))
        }
      case "META":
        Image(systemName: "infinity").font(.system(size: side * 0.5, weight: .bold))
          .foregroundStyle(Color(hex: "0877FD"))
      case "NVDA":
        Canvas { ctx, r in
          func pt(_ a: Double, _ b: Double) -> CGPoint { .init(x: a * r.width, y: b * r.height) }
          var p = Path()
          p.move(to: pt(0.82, 0.38))
          p.addQuadCurve(to: pt(0.16, 0.48), control: pt(0.44, 0.15))
          p.addQuadCurve(to: pt(0.81, 0.6), control: pt(0.44, 0.88))
          p.addLine(to: pt(0.72, 0.5))
          p.addQuadCurve(to: pt(0.36, 0.49), control: pt(0.58, 0.29))
          p.addQuadCurve(to: pt(0.59, 0.53), control: pt(0.5, 0.66))
          ctx.stroke(
            p, with: .color(.black), style: .init(lineWidth: side * 0.062, lineCap: .square))
        }
      case "TSLA":
        Canvas { ctx, r in
          let n = r.width / 100
          var p = Path()
          p.move(to: .init(x: 20, y: 28))
          p.addQuadCurve(to: .init(x: 80, y: 28), control: .init(x: 50, y: 17))
          ctx.stroke(p.applying(.init(scaleX: n, y: n)), with: .color(.white), lineWidth: 3 * n)
          p = Path()
          p.move(to: .init(x: 21, y: 32))
          for (x, y) in [
            (45, 28), (50, 34), (55, 28), (79, 32), (70, 41), (58, 37), (50, 82), (42, 37),
            (30, 41),
          ] {
            p.addLine(to: .init(x: x, y: y))
          }
          p.closeSubpath()
          ctx.fill(p.applying(.init(scaleX: n, y: n)), with: .color(.white))
        }
      case "JPM":
        Text("J.P.").font(.system(size: side * 0.41, weight: .bold, design: .serif))
          .foregroundStyle(.white)
      default: Text(symbol.prefix(1)).font(.headline)
      }
    }.frame(width: side, height: side).clipShape(Circle()).accessibilityHidden(true)
  }
  var background: Color {
    switch symbol {
    case "AMZN": Color(hex: "223248")
    case "NVDA": Color(hex: "92CF25")
    case "TSLA": Color(hex: "D71E2C")
    case "JPM": Color(hex: "234B76")
    default: .white
    }
  }
}

struct Portfolio: View {
  @EnvironmentObject private var library: Library
  @State private var detail: Holding?
  @State private var showImpact = false
  @State private var jump: (Episode, Double)?
  @State private var edition = false
  @State private var sort: Order = .impact
  @State private var redirect = false
  #if CASTLE_SCREEN
  @ObservedObject private var health = FocusStatus.shared
  private var redirectOn: Bool { health.enabled && !health.needsSetup }
  private var redirectLabel: String { health.label }
  private var morningDue: Bool { health.saved?.active == true }
  #else
  @State private var redirectOn = false
  private var redirectLabel: String { redirectOn ? "On" : "Off" }
  private var morningDue: Bool { false }
  #endif
  enum Order: String, CaseIterable {
    case impact = "Daily impact"
    case value = "Position value"
    case symbol = "Ticker A–Z"
  }
  var book: Market { library.current }
  private var editionLabel: String {
    if book.replay { return "Replay" }
    return library.personalIsSaved ? "Saved" : "Close"
  }
  var holdings: [Holding] {
    switch sort {
    case .impact: book.impact
    case .value: book.holdings.sorted { $0.value > $1.value }
    case .symbol: book.holdings.sorted { $0.symbol < $1.symbol }
    }
  }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        HStack {
          Wordmark()
          Spacer()
          Button {
            edition = true
          } label: {
            HStack(spacing: 6) {
              if library.refreshing {
                ProgressView().controlSize(.small)
              } else {
                Circle().fill(book.replay || library.personalIsSaved ? Color.orange : Color.mintGreen)
                  .frame(width: 6, height: 6)
              }
              Text(editionLabel + " · " + dateLabel(book.asOf, year: false))
                .font(.system(size: 13, weight: .medium))
              Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
            }.padding(.horizontal, 11).frame(height: 33).background(Color.panel, in: Capsule())
              .frame(minHeight: 44)
          }.buttonStyle(SoftPress())
            .accessibilityLabel("Market data, " + editionLabel + ", " + dateLabel(book.asOf))
          RoundAction(
            MorningVisit.preferenceTitle, redirectOn ? "sunrise.fill" : "sunrise",
            selected: redirectOn, size: 34
          ) { redirect = true }
          .accessibilityValue(redirectLabel)
        }.padding(.trailing, -5)
          .padding(.top, 6)
        Balance(
          label: "Simulated portfolio", dates: book.dates, values: book.history, hideable: true,
          impact: { showImpact = true }
        )
        .id(book.asOf).padding(.top, 19)
        BriefCard(item: library.preferred, book: book, morningDue: morningDue)
          .padding(.top, 17)
        HStack(spacing: 8) {
          Heading("Holdings")
          Text("\(book.holdings.count)").font(.system(size: 12, weight: .medium)).foregroundStyle(
            Color.labelSoft
          )
          .frame(width: 22, height: 22).background(Color.raised, in: Circle())
          Spacer()
          Menu {
            Picker("Order", selection: $sort) {
              ForEach(Order.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
          } label: {
            HStack(spacing: 6) {
              Text(sort.rawValue)
              Image(systemName: "arrow.up.arrow.down").font(.system(size: 12, weight: .medium))
            }.font(.system(size: 13, weight: .medium)).foregroundStyle(Color.labelSoft).frame(
              minHeight: 44)
          }.tint(.white)
        }.padding(.top, 17)
        ForEach(holdings) { asset in
          Button {
            detail = asset
          } label: {
            HStack(spacing: 12) {
              Emblem(symbol: asset.symbol)
              VStack(alignment: .leading, spacing: 4) {
                Text(asset.symbol).font(.system(size: 16, weight: .semibold))
                Text(library.usePrivacy ? asset.name : "\(asset.shares) shares").font(
                  .system(size: 13)
                ).foregroundStyle(Color.hint).lineLimit(1)
              }.frame(minWidth: 72, alignment: .leading)
              Spacer(minLength: 0)
              let values = Array(asset.history.suffix(23))
              MarketLine(
                values: values, color: .movement((values.last ?? 0) - (values.first ?? 0)),
                small: true
              )
              .frame(width: 65, height: 30).accessibilityHidden(true)
              Spacer(minLength: 0)
              VStack(alignment: .trailing, spacing: 4) {
                Text(library.usePrivacy ? "••••••" : money(asset.value)).font(
                  .system(size: 16, weight: .medium))
                Text(
                  library.usePrivacy ? percent(asset.changePct) : money(asset.change, signed: true)
                ).font(.system(size: 14, weight: .medium)).foregroundStyle(
                  Color.movement(asset.change))
              }.monospacedDigit().frame(minWidth: 87, alignment: .trailing)
            }.padding(.vertical, 14).contentShape(Rectangle())
          }.buttonStyle(SoftPress())
          Hairline()
        }
        SmallNote(
          "Eight simulated positions · USD\nDaily changes through " + dateLabel(book.asOf)
            + ". The small charts show the past 23 closes."
        ).padding(.top, 14)
        if !book.replay && library.personalIsSaved {
          SmallNote(library.marketCheckSummary).padding(.top, 10)
        }
      }.padding(.horizontal, 20).padding(.bottom, 32)
    }.scrollIndicators(.hidden)
      .refreshable {
        await library.sync()
        if !book.replay && library.connected {
          if let error = await library.refreshPrices() {
            library.announce(error)
          } else {
            library.announce(
              library.refreshing ? "Checking prices and news" : library.marketCheckSummary)
          }
        }
      }
      .sheet(
        isPresented: $showImpact,
        onDismiss: {
          guard let (episode, time) = jump else { return }
          jump = nil
          Task { await library.play(episode, from: time) }
        }
      ) {
        ImpactSheet(book: book, film: library.preferred) { item, time in
          jump = (item, time)
          showImpact = false
        }.castleSheet()
      }
      .sheet(item: $detail) { holding in PositionSheet(asset: holding, book: book).castleSheet() }
      .sheet(isPresented: $edition) { EditionSheet().castleSheet() }
      .onAppear { refreshRedirect() }
      .sheet(isPresented: $redirect, onDismiss: refreshRedirect) {
        MorningRedirectSettings().castleSheet()
      }
  }

  private func refreshRedirect() {
    #if CASTLE_SCREEN
    health.refresh()
    #else
    redirectOn = (try? MorningGate.device.load().enabled) == true
    #endif
  }
}

struct BriefCard: View {
  @EnvironmentObject private var library: Library
  @Environment(\.scenePhase) private var phase
  @State private var pending: MorningPass?
  let item: Episode?
  let book: Market
  var expanded = false
  var morningDue = false

  // Keep the library browsable and never put one edition's checkpoint on another.
  private var canStartMorning: Bool { morningDue && item != nil && pending?.filmID == nil }
  private var matching: MorningPass? {
    guard let item, pending?.filmID == item.id else { return nil }
    return pending
  }
  private var saved: Double {
    if let matching { return matching.seconds }
    guard expanded, let item else { return 0 }
    return library.savedTimes[item.id] ?? 0
  }
  private var label: String {
    guard let item else { return "Create a reel" }
    if matching != nil {
      return "Resume morning reel. " + item.displayTitle + ". "
        + timeText(ceil(max(0, item.duration - saved))) + " left"
    }
    if canStartMorning { return "Watch morning reel. " + item.displayTitle + ". " + item.watchTime }
    if !expanded { return "Play brief. " + item.displayTitle + ". " + item.watchTime }
    return (saved > 0 ? "Resume " : "Play ") + item.displayTitle + ", " + item.watchTime
  }
  private func refresh() {
    pending = try? MorningGate.device.pending()
  }
  private func resume(_ pass: MorningPass) {
    Task {
      await library.resumeFromCard(pass)
      if library.visit == nil { refresh() }
    }
  }

  private func play() {
    if let matching { resume(matching); return }
    guard let item else { library.makingReel = true; return }
    Task {
      #if CASTLE_SCREEN
      if canStartMorning {
        guard library.visit == nil, library.playback == nil, !library.deliveryPending else { return }
        do {
          if let entry = try FocusLedger.shared?.startHere() {
            await library.beginVisit(MorningVisit(destination: .previous, pass: entry.pass, inApp: true))
            return
          }
          // The window might have closed since the card was drawn.
          FocusStatus.shared.refresh()
        } catch {
          library.announce("Couldn’t start Morning focus. Check your settings and try again.")
          return
        }
      }
      #endif
      await library.play(item, from: saved)
    }
  }

  var body: some View {
    VStack(spacing: 8) {
      Button(action: play) {
        BriefPoster(
          item: item, market: book, expanded: expanded, saved: saved,
          waiting: library.pendingPlay != nil && (!expanded || library.pendingPlay == item?.id),
          morning: matching != nil || canStartMorning)
      }.buttonStyle(SoftPress()).accessibilityLabel(label)
      if !expanded, matching == nil, let pending, pending.filmID != nil {
        // A later market update can change the hero while the earlier reel
        // still owns the checkpoint. Do not put its time on the new cover.
        Button { resume(pending) } label: {
          Label("Resume earlier morning reel", systemImage: "play.circle")
            .font(.subheadline.weight(.medium)).frame(minHeight: 44)
        }
      }
    }
    .onChange(of: phase, initial: true) { _, state in if state == .active { refresh() } }
    .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in refresh() }
  }
}

struct PositionSheet: View {
  @EnvironmentObject private var library: Library
  let asset: Holding
  let book: Market
  var articles: [Article] { book.news.filter { $0.symbol == asset.symbol } }
  var body: some View {
    VStack(spacing: 0) {
      SheetTop(asset.symbol)
      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          HStack {
            Emblem(symbol: asset.symbol, side: 44)
            Spacer()
            Text(dateLabel(book.asOf)).font(.subheadline).foregroundStyle(Color.hint)
          }
          Balance(
            label: asset.name + " · USD", dates: book.dates, values: asset.history, height: 134)
          Heading("Your position")
          VStack(spacing: 13) {
            position("Market value", money(asset.value))
            position("Shares", String(asset.shares))
            position("Portfolio weight", percent(asset.weight, plus: false))
            Hairline()
            position(
              "Daily impact", money(asset.change, signed: true), color: .movement(asset.change))
            position(
              "Stock change", percent(asset.changePct), color: .movement(asset.changePct),
              hide: false)
          }.padding(17).tile()
          if !articles.isEmpty {
            Heading("In the news")
            ForEach(articles) { SourceRow(item: $0) }
          }
          SmallNote(
            "Simulated holding. Market value equals your share count multiplied by the closing price. Daily impact uses the change since "
              + dateLabel(book.previousDate) + ".")
        }.padding(.horizontal, 20).padding(.bottom, 30)
      }
    }
  }
  func position(_ name: String, _ value: String, color: Color = .white, hide: Bool = true)
    -> some View
  {
    HStack {
      Text(name).foregroundStyle(Color.labelSoft)
      Spacer()
      Text(library.usePrivacy && hide ? "••••" : value).fontWeight(.medium).monospacedDigit()
        .foregroundStyle(color)
    }.font(.system(size: 15))
  }
}
private struct ImpactSheet: View {
  @EnvironmentObject private var library: Library
  let book: Market
  let film: Episode?
  var choose: (Episode, Double) -> Void
  @State private var selected: String?
  var holding: Holding? { book.impact.first { $0.symbol == selected } ?? book.impact.first }
  var hidden: Bool { library.usePrivacy }
  var body: some View {
    VStack(spacing: 0) {
      SheetTop("Daily impact")
      ScrollView {
        VStack(alignment: .leading, spacing: 17) {
          VStack(alignment: .leading, spacing: 5) {
            Text(dateLabel(book.previousDate, year: false) + " – " + dateLabel(book.asOf)).font(
              .subheadline
            ).foregroundStyle(Color.labelSoft)
            Text(hidden ? percent(book.changePct) : money(book.change, signed: true))
              .font(.system(size: 38, weight: .semibold)).monospacedDigit().tracking(-1.3)
              .foregroundStyle(Color.movement(book.change))
            let count = book.holdings.filter { $0.change > 0 }.count
            Text("\(count) of \(book.holdings.count) positions rose").font(.subheadline)
              .foregroundStyle(Color.labelSoft)
          }
          if let stock = holding {
            VStack(alignment: .leading, spacing: 14) {
              HStack(spacing: 12) {
                Emblem(symbol: stock.symbol, side: 37)
                VStack(alignment: .leading, spacing: 4) {
                  Text(stock.name).font(.system(size: 16, weight: .semibold))
                  Text(
                    hidden
                      ? "Daily price change"
                      : String(stock.shares) + " shares × "
                        + money(stock.price - stock.previousPrice, signed: true)
                  )
                  .font(.system(size: 13)).foregroundStyle(Color.labelSoft)
                }
                Spacer()
                Text(hidden ? percent(stock.changePct) : money(stock.change, signed: true)).font(
                  .system(size: 18, weight: .semibold)
                ).monospacedDigit().foregroundStyle(Color.movement(stock.change))
              }
              Hairline()
              let remainder = book.change - stock.change
              HStack {
                Text("Other \(book.holdings.count-1) combined").foregroundStyle(Color.labelSoft)
                Spacer()
                Text(hidden ? "••••" : money(abs(remainder) < 0.005 ? 0 : remainder, signed: true))
                  .monospacedDigit().foregroundStyle(Color.movement(remainder))
              }.font(.system(size: 15, weight: .medium))
              if let film,
                let chapter = film.chapters.first(where: {
                  $0.symbol == stock.symbol && ["lead", "second"].contains($0.id)
                })
              {
                Button {
                  choose(film, chapter.at)
                } label: {
                  HStack(spacing: 7) {
                    Image(systemName: "play.fill").font(.system(size: 11))
                    Text("Watch " + stock.name)
                    Spacer()
                    Text(timeText(chapter.at)).monospacedDigit()
                  }.foregroundStyle(Color.mintGreen).font(.subheadline.weight(.semibold)).frame(
                    minHeight: 30
                  ).contentShape(Rectangle())
                }.buttonStyle(SoftPress())
              }
            }.padding(15).tile(17).animation(.easeOut(duration: 0.16), value: selected)
          }
          Text("Contribution to the close").font(.system(size: 18, weight: .semibold))
          VStack(spacing: 1) {
            ForEach(book.impact) { stock in
              let current = stock.symbol == holding?.symbol
              let color = Color.movement(stock.change)
              Button {
                selected = stock.symbol
              } label: {
                HStack(spacing: 8) {
                  Text(stock.symbol).font(.system(size: 13, weight: .semibold)).frame(
                    width: 55, alignment: .leading)
                  GeometryReader { geo in
                    let maxMove = max(0.01, abs(book.impact.first?.change ?? 1))
                    let mid = geo.size.width / 2
                    let span =
                      stock.change == 0 ? 0 : max(2, (mid - 1) * abs(stock.change) / maxMove)
                    ZStack(alignment: .leading) {
                      Capsule().fill(Color.line).frame(height: 1)
                      Capsule().fill(color).frame(width: span, height: 8).offset(
                        x: stock.change < 0 ? mid - span : mid)
                      Rectangle().fill(Color.hint.opacity(0.65)).frame(width: 1, height: 19).offset(
                        x: mid)
                    }.frame(height: 30)
                  }.frame(height: 30)
                  Text(hidden ? "••••" : money(stock.change, signed: true)).font(
                    .system(size: 13, weight: .medium)
                  ).monospacedDigit().foregroundStyle(color)
                    .frame(minWidth: 75, alignment: .trailing)
                }.padding(.horizontal, 11).frame(height: 44)
                  .background(current ? Color.raised : .clear, in: .rect(cornerRadius: 12))
                  .contentShape(Rectangle())
              }.buttonStyle(SoftPress()).accessibilityAddTraits(current ? .isSelected : [])
            }
          }
          SmallNote(
            "Tap a stock to compare it with the others. Castle ranks positions by dollars gained or lost. A big percentage move on a small holding may have little effect."
          )
        }.padding(.horizontal, 20).padding(.top, 3).padding(.bottom, 25)
      }
    }.sensoryFeedback(.selection, trigger: selected)
  }
}
