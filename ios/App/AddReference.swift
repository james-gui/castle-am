import CoreTransferable
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

private struct ReceivedMedia: Transferable {
  var file: URL
  var still: Bool
  static var transferRepresentation: some TransferRepresentation {
    FileRepresentation(importedContentType: .movie) { try copy($0.file, still: false) }
    FileRepresentation(importedContentType: .image) { try copy($0.file, still: true) }
  }
  static func copy(_ url: URL, still: Bool) throws -> Self {
    guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
      size <= 150 * 1024 * 1024
    else {
      throw Measure.Failure.tooLarge
    }
    let target = URL.temporaryDirectory.appending(path: "incoming-" + UUID().uuidString)
      .appendingPathExtension(url.pathExtension)
    try FileManager.default.copyItem(at: url, to: target)
    return Self(file: target, still: still)
  }
}

struct AddReference: View {
  @EnvironmentObject private var library: Library
  @Environment(\.dismiss) private var dismiss
  @State private var text = ""
  @State private var name = ""
  @State private var message = ""
  @State private var selected: PhotosPickerItem?
  @State private var files = false
  @State private var progress = ""
  @State private var draft: Inspiration?
  @State private var open = false
  @State private var deleting = false
  @State private var preview: UIImage?
  @State private var editingStyle = false
  @State private var manual: SharedLook?
  @FocusState private var editing: Bool
  let existing: Inspiration?
  init(existing: Inspiration? = nil) {
    self.existing = existing
    _draft = State(initialValue: existing)
    _text = State(initialValue: existing?.link ?? "")
    _name = State(initialValue: existing?.name ?? "")
    _message = State(initialValue: existing?.failed == true ? existing!.summary : "")
  }
  var address: String? { Reference.parse(text) }
  var source: String { address.map(Reference.platform) ?? "" }
  var busy: Bool { !progress.isEmpty }
  var body: some View {
    VStack(spacing: 0) {
      SheetTop(existing == nil ? "Add a reference" : "Your reference")
      ScrollView {
        VStack(alignment: .leading, spacing: 18) {
          if let draft, !draft.failed {
            profile(draft)
          }
          if busy {
            HStack(spacing: 12) {
              ProgressView().tint(Color.mintGreen)
              Text(progress).font(.subheadline)
            }.frame(maxWidth: .infinity, minHeight: 58).tile(14)
          } else {
            if !message.isEmpty {
              HStack(alignment: .top, spacing: 10) {
                Image(systemName: "info.circle").foregroundStyle(Color.orange)
                Text(message).font(.subheadline).lineSpacing(3)
              }.padding(14).frame(maxWidth: .infinity, alignment: .leading).tile(15)
            }
            if draft == nil || draft?.failed == true || draft?.link != nil {
              linkForm
            }
            if draft == nil || address != nil || draft?.failed == true {
              attachments
            }
            if existing != nil {
              Button(role: .destructive) {
                deleting = true
              } label: {
                Label("Remove reference", systemImage: "trash").font(
                  .system(size: 15, weight: .medium)
                )
                .foregroundStyle(Color.loss).frame(maxWidth: .infinity, minHeight: 44)
              }
            }
          }
        }.padding(.horizontal, 20).padding(.bottom, 28).padding(.top, 10)
      }.scrollDismissesKeyboard(.interactively)
    }.interactiveDismissDisabled(busy)
      .sheet(isPresented: $editingStyle) {
        if let item = draft {
          AdjustLook(style: item.style) { result in
            guard result != item.style else { return }
            draft?.source = item.provider == "Still" ? "adjustedImage" : "adjusted"
            draft?.style = result
            draft?.summary = result.description
          }.castleSheet()
        }
      }
      .fileImporter(isPresented: $files, allowedContentTypes: [.movie, .image]) { result in
        switch result {
        case .failure(let error):
          if (error as? CocoaError)?.code != .userCancelled {
            message = "Couldn’t read that file. Try a local video or photo."
          }
        case .success(let url):
          Task {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            await process(
              url,
              still: (try? url.resourceValues(forKeys: [.contentTypeKey]).contentType?.conforms(
                to: .image)) == true)
          }
        }
      }
      .onChange(of: selected) { _, item in
        guard let item else { return }
        Task {
          progress = "Reading media…"
          defer {
            selected = nil
            progress = ""
          }
          do {
            guard let incoming = try await item.loadTransferable(type: ReceivedMedia.self) else {
              throw Measure.Failure.invalid
            }
            defer { try? FileManager.default.removeItem(at: incoming.file) }
            await process(incoming.file, still: incoming.still)
          } catch { report(error) }
        }
      }
      .confirmationDialog(
        "Remove this reference from Castle?", isPresented: $deleting, titleVisibility: .visible
      ) {
        Button("Remove reference", role: .destructive) {
          if let existing { library.erase(existing.id) }
          dismiss()
        }
        Button("Cancel", role: .cancel) {}
      }
      .sheet(isPresented: $open) {
        if let address, let url = URL(string: address) { WebSource(url: url).ignoresSafeArea() }
      }
  }
  @ViewBuilder var linkForm: some View {
    VStack(alignment: .leading, spacing: 12) {
      if existing == nil && draft == nil {
        Text("Paste a video link").font(.system(size: 17, weight: .semibold))
        HStack(spacing: 8) {
          Image(systemName: "link").foregroundStyle(Color.hint)
          TextField("YouTube, Instagram or TikTok", text: $text)
            .keyboardType(.URL).autocorrectionDisabled().textInputAutocapitalization(.never)
            .submitLabel(.done)
            .onSubmit { editing = false }.focused($editing).font(.system(size: 15))
            .onChange(of: text) { _, _ in
              manual = nil
              message = ""
            }
          if !text.isEmpty {
            Button {
              text = ""
            } label: {
              Image(systemName: "xmark.circle.fill").foregroundStyle(Color.hint)
            }.accessibilityLabel("Clear link")
          }
        }.padding(.horizontal, 14).frame(height: 52).tile(15)
      }
      if let address {
        Button {
          editing = false
          open = true
        } label: {
          HStack {
            Label("Watch on " + source, systemImage: "arrow.up.right.square").font(
              .subheadline.weight(.medium))
            Spacer()
          }.foregroundStyle(Color.mintGreen)
        }
        if source == "YouTube" && library.connected {
          Button {
            editing = false
            analyze(address)
          } label: {
            Label(
              draft?.failed == true ? "Retry YouTube analysis" : "Analyze with Gemini",
              systemImage: "wand.and.stars")
          }.buttonStyle(ActionStyle(filled: draft == nil))
          SmallNote(
            "This sends the public YouTube link to Gemini for style analysis. Only style notes are saved with your link."
          )
        } else {
          SmallNote(
            "Castle can save " + source
              + " links. Choose a style yourself or attach a video to measure the motion.")
        }
        Menu {
          ForEach(SharedLook.allCases, id: \.rawValue) { look in
            Button(look.title) {
              let item = Inspiration(
                id: existing?.id ?? UUID().uuidString, name: source + " reference", link: address,
                source: "manual", summary: "You chose this look for the saved link.",
                style: .preset(look))
              manual = look
              draft = item
              name = item.name
              preview = nil
              message = ""
              editing = false
            }
          }
        } label: {
          HStack {
            Text(manual?.title ?? "Choose a look manually").font(
              .system(size: 15, weight: .semibold))
            Spacer()
            Image(systemName: "chevron.up.chevron.down").font(.subheadline)
          }.padding(.horizontal, 16).frame(height: 49).tile(15).foregroundStyle(.white)
        }
        if draft?.failed == true && existing == nil {
          Button("Keep link for later") {
            if let draft { library.saveReference(draft) }
            dismiss()
          }.foregroundStyle(Color.mintGreen).frame(maxWidth: .infinity, minHeight: 38)
        }
      } else if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        SmallNote(
          "Use one YouTube, Instagram Reel or TikTok video link. Profile and playlist URLs aren’t supported."
        )
      } else {
        #if CASTLE_PHONE
          SmallNote(
            "Paste a link to pair it with a look, or choose a clip below to measure its motion.")
        #else
          SmallNote("You can also share a link or a video to Castle AM from another app.")
        #endif
      }
    }
  }
  var attachments: some View {
    VStack(alignment: .leading, spacing: 12) {
      Hairline().padding(.vertical, 5)
      Text(address == nil ? "Import a video or still" : "Attach an original clip or still").font(
        .system(size: 17, weight: .semibold))
      HStack(spacing: 11) {
        PhotosPicker(
          selection: $selected, matching: .any(of: [.videos, .images]),
          preferredItemEncoding: .current
        ) {
          Label("Photos", systemImage: "photo.on.rectangle")
        }.buttonStyle(ActionStyle(filled: false))
        Button {
          editing = false
          files = true
        } label: {
          Label("Files", systemImage: "folder")
        }.buttonStyle(ActionStyle(filled: false))
      }
      SmallNote(
        "Videos are sampled on this device for motion, color and detail. Stills guide the visual look only. Use media you have permission to share. Up to 150 MB."
      )
    }
  }
  @ViewBuilder func profile(_ item: Inspiration) -> some View {
    VStack(alignment: .leading, spacing: 13) {
      HStack(spacing: 15) {
        if let preview {
          Image(uiImage: preview).resizable().scaledToFill()
            .frame(width: 85, height: 106).clipShape(.rect(cornerRadius: 15))
            .accessibilityLabel("Original reference")
        } else {
          ReelIcon(look: item.style.look).frame(
            width: 85, height: 90
          ).clipShape(.rect(cornerRadius: 15))
        }
        VStack(alignment: .leading, spacing: 6) {
          Overline(method(item)).foregroundStyle(Color.mintGreen)
          Heading(item.style.name)
          HStack(spacing: 6) {
            ForEach(Array(item.style.palette.enumerated()), id: \.offset) { _, color in
              Circle().fill(Color(hex: color)).frame(width: 15, height: 15).overlay(
                Circle().stroke(Color.line))
            }
            if item.source != "image" {
              Text(String(format: "%.2f×", item.style.pace)).font(.footnote).foregroundStyle(
                Color.hint)
            }
          }
        }
        Spacer(minLength: 1)
      }
      SmallNote(item.summary)
      Button {
        editing = false
        editingStyle = true
      } label: {
        HStack {
          Label("Adjust the look", systemImage: "slider.horizontal.3").font(
            .system(size: 15, weight: .medium))
          Spacer()
          Image(systemName: "chevron.right").font(.caption.weight(.bold))
        }.foregroundStyle(Color.mintGreen).frame(minHeight: 38).contentShape(Rectangle())
      }.buttonStyle(SoftPress())
      TextField("Reference name", text: $name).font(.body).padding(14).tile(14)
        .submitLabel(.done).onChange(of: name) { _, txt in
          if txt.count > 56 { name = String(txt.prefix(56)) }
        }
      Button {
        var entry = item
        let label = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !label.isEmpty { entry.name = label }
        entry.enabled = true
        library.saveReference(entry)
        // New reel already confirms the selection in its reference list.
        if !library.makingReel {
          #if CASTLE_PHONE
            library.announce("Added to your mix. Save it in Morning style.")
          #else
            library.announce("Added to your style mix")
          #endif
        }
        dismiss()
      } label: {
        Text(existing == nil ? "Use in my mix" : "Save & use in mix")
      }.buttonStyle(ActionStyle())
      if existing == nil && item.link == nil {
        Button("Choose another file") {
          draft = nil
          preview = nil
          name = ""
          message = ""
        }.foregroundStyle(Color.mintGreen).frame(maxWidth: .infinity, minHeight: 38)
      }
    }
  }
  func method(_ item: Inspiration) -> String {
    switch item.source {
    case "manual": "Chosen by you"
    case "adjusted", "adjustedImage": "Edited by you"
    case "local": "Local video"
    case "image": "Local still"
    case "gemini": "Gemini analysis"
    default: "Saved look"
    }
  }
  func analyze(_ url: String) {
    progress = "Looking at motion, palette and cuts…"
    message = ""
    Task {
      defer { progress = "" }
      do {
        var item = try await library.analyze(url)
        item.id = existing?.id ?? item.id
        draft = item
        preview = nil
        name = item.name
        manual = nil
      } catch {
        message = Companion.message(error)
        if draft == nil {
          draft = Inspiration(
            name: "YouTube video", link: url, source: "bookmark", summary: message,
            style: .preset(.dimensional), enabled: false, failed: true)
        }
      }
    }
  }
  func report(_ error: Error) {
    message =
      (error as? Measure.Failure)?.errorDescription
      ?? "Couldn’t read this file. Try an original video or screenshot saved on this device."
  }
  func process(_ url: URL, still: Bool) async {
    progress = "Measuring your reference…"
    message = ""
    defer { progress = "" }
    do {
      let sample: Measure.Sample
      if still {
        sample = try await Task.detached(priority: .userInitiated) {
          try Measure.sampleImage(at: url)
        }.value
      } else {
        sample = try await Measure.readMovie(at: url)
      }
      preview = UIImage(cgImage: sample.preview)
      let look = ReelStyle(measurement: sample.stats)
      let label =
        address == nil ? (still ? "Still" : "Video") + " · " + look.name : source + " reference"
      name = label
      manual = nil
      draft = Inspiration(
        id: existing?.id ?? UUID().uuidString, name: label, link: address,
        source: still ? "image" : "local",
        summary: still
          ? "Palette and detail measured on this device. Motion uses the preset."
          : look.description, style: look)
    } catch { report(error) }
  }
}
private struct AdjustLook: View {
  @Environment(\.dismiss) private var dismiss
  @State var style: ReelStyle
  var use: (ReelStyle) -> Void
  var body: some View {
    VStack(spacing: 0) {
      SheetTop("Adjust the look")
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          Engraving(look: style.look, accent: Color(hex: style.palette.first ?? "#62EEB3")).frame(
            height: 105
          ).frame(maxWidth: .infinity)
            .clipShape(.rect(cornerRadius: 17))
          Menu {
            ForEach(SharedLook.allCases, id: \.rawValue) { look in
              Button(look.title) {
                var candidate = ReelStyle.preset(look)
                candidate.palette[0] = style.palette[0]
                candidate.pace = style.pace
                style = candidate
              }
            }
          } label: {
            HStack {
              Text("Visual style")
              Spacer()
              Text(style.name).foregroundStyle(Color.mintGreen)
              Image(systemName: "chevron.up.chevron.down").font(.caption)
            }.padding(15).tile(16).font(.system(size: 16, weight: .medium))
          }
          HStack {
            Text("Narration pace")
            Spacer()
            Text(String(format: "%.2f×", style.pace)).monospacedDigit().foregroundStyle(
              Color.mintGreen)
          }
          Slider(
            value: Binding(get: { style.pace }, set: { style.pace = ($0 * 100).rounded() / 100 }),
            in: 0.9...1.15, step: 0.01
          )
          .accessibilityLabel("Narration pace")
          Text("Motion")
          Picker("Motion", selection: $style.motion) {
            Text("Smooth").tag("smooth")
            Text("Spring").tag("spring")
            Text("Snap").tag("snap")
          }.pickerStyle(.segmented)
          Text("Transitions")
          Picker("Transitions", selection: $style.cut) {
            Text("Fade").tag("dissolve")
            Text("Wipe").tag("wipe")
            Text("Cut").tag("hard")
          }.pickerStyle(.segmented)
          Toggle(
            "Animated captions",
            isOn: Binding(
              get: { style.type == "kinetic" }, set: { style.type = $0 ? "kinetic" : "steady" })
          ).tint(.mintGreen)
          SmallNote(
            "Change the animation without changing the facts. Castle keeps the accent color from this reference."
          )
        }.padding(20)
      }
      Button("Apply changes") {
        use(style)
        dismiss()
      }.buttonStyle(ActionStyle()).padding(.horizontal, 20).padding(.bottom, 12)
    }
  }
}
