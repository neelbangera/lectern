import LecternCore
import SwiftUI

/// The transcript: follows playback, seeks on click, and leaves the viewer alone while they scroll.
struct TranscriptPanel: View {
    /// How long after the viewer scrolls before following resumes, in seconds.
    private static let followDelay = 6.0

    let model: PlayerModel
    @State private var lastScroll = Date.distantPast

    var body: some View {
        if model.transcript.isEmpty {
            ContentUnavailableView("No transcript yet", systemImage: "text.alignleft")
        } else {
            VStack(alignment: .leading, spacing: 0) {
                if let label = model.transcriptLabel {
                    Text(label)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(8)
                }
                lines
            }
        }
    }

    private var lines: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(model.transcript.indices, id: \.self) { index in
                        TranscriptRow(segment: model.transcript[index], isCurrent: index == model.currentSegment) {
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
                guard let segment, Date.now.timeIntervalSince(lastScroll) > Self.followDelay else { return }
                withAnimation(.easeInOut(duration: 0.2)) {
                    proxy.scrollTo(segment, anchor: .center)
                }
            }
        }
    }
}

/// One transcript line, with its time.
private struct TranscriptRow: View {
    let segment: TranscriptSegment
    let isCurrent: Bool
    let seek: () -> Void

    var body: some View {
        Button(action: seek) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(clockText(segment.start))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 52, alignment: .trailing)
                Text(segment.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 3)
            .padding(.horizontal, 6)
            .background(
                isCurrent ? Color.accentColor.opacity(0.22) : .clear,
                in: RoundedRectangle(cornerRadius: 5)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
