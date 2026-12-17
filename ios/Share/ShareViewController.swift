import SwiftUI
import UniformTypeIdentifiers
import UIKit

final class ShareViewController: UIViewController {
    private let state = ShareState()

    override func viewDidLoad() {
        super.viewDidLoad()
        let child = UIHostingController(rootView: ShareCard(state: state,
            cancel: { [weak self] in
                self?.extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
            },
            save: { [weak self] in self?.store() }))
        addChild(child)
        child.view.frame = view.bounds
        child.view.autoresizingMask = [.flexibleHeight, .flexibleWidth]
        view.addSubview(child.view)
        child.didMove(toParent: self)
        preferredContentSize = CGSize(width: 390, height: 400)
        let items = extensionContext?.inputItems as? [NSExtensionItem] ?? []
        let providers = items.flatMap { $0.attachments ?? [] }
        if let movie = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.movie.identifier) }) {
            movie.loadFileRepresentation(forTypeIdentifier: UTType.movie.identifier) { [weak self] url, error in
                do {
                    guard let url else { throw error ?? Measure.Failure.invalid }
                    let stats = try Measure.movie(at: url)
                    DispatchQueue.main.async { self?.state.stats = stats }
                } catch {
                    let message = error.localizedDescription
                    DispatchQueue.main.async { self?.state.error = message }
                }
            }
            return
        }
        let text = items.compactMap { $0.attributedContentText?.string }.joined(separator: " ")
        if let link = Reference.instagram(text) { state.link = link; return }
        findLink(providers)
    }

    private func findLink(_ providers: [NSItemProvider]) {
        guard let provider = providers.first else {
            state.error = "Share an Instagram Reel link or one video from Photos or Files."
            return
        }
        let rest = Array(providers.dropFirst())
        let types = [UTType.url.identifier, UTType.plainText.identifier]
        guard let type = types.first(where: { provider.hasItemConformingToTypeIdentifier($0) }) else {
            findLink(rest)
            return
        }
        provider.loadItem(forTypeIdentifier: type, options: nil) { [weak self] item, _ in
            let text = (item as? URL)?.absoluteString ?? (item as? String)
                ?? (item as? Data).flatMap { String(data: $0, encoding: .utf8) } ?? ""
            let link = Reference.instagram(text)
            DispatchQueue.main.async {
                if let link { self?.state.link = link }
                else { self?.findLink(rest) }
            }
        }
    }

    private func store() {
        guard state.link != nil || state.stats != nil else { return }
        do {
            let item = Reference(link: state.link, look: state.look, stats: state.stats)
            try Inbox.write(item, to: Inbox.folder())
            extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
        } catch {
            state.error = error.localizedDescription
        }
    }
}

final class ShareState: ObservableObject {
    @Published var link: String?
    @Published var stats: ClipStats?
    @Published var error: String?
    @Published var look = "rush"
}

struct ShareCard: View {
    @ObservedObject var state: ShareState
    let cancel: () -> Void
    let save: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Label("Castle AM", systemImage: "square.stack.3d.up.fill").bold()
                    Spacer()
                    Button("Cancel", action: cancel)
                }
                Text("Add to Reel inbox").font(.title.bold())
                if let message = state.error {
                    Text(message).foregroundStyle(.red)
                } else if state.link != nil {
                    Text("Instagram shared a link. Which style should your update borrow?")
                    Picker("Edit style", selection: $state.look) {
                        Text("Fast cuts").tag("rush")
                        Text("Slow glow").tag("dusk")
                        Text("Cool beats").tag("ice")
                    }.pickerStyle(.segmented)
                } else if let stats = state.stats {
                    Text("Sampled motion and color · \(Int((stats.change * 100).rounded()))% average frame change")
                    Text("Only the measurements are saved. Share clips you have permission to use.")
                        .font(.subheadline)
                } else {
                    ProgressView("Checking your reel…")
                }
                Text("Open Castle AM after saving to watch your remix.").foregroundStyle(.secondary)
                Button(action: save) {
                    Text("Save to inbox").bold().frame(maxWidth: .infinity).padding(.vertical, 6)
                }.buttonStyle(.borderedProminent).tint(.indigo)
                    .disabled(state.error != nil || (state.link == nil && state.stats == nil))
            }.padding(24)
        }
    }
}
