import AppKit
import LecternCore
import SwiftUI
import UniformTypeIdentifiers

/// The transcript sidebar: search, copy or save the whole text, and a list that follows playback, seeks on click, and leaves the viewer alone while they scroll.
struct TranscriptPanel: View {
    /// How long after the viewer scrolls before following resumes, in seconds.
    private static let followDelay = 6.0

    let model: PlayerModel
    @State private var lastScroll = Date.distantPast
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            if model.transcript.isEmpty {
                ContentUnavailableView("No transcript yet", systemImage: "text.alignleft")
            } else if isSearching, matches.isEmpty {
                ContentUnavailableView.search(text: query)
            } else {
                lines
            }
        }
        .onChange(of: model.searchRequest, initial: true) { _, request in
            if request > 0 { searchFocused = true }
        }
        .onChange(of: searchFocused) { _, focused in model.isTypingSearch = focused }
        .onDisappear { model.isTypingSearch = false }
    }

    private var isSearching: Bool {
        !query.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private var matches: [Int] {
        model.segments(matching: query)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text("Transcript").font(.headline)
                if let label = model.transcriptLabel {
                    Text(label)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Menu("Get Transcript", systemImage: "square.and.arrow.up") {
                    Button("Copy Transcript", action: copyTranscript)
                    Button("Save Transcript…", action: saveTranscript)
                }
                .menuIndicator(.hidden)
                .fixedSize()
                .disabled(model.transcript.isEmpty)
                .help("Copy or save the whole transcript")
                Button("Hide Transcript", systemImage: "xmark") { model.showsTranscript = false }
                    .help("Hide the transcript (T)")
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)

            HStack(spacing: 4) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search transcript", text: $query)
                    .textFieldStyle(.plain)
                    .focused($searchFocused)
                    .onExitCommand { query = "" }
                if isSearching {
                    Text(matches.count == 1 ? "1 match" : "\(matches.count) matches")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Clear", systemImage: "xmark.circle.fill") { query = "" }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
        }
        .padding(8)
    }

    private var lines: some View {
        let indices = isSearching ? matches : Array(model.transcript.indices)
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(indices, id: \.self) { index in
                        TranscriptRow(
                            segment: model.transcript[index],
                            isCurrent: index == model.currentSegment,
                            highlight: isSearching ? query : nil
                        ) {
                            lastScroll = .distantPast
                            model.seek(to: model.transcript[index].start)
                        }
                        .id(index)
                    }
                }
                .padding(8)
            }
            .onScrollPhaseChange { _, phase in
                if phase == .interacting || phase == .tracking || phase == .decelerating {
                    lastScroll = .now
                }
            }
            .onChange(of: model.currentSegment) { _, segment in
                // Search results stay put; following resumes once the search is cleared.
                guard !isSearching, let segment, Date.now.timeIntervalSince(lastScroll) > Self.followDelay else { return }
                withAnimation(.easeInOut(duration: 0.2)) {
                    proxy.scrollTo(segment, anchor: .center)
                }
            }
        }
    }

    private func copyTranscript() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(model.transcriptText, forType: .string)
    }

    private func saveTranscript() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = Self.fileName(for: model.title)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? model.transcriptText.write(to: url, atomically: true, encoding: .utf8)
    }

    /// The title up to the transcript label, without characters a file name can't hold, as a `.txt` name.
    private static func fileName(for title: String) -> String {
        let base = title.components(separatedBy: " · ").prefix(3).joined(separator: " - ")
        let cleaned = base.components(separatedBy: CharacterSet(charactersIn: "/:\\")).joined(separator: "-")
        return (cleaned.isEmpty ? "Transcript" : cleaned) + ".txt"
    }
}

/// One transcript line, with its time. Search matches are marked.
private struct TranscriptRow: View {
    let segment: TranscriptSegment
    let isCurrent: Bool
    let highlight: String?
    let seek: () -> Void

    var body: some View {
        Button(action: seek) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(clockText(segment.start))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 52, alignment: .trailing)
                Text(marked)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 3)
            .padding(.horizontal, 6)
            .background(
                isCurrent ? AnyShapeStyle(.tint.opacity(0.22)) : AnyShapeStyle(.clear),
                in: RoundedRectangle(cornerRadius: 5)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// The text with every match of `highlight` on a yellow background.
    private var marked: AttributedString {
        var text = AttributedString(segment.text)
        guard let highlight = highlight?.trimmingCharacters(in: .whitespaces), !highlight.isEmpty else { return text }
        var searchStart = text.startIndex
        while let range = text[searchStart...].range(of: highlight, options: [.caseInsensitive, .diacriticInsensitive]) {
            text[range].backgroundColor = .yellow.opacity(0.45)
            searchStart = range.upperBound
        }
        return text
    }
}
