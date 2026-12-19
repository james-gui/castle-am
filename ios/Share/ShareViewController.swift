import SwiftUI
import UniformTypeIdentifiers
import UIKit

final class ShareViewController: UIViewController {
    private let state = ShareState()
    private var loading: Progress?
    private var candidates: [(NSItemProvider, UTType)] = []
    private var imageProvider: NSItemProvider?
    private var finishing = false

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .dark
        preferredContentSize = CGSize(width: 390, height: 610)
        let child = UIHostingController(rootView: ShareCard(state: state,
            cancel: { [weak self] in self?.cancel() },
            save: { [weak self] in self?.store() }))
        addChild(child)
        child.view.frame = view.bounds
        child.view.autoresizingMask = [.flexibleHeight, .flexibleWidth]
        child.view.backgroundColor = UIColor(ShareColor.canvas)
        view.addSubview(child.view)
        child.didMove(toParent: self)

        let items = extensionContext?.inputItems as? [NSExtensionItem] ?? []
        let providers = items.flatMap { $0.attachments ?? [] }
        if let movie = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.movie.identifier) }) {
            loadFile(movie, type: .movie)
            return
        }
        let text = items.compactMap { $0.attributedContentText?.string }.joined(separator: " ")
        if let link = Reference.parse(text) {
            state.receive(link)
            return
        }

        // Social apps sometimes supply both a link and a poster image. Prefer
        // the actual link and try both URL and text representations before a still.
        imageProvider = providers.first { $0.hasItemConformingToTypeIdentifier(UTType.image.identifier) }
        for type in [UTType.url, .plainText, .text] {
            for provider in providers where provider.hasItemConformingToTypeIdentifier(type.identifier) {
                candidates.append((provider, type))
            }
        }
        findLink()
    }

    private func findLink() {
        guard !finishing else { return }
        guard !candidates.isEmpty else {
            if let provider = imageProvider { loadFile(provider, type: .image) }
            else { state.content = .failed("Share a YouTube video, Instagram Reel or TikTok link, or choose a video or screenshot from Photos.") }
            return
        }
        let (provider, type) = candidates.removeFirst()
        provider.loadItem(forTypeIdentifier: type.identifier, options: nil) { [weak self] item, _ in
            let text = (item as? URL)?.absoluteString ?? (item as? String)
                ?? (item as? NSAttributedString)?.string
                ?? (item as? Data).flatMap { String(data: $0, encoding: .utf8) } ?? ""
            let link = Reference.parse(text)
            Task { @MainActor [weak self] in
                if let link { self?.state.receive(link) }
                else { self?.findLink() }
            }
        }
    }

    private func loadFile(_ provider: NSItemProvider, type: UTType) {
        state.content = .reading(type == .movie ? "Measuring motion and color…" : "Reading your image…")
        loading = provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { [weak self] url, _ in
            guard let url else {
                Task { @MainActor [weak self] in
                    if type == .image { self?.loadImageData() }
                    else { self?.state.content = .failed(Measure.Failure.invalid.localizedDescription) }
                }
                return
            }
            // The provider removes this file as soon as the callback returns.
            let result = Result {
                try type == .movie ? Measure.sampleMovie(at: url) : Measure.sampleImage(at: url)
            }
            Task { @MainActor [weak self] in self?.state.receive(result) }
        }
    }

    private func loadImageData() {
        guard !finishing else { return }
        loading = imageProvider?.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { [weak self] data, _ in
            let result = Result {
                guard let data else { throw Measure.Failure.image }
                return try Measure.sampleImage(data: data)
            }
            Task { @MainActor [weak self] in self?.state.receive(result) }
        }
    }

    private func cancel() {
        guard !finishing else { return }
        finishing = true
        loading?.cancel()
        extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
    }

    private func store() {
        guard !finishing, let item = state.reference else { return }
        do {
            try Inbox.write(item, to: Inbox.folder())
            finishing = true
            extensionContext?.completeRequest(returningItems: nil)
        } catch {
            state.saveError = "Castle AM couldn’t reach its inbox. Try again or import directly in the app."
        }
    }
}

@MainActor
private final class ShareState: ObservableObject {
    enum Content {
        case reading(String)
        case link(String)
        case media(Measure.Sample)
        case failed(String)
    }
    enum Mode { case analyze, manual }

    @Published var content = Content.reading("Checking your reference…")
    @Published var mode: Mode?
    @Published var look = SharedLook.dimensional
    @Published var saveError: String?

    func receive(_ link: String) {
        #if CASTLE_SCREEN && CASTLE_PHONE
        mode = .manual
        #else
        mode = Reference.platform(link) == "YouTube" ? nil : .manual
        #endif
        content = .link(link)
    }

