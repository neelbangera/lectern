import LecternCore
import SwiftUI

/// The open question, centered over the video on a dimmed scrim: the question, an answer field, the grader's feedback, and the ways out (Replay This Part, Skip, Show Answer, Continue).
struct QuizCard: View {
    let model: PlayerModel
    @Bindable var session: QuizSession
    let checkpoint: QuizCheckpoint
    @FocusState private var answerFocused: Bool

    var body: some View {
        ZStack {
            // The scrim takes clicks, so the panels behind can't be used while a question is open.
            Color.black.opacity(0.45)
                .contentShape(Rectangle())
            VStack(alignment: .leading, spacing: 14) {
                header
                Text(checkpoint.question)
                    .font(.title3)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                answerField
                // The feedback scrolls when the window is too short for all of it.
                ViewThatFits(in: .vertical) {
                    details
                    ScrollView { details }
                }
                buttons
            }
            .padding(20)
            .frame(maxWidth: 560)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            .shadow(radius: 16)
            .padding(24)
        }
        .onAppear {
            Task { answerFocused = true }
        }
        .onChange(of: answerFocused) { _, focused in model.isTypingAnswer = focused }
        .onChange(of: session.attempts.count) { _, _ in refocus() }
        .onChange(of: session.gradingError) { _, _ in refocus() }
        .onDisappear { model.isTypingAnswer = false }
    }

    /// Puts the cursor back in the answer field when another try is wanted.
    private func refocus() {
        if !session.isPassed, !session.isRevealed { answerFocused = true }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            if let position = session.position {
                Text("Question \(position.number) of \(position.count)")
                    .font(.headline)
            }
            Spacer()
            Text("covers \(clockText(checkpoint.coversFrom))–\(clockText(checkpoint.time))")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }

    /// Earlier tries, the latest feedback or grading state, and the answer once shown.
    private var details: some View {
        VStack(alignment: .leading, spacing: 12) {
            earlierAttempts
            status
            if session.isRevealed {
                revealedAnswer
            }
        }
    }

    private var answerField: some View {
        TextEditor(text: $session.draft)
            .font(.body)
            .scrollContentBackground(.hidden)
            .padding(6)
            .frame(minHeight: 72, maxHeight: 140)
            .background(.background, in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.separator))
            .focused($answerFocused)
            .disabled(session.isGrading || session.isPassed || session.isRevealed)
            .accessibilityLabel("Your answer")
    }

    /// Earlier tries, one line each, above the latest feedback.
    @ViewBuilder
    private var earlierAttempts: some View {
        let earlier = session.attempts.dropLast()
        if !earlier.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(earlier.enumerated()), id: \.offset) { _, attempt in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        VerdictIcon(verdict: attempt.feedback.verdict)
                        Text(attempt.answer)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .foregroundStyle(.secondary)
                    }
                    .font(.caption)
                    .help(attempt.feedback.feedback)
                }
            }
        }
    }

    @ViewBuilder
    private var status: some View {
        if session.isGrading {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Checking…").foregroundStyle(.secondary)
                Button("Cancel", action: session.cancelGrading)
                    .buttonStyle(.link)
            }
        } else if let error = session.gradingError {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
                Text(error).fixedSize(horizontal: false, vertical: true)
            }
        } else if let feedback = session.feedback {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VerdictIcon(verdict: feedback.verdict)
                VStack(alignment: .leading, spacing: 2) {
                    Text(VerdictIcon.title(feedback.verdict))
                        .font(.headline)
                        .foregroundStyle(VerdictIcon.color(feedback.verdict))
                    Text(feedback.feedback)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(VerdictIcon.color(feedback.verdict).opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
        }
    }

    private var revealedAnswer: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Answer").font(.headline)
            Text(checkpoint.modelAnswer)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            if !checkpoint.keyPoints.isEmpty {
                Text("Key points").font(.headline).padding(.top, 4)
                ForEach(Array(checkpoint.keyPoints.enumerated()), id: \.offset) { _, point in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("•")
                        Text(point).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
    }

    private var buttons: some View {
        HStack {
            Button("Replay This Part", systemImage: "arrow.counterclockwise", action: model.replayQuizPart)
                .help("Play this part again from \(clockText(checkpoint.coversFrom)); the question comes back at the end")
            Button("Skip", action: session.skip)
                .help("Skip this question and keep playing")
            Spacer()
            if !session.isRevealed, !session.isPassed {
                Button("Show Answer", action: session.reveal)
                    .disabled(!session.canReveal)
                    .help("Available after \(QuizSession.triesBeforeReveal) tries")
            }
            primaryButton
        }
    }

    @ViewBuilder
    private var primaryButton: some View {
        if session.canContinue {
            Button("Continue", action: session.proceed)
                .keyboardShortcut(.defaultAction)
        } else if session.gradingError != nil {
            Button("Retry", action: session.retry)
                .keyboardShortcut(.return, modifiers: .command)
        } else {
            Button("Check Answer", action: session.submit)
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(!session.canSubmit)
                .help("Check your answer (⌘Return)")
        }
    }
}

/// A verdict's symbol and color: a green check for sufficient, orange for partial, red for incorrect.
private struct VerdictIcon: View {
    let verdict: QuizVerdict

    var body: some View {
        Image(systemName: Self.symbol(verdict))
            .foregroundStyle(Self.color(verdict))
            .accessibilityLabel(Self.title(verdict))
    }

    static func symbol(_ verdict: QuizVerdict) -> String {
        switch verdict {
        case .sufficient: "checkmark.circle.fill"
        case .partial: "circle.lefthalf.filled"
        case .incorrect: "xmark.circle.fill"
        }
    }

    static func color(_ verdict: QuizVerdict) -> Color {
        switch verdict {
        case .sufficient: .green
        case .partial: .orange
        case .incorrect: .red
        }
    }

    static func title(_ verdict: QuizVerdict) -> String {
        switch verdict {
        case .sufficient: "That's it"
        case .partial: "Partly there"
        case .incorrect: "Not quite"
        }
    }
}
