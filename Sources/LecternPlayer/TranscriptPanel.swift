import AppKit
import LecternCore
import SwiftUI
import UniformTypeIdentifiers

/// The transcript sidebar: search with next and previous match, copy or save the whole text, and a list that follows playback, seeks on click, and leaves the viewer alone while they scroll.
struct TranscriptPanel: View {
    /// How long after the viewer scrolls before following resumes, in seconds.
    private static let followDelay = 6.0

    let model: PlayerModel
    @State private var lastScroll = Date.distantPast
    @State private var query = ""
    /// The segment that Next or Previous selected, or nil before any is picked.
    @State private var selectedMatch: Int?
    /// Whether the viewer has scrolled, or a match has been shown, away from the line that's playing.
    @State private var awayFromCurrent = false
    @FocusState private var searchFocused: Bool
    /// The line that j and k moved to, or nil before any move.
    @State private var highlighted: Int?
    @FocusState private var linesFocused: Bool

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
        .onChange(of: query) { _, _ in
            selectedMatch = nil
            highlighted = nil
        }
        .onDisappear { model.isTypingSearch = false }
    }

    private var isSearching: Bool {
        !query.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private var matches: [Int] {
        model.segments(matching: query)
    }

    /// "3 of 12" once a match is picked, or the total before that.
    private var countText: String {
        if let selectedMatch, let position = matches.firstIndex(of: selectedMatch) {
            return "\(position + 1) of \(matches.count)"
        }
        return matches.count == 1 ? "1 match" : "\(matches.count) matches"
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
                    Text(countText)
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    HStack(spacing: 2) {
                        Button("Previous Match", systemImage: "chevron.up") { step(forward: false) }
                            .help("Previous match (⇧Return or ⇧⌘G)")
                        Button("Next Match", systemImage: "chevron.down") { step(forward: true) }
                            .help("Next match (Return or ⌘G)")
                        Button("Clear", systemImage: "xmark.circle.fill") { query = "" }
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
            .background { searchShortcuts }
        }
        .padding(8)
    }

    /// Hidden buttons that give the search its keys. Return and Shift-Return step only while the field has the cursor, so they don't step matches elsewhere in the window.
    private var searchShortcuts: some View {
        HStack {
            Button("Next Match") { step(forward: true) }
                .keyboardShortcut(.return, modifiers: [])
                .disabled(!searchFocused || !isSearching)
            Button("Previous Match") { step(forward: false) }
                .keyboardShortcut(.return, modifiers: .shift)
                .disabled(!searchFocused || !isSearching)
            Button("Next Match") { step(forward: true) }
                .keyboardShortcut("g", modifiers: .command)
                .disabled(!isSearching)
            Button("Previous Match") { step(forward: false) }
                .keyboardShortcut("g", modifiers: [.command, .shift])
                .disabled(!isSearching)
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .accessibilityHidden(true)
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
                            isHighlighted: index == highlighted,
                            highlight: isSearching ? query : nil
                        ) {
                            seek(to: index)
                        }
                        .id(index)
                    }
                }
                .padding(8)
            }
            .focusable()
            .focused($linesFocused)
            .focusEffectDisabled()
            .simultaneousGesture(TapGesture().onEnded { linesFocused = true })
            .onKeyPress { press in lineKey(press, indices, proxy) }
            .onScrollPhaseChange { _, phase in
                if phase == .interacting || phase == .tracking || phase == .decelerating {
                    lastScroll = .now
                    awayFromCurrent = true
                }
            }
            .onChange(of: model.currentSegment) { _, segment in
                // Search results stay put; following resumes once the search is cleared.
                guard !isSearching, let segment, Date.now.timeIntervalSince(lastScroll) > Self.followDelay else { return }
                awayFromCurrent = false
                withAnimation(.easeInOut(duration: 0.2)) {
                    proxy.scrollTo(segment, anchor: .center)
                }
            }
            .onChange(of: selectedMatch) { _, match in
                guard isSearching, let match else { return }
                awayFromCurrent = match != model.currentSegment
                withAnimation(.easeInOut(duration: 0.2)) {
                    proxy.scrollTo(match, anchor: .center)
                }
            }
            .overlay(alignment: .bottom) {
                if awayFromCurrent, let current = model.currentSegment, indices.contains(current) {
                    Button {
                        backToCurrent(current, proxy)
                    } label: {
                        Label("Back to current line", systemImage: "scope")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .padding(.bottom, 10)
                }
            }
        }
    }

    /// j and k move the highlighted line, and Return seeks to it. The keys reach the list only while it has focus, and never while the search field does.
    private func lineKey(_ press: KeyPress, _ indices: [Int], _ proxy: ScrollViewProxy) -> KeyPress.Result {
        guard !searchFocused, press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        if press.key == .return {
            guard let highlighted else { return .ignored }
            seek(to: highlighted)
            return .handled
        }
        guard ["j", "k"].contains(press.characters) else { return .ignored }
        let position = (highlighted ?? model.currentSegment).flatMap { indices.firstIndex(of: $0) }
        guard let next = ListHighlight.moved(from: position, by: press.characters == "j" ? 1 : -1, count: indices.count) else {
            return .handled
        }
        highlighted = indices[next]
        withAnimation(.easeInOut(duration: 0.2)) {
            proxy.scrollTo(indices[next], anchor: .center)
        }
        return .handled
    }

    /// Seeks to a line the viewer picked, by click or Return, and lets following resume at once.
    private func seek(to index: Int) {
        lastScroll = .distantPast
        awayFromCurrent = false
        selectedMatch = index
        model.seek(to: model.transcript[index].start)
    }

    /// Selects the next or previous match, wrapping at either end. The list scrolls to it; playback doesn't move.
    private func step(forward: Bool) {
        selectedMatch = nextMatch(from: selectedMatch, in: matches, forward: forward)
    }

    /// Scrolls back to the line that's playing, and lets following resume at once.
    private func backToCurrent(_ segment: Int, _ proxy: ScrollViewProxy) {
        lastScroll = .distantPast
        awayFromCurrent = false
        withAnimation(.easeInOut(duration: 0.2)) {
            proxy.scrollTo(segment, anchor: .center)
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

/// One transcript line, with its time. Clicking the time seeks; the text can be selected and copied. Search matches are marked.
private struct TranscriptRow: View {
    let segment: TranscriptSegment
    let isCurrent: Bool
    /// Whether the keyboard has moved to this line.
    let isHighlighted: Bool
    let highlight: String?
    let seek: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Button(action: seek) {
                Text(clockText(segment.start))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 52, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Play from here")
            Text(marked)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 3)
        .padding(.horizontal, 6)
        .background(
            isCurrent ? AnyShapeStyle(.tint.opacity(0.22)) : AnyShapeStyle(.clear),
            in: RoundedRectangle(cornerRadius: 5)
        )
        .overlay {
            if isHighlighted {
                RoundedRectangle(cornerRadius: 5).strokeBorder(.tint, lineWidth: 1.5)
            }
        }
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