    func receive(_ result: Result<Measure.Sample, Error>) {
        switch result {
        case .success(let sample): content = .media(sample)
        case .failure(let error): content = .failed(error.localizedDescription)
        }
    }

    var canSave: Bool {
        switch content {
        case .media: true
        case .link: mode != nil
        default: false
        }
    }

    var reference: Reference? {
        switch content {
        case .media(let sample):
            return Reference(look: sample.stats.suggestedLook.rawValue, stats: sample.stats)
        case .link(let link):
            guard let mode else { return nil }
            return Reference.bookmark(link, look: mode == .analyze ? "auto" : look.rawValue)
        default:
            return nil
        }
    }
}

private enum ShareColor {
    static let canvas = Color(red: 9 / 255, green: 11 / 255, blue: 13 / 255)
    static let mint = Color(red: 100 / 255, green: 245 / 255, blue: 188 / 255)
    static let text = Color(white: 0.97)
    static let muted = Color(red: 0.65, green: 0.69, blue: 0.71)
    static let panel = Color(white: 1, opacity: 0.055)
}

/// The extension has its own bundle. Draw the same small mark as the app
/// without loading resources from the containing app or the host.
private struct ShareWordmark: View {
    var body: some View {
        HStack(spacing: 7) {
            Path { path in
                path.move(to: .zero)
                for (x, y) in [(6, 0), (6, 6), (9, 6), (9, 0), (15, 0), (15, 6),
                               (18, 6), (18, 0), (24, 0), (24, 22), (16, 22), (16, 16)] {
                    path.addLine(to: CGPoint(x: x, y: y))
                }
                path.addCurve(to: CGPoint(x: 8, y: 16), control1: CGPoint(x: 16, y: 10),
                              control2: CGPoint(x: 8, y: 10))
                path.addLine(to: CGPoint(x: 8, y: 22))
                path.addLine(to: CGPoint(x: 0, y: 22))
                path.closeSubpath()
            }
            .fill(ShareColor.mint)
            .frame(width: 24, height: 22)
            Text("Castle").font(.system(size: 25, weight: .bold)).tracking(-1)
            Text("AM").font(.system(size: 11, weight: .bold)).foregroundStyle(ShareColor.mint)
                .offset(x: -3, y: -4)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Castle AM")
    }
}

private extension SharedLook {
    var symbol: String {
        switch self {
        case .dimensional: "cube"
        case .ink: "pencil.tip"
        case .pixel: "square.grid.3x3.fill"
        case .editorial: "chart.bar.xaxis"
        }
    }

    var detail: String {
        switch self {
        case .dimensional: "Cinematic 3D"
        case .ink: "Illustration"
        case .pixel: "Pixel art"
        case .editorial: "Flat graphics"
        }
    }
}

private struct ShareCard: View {
    @ObservedObject var state: ShareState
    let cancel: () -> Void
    let save: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                ShareWordmark()
                Spacer()
                Button(action: cancel) {
                    Image(systemName: "xmark").font(.subheadline.bold())
                        .frame(width: 32, height: 32).background(ShareColor.panel, in: Circle())
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Cancel")
            }
            .padding(.leading, 22).padding(.trailing, 16).padding(.top, 10)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch state.content {
                    case .reading(let title):
                        ProgressView(title).tint(ShareColor.mint)
                            .frame(maxWidth: .infinity, minHeight: 240)
                    case .failed(let message):
                        Text("Can’t add this reference").font(.title2.bold())
                        Text(message).foregroundStyle(ShareColor.muted)
                        Button("Close", action: cancel).font(.headline).foregroundStyle(ShareColor.mint)
                    case .link(let link):
                        linkContent(link)
                    case .media(let sample):
                        mediaContent(sample)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 22).padding(.vertical, 14)
            }
            .scrollBounceBehavior(.basedOnSize)

