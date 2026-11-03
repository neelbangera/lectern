import SwiftUI

/// The import sheet: plan, read the dry run, then import and publish, or cancel.
struct ImportView: View {
    @Environment(\.dismiss) private var dismiss
    @State var model: ImportModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Import lecture-transcripts").font(.title2)
            Text("Reads ~/Documents/lecture-transcripts without changing it. Pull it first so it's current. Nothing is written until you choose Import and Publish.")
                .foregroundStyle(.secondary)
            content
            HStack {
                Spacer()
                Button("Close") { dismiss() }
                if model.stage == .review {
                    Button("Import and Publish") { Task { await model.approve() } }
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(20)
        .frame(width: 720, height: 560)
        .task { if model.stage == .idle { await model.makePlan() } }
    }

    @ViewBuilder private var content: some View {
        switch model.stage {
        case .idle, .planning:
            ProgressView("Planning the import…").frame(maxWidth: .infinity, maxHeight: .infinity)
        case .writing:
            ProgressView("Writing the library…").frame(maxWidth: .infinity, maxHeight: .infinity)
        case .review:
            ScrollView {
                Text(model.summary)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color.secondary.opacity(0.08))
        case .done(let count):
            Text("Wrote \(count) files. They're committed and pushed in the next publish, and new transcripts publish from now on.")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            Text(message).foregroundStyle(.red).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
