import Foundation

struct CheckError: Error, CustomStringConvertible {
    let description: String
}

func check(_ value: Bool, _ message: String, file: String = #fileID, line: Int = #line) throws {
    if !value { throw CheckError(description: "\(file):\(line) — \(message)") }
}

struct Contract: Decodable {
    struct Sample: Decodable {
        let stats: ClipStats
        let style: ReelStyle
    }
    let empty, ready: Companion.State
    let running: Job
    let status: Companion.Status
    let failure: Companion.Failure
    let reply: Companion.Reply
    let presets: [String: ReelStyle]
    let samples: [Sample]
}

func checkContract(_ data: Contract) throws {
    let empty = data.empty, state = data.ready
    try check(empty.personal == nil && empty.episodes.isEmpty && empty.job == nil, "Fresh install")
    try check(data.running.running && data.running.progress == 0 && data.running.episode == nil, "Render start")
    try check(data.status.job?.id == data.running.id && state.job?.status == "ready" &&
              state.job?.progress == 1 && state.job?.episode == "morning", "Completed job")
    try check(data.reply.ok && data.failure.code == "invalid_settings" &&
              Companion.message(data.failure) == data.failure.error, "Settings response")
    try check(state.settings.enabled && state.settings.minute == 1439 && state.settings.edition == "replay",
              "Schedule and replay selection")
    let market = Market.sample
    try check(market.replay && state.personal?.history == market.history &&
              market.impact.first?.symbol == market.lead, "Replay decode and impact ordering")
    var tie = market
    tie.holdings = Array(market.holdings.prefix(2))
    tie.holdings[0].change = -10
    tie.holdings[0].value = 100
    tie.holdings[1].change = 10
    tie.holdings[1].value = 120
    try check(tie.impact.first?.symbol == tie.holdings[1].symbol, "Break equal moves by holding value")

    let episodes = Episode.included
    try check(episodes.count == 4 && Set(episodes.map(\.id)) == Set(state.episodes.map(\.id)),
              "Bundled and companion libraries disagree")
    try check(episodes.map(\.duration) == episodes.map(\.duration).sorted(by: >), "Longest replay first")
    for item in episodes {
        try check(item.bundledFolder != nil && item.label == "Replay", "Local replay \(item.id)")
        try check(item.style == .preset(item.style.look), "Preset for \(item.id)")
        var end = 0.0
        for chapter in item.chapters {
            try check(abs(chapter.at - end) < 1e-6 && chapter.duration > 0,
                      "\(item.id) gap or overlap at \(chapter.title)")
            end = chapter.at + chapter.duration
        }
        try check(abs(end - item.duration) < 1e-6 && item.watchTime == timeText(ceil(end)),
                  "\(item.id) chapter coverage and displayed runtime")
        try check(item.sources.count == 1 && item.sources.first?.symbol == market.lead,
                  "\(item.id) repeated disclosure should appear once")
    }
}

func checkMix() throws {
    func reference(_ look: SharedLook) -> Inspiration {
        Inspiration(name: look.title, source: "local", summary: "", style: .preset(look))
    }
    let pixel = reference(.pixel), ink = reference(.ink)
    var newerInk = reference(.ink)
    newerInk.style.palette[0] = "#AAFFCC"
    newerInk.style.pace = 1.15
    var failed = reference(.editorial)
    failed.failed = true
    var disabled = reference(.editorial)
    disabled.enabled = false
    try check([Inspiration]().combined == nil && [failed, disabled].combined == nil, "No active references")
    try check([pixel, ink, newerInk, reference(.pixel)].combined?.look == .pixel, "Newest wins equal weights")
    var mix = [failed, disabled, pixel, newerInk, ink, reference(.editorial), reference(.dimensional)]
    var expected = newerInk.style
    expected.texture = "clean" // Pixel + editorial tie two ink votes. Pixel is newer.
    expected.pace = 1.06 // The unweighted average would round to 1.05.
    try check(mix.combined == expected, "Independent weighted votes and most recent matching palette")
    mix.append(reference(.pixel))
    try check(mix.combined == expected, "Ignore sixth active reference")
    mix[3].enabled = false
    try check(mix.combined?.look == .pixel, "Disabling a clip brings the next one into the mix")
    mix[3].enabled = true
    let saved = try JSONDecoder().decode([Inspiration].self, from: JSONEncoder().encode(mix))
    try check(saved.combined == expected && saved[0].failed && !saved[1].enabled, "Persisted blend")
}

func checkStyles(_ contract: Contract) throws {
    var requests = [Options()]
    for look in SharedLook.allCases {
        let preset = ReelStyle.preset(look)
        try check(contract.presets[look.rawValue] == preset, "Companion preset \(look.title)")
        for voice in ["heart", "michael"] {
            for music in [true, false] {
                requests.append(Options(edition: "replay", style: preset, voice: voice, music: music,
                                        length: "quick", direct: false, enabled: true, minute: 0))
            }
        }
    }
    for sample in contract.samples {
        let measured = ReelStyle(measurement: sample.stats)
        try check(measured == sample.style, "Companion style for \(sample.stats.dominant ?? "default")")
        requests.append(Options(style: measured))
    }
    let broken = ClipStats(change: 0, warm: 0, cool: 0, chroma: 0, dominant: "#xyz", still: true)
    try check(ReelStyle(measurement: broken) == .preset(.editorial), "Malformed swatch keeps preset colors")
    try JSONEncoder().encode(requests).write(to: URL(fileURLWithPath: "requests.json"))
}

func checkLabels() throws {
    try check(money(-1234.5) == "−$1,234.50" && money(5, signed: true) == "+$5.00", "Signed USD")
    try check(money(-0.0, signed: true) == "$0.00" && percent(-0.0) == "0.00%", "No negative zero")
    try check(percent(1.234) == "+1.23%" && percent(-0.001) == "−<0.01%" &&
              percent(0.001, plus: false) == "<0.01%", "Show direction and very small changes")
    try check(timeText(65.9) == "1:05" && timeText(-2) == "0:00" && timeText(.nan) == "0:00",
              "Elapsed clock formatting")
    try check(dateLabel("2025-10-31T22:00:00Z") == "Oct 31, 2025" &&
              dateLabel("2025-11-01T00:05:00Z") == "Oct 31, 2025" &&
              dateLabel("2025-11-01T00:05:00.123Z") == "Oct 31, 2025" &&
              dateLabel("2025-10-31", year: false) == "Oct 31", "Trading day and publication labels")
}

do {
    let contract = try JSONDecoder().decode(Contract.self, from: Data(contentsOf: URL(fileURLWithPath: "contracts.json")))
    try checkContract(contract)
    try checkMix()
    try checkStyles(contract)
    try checkLabels()
    print("Native JSON, chapters, sources, reference mixing, colors and display labels passed.")
    for reel in Episode.included { try await checkMedia(reel) }
} catch {
    FileHandle.standardError.write(Data("Native checks failed: \(error)\n".utf8))
    exit(1)
}