            switch state.content {
            case .link, .media:
                if let message = state.saveError {
                    Text(message).foregroundStyle(.orange).font(.subheadline)
                        .padding(.horizontal, 22)
                }
                let ready = state.canSave
                Button(action: save) {
                    Text(state.mode == .analyze ? "Save for analysis" : "Save to inbox").font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .foregroundStyle(ready ? ShareColor.canvas : ShareColor.muted)
                        .background(ready ? ShareColor.mint : ShareColor.panel, in: Capsule())
                }
                .disabled(!ready)
                .padding(.horizontal, 22).padding(.top, 8).padding(.bottom, 18)
            default: EmptyView()
            }
        }
        .foregroundStyle(ShareColor.text)
        .buttonStyle(.plain)
        .background(ShareColor.canvas.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private func linkContent(_ link: String) -> some View {
        let platform = Reference.platform(link)
        let youtube = platform == "YouTube"
        Text("Save a reference").font(.title.bold())
        HStack(spacing: 13) {
            Image(systemName: youtube ? "play.rectangle.fill" : platform == "Instagram" ? "camera" : "music.note")
                .font(.title2).foregroundStyle(ShareColor.mint)
                .frame(width: 54, height: 54).background(ShareColor.panel, in: RoundedRectangle(cornerRadius: 13))
            VStack(alignment: .leading, spacing: 5) {
                Text(platform).font(.headline)
                Text(link.replacingOccurrences(of: "https://", with: ""))
                    .font(.caption.monospaced()).foregroundStyle(ShareColor.muted)
                    .lineLimit(2).truncationMode(.middle)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(ShareColor.panel, in: RoundedRectangle(cornerRadius: 18))
        .accessibilityElement(children: .combine)

        #if CASTLE_SCREEN && CASTLE_PHONE
        Text("Choose a look").font(.headline)
        #else
        if youtube {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) { choices }.fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 0) { choices }
            }
            if state.mode != .manual {
                Text("Use a public video. When you open Castle AM, it sends the YouTube link to Gemini for style analysis.")
                    .font(.subheadline).foregroundStyle(ShareColor.muted)
            }
        } else {
            Text("Choose a look").font(.headline)
        }
        #endif
        if state.mode == .manual {
            lookGrid
            Text("Castle saves the bookmark and your chosen look without analyzing the video. Open Castle AM to use it.")
                .font(.footnote).foregroundStyle(ShareColor.muted)
        }
    }

    @ViewBuilder private var choices: some View {
        choice(.analyze, title: "Analyze in Castle")
        choice(.manual, title: "Choose a look")
    }

    private func choice(_ mode: ShareState.Mode, title: String) -> some View {
        let selected = state.mode == mode
        return Button { state.mode = mode } label: {
            HStack(spacing: 7) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3).foregroundStyle(selected ? ShareColor.mint : ShareColor.muted)
                Text(title).font(.subheadline.weight(.semibold))
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var lookGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 9),
                                 count: typeSize.isAccessibilitySize ? 1 : 2), spacing: 9) {
            ForEach(SharedLook.allCases, id: \.self) { look in
                let selected = state.look == look
                Button { state.look = look } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Image(systemName: look.symbol)
                            Spacer()
                            if selected { Image(systemName: "checkmark") }
                        }
                        .font(.subheadline.bold())
                        .foregroundStyle(selected ? ShareColor.mint : ShareColor.muted)
                        Text(look.title).font(.subheadline.bold())
                        Text(look.detail).font(.caption).foregroundStyle(ShareColor.muted)
                    }
                    .padding(12)
                    .background(selected ? ShareColor.mint.opacity(0.08) : ShareColor.panel,
                                in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(selected ? ShareColor.mint : .clear))
                }
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    @ViewBuilder
    private func mediaContent(_ sample: Measure.Sample) -> some View {
        let stats = sample.stats
        let look = stats.suggestedLook
        let still = stats.still == true
        Text("Suggested look").font(.title.bold())
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            : AnyLayout(HStackLayout(spacing: 18))
        layout {
            Image(decorative: sample.preview, scale: 1)
                .resizable().scaledToFill().frame(width: 105, height: 160)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 8) {
                Label(look.detail, systemImage: look.symbol).font(.caption.weight(.medium))
                    .foregroundStyle(ShareColor.mint)
                Text(look.title).font(.title2.bold()).foregroundStyle(ShareColor.text)
                if let duration = sample.duration {
                    Text(Duration.seconds(duration.rounded(.up)).formatted(.time(pattern: .minuteSecond(padMinuteToLength: 1))) + " video")
                    Text(stats.change.formatted(.percent.precision(.fractionLength(0))) + " frame change")
                } else {
                    Text("Still image")
                }
                if let hex = stats.dominant, let color = UInt32(hex.dropFirst(), radix: 16) {
                    HStack(spacing: 7) {
                        Circle().fill(Color(red: Double(color >> 16) / 255,
                                            green: Double((color >> 8) & 255) / 255,
                                            blue: Double(color & 255) / 255))
                            .frame(width: 13, height: 13)
                            .overlay(Circle().stroke(.white.opacity(0.35)))
                        Text(hex).monospaced()
                    }
                }
            }
            .font(.footnote)
            .foregroundStyle(ShareColor.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(ShareColor.panel, in: RoundedRectangle(cornerRadius: 19))
        .accessibilityElement(children: .combine)
        Label("Measured on this iPhone", systemImage: "lock")
            .font(.subheadline.weight(.semibold)).foregroundStyle(ShareColor.mint)
        Text(still
             ? "Castle saves color and outline measurements. The look supplies the motion. Open Castle AM to use it."
             : "Castle saves motion, color and outline measurements. Your video stays out of the inbox. Open Castle AM to use this look.")
            .font(.subheadline).foregroundStyle(ShareColor.muted)
    }
}
