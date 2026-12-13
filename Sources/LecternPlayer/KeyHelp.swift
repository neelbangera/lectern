import AppKit
import SwiftUI

/// Every action the player answers to from the keyboard or the Playback menu.
public enum PlayerAction: CaseIterable, Hashable, Sendable {
    case playPause, skipBack, skipForward, slower, faster, captions, transcript, search
    case camera, slides, whiteboard, mute, fullScreen, focus, miniPlayer, quiz, keyHelp
}

/// One line of key help: the action, its title in the Playback menu, and its key as shown to the viewer.
public struct KeyHelpEntry: Identifiable, Hashable, Sendable {
    public let action: PlayerAction
    public let title: String
    /// The key as shown, such as "Space", "←", or "⌘F".
    public let keys: String

    public var id: PlayerAction { action }
}

/// One line of key help for keys that aren't a `PlayerAction`, such as the library's or the transcript's.
public struct KeyHelpLine: Identifiable, Hashable, Sendable {
    public let title: String
    /// The key as shown, such as "J / K" or "Return".
    public let keys: String

    public var id: String { keys }
}

/// The one list of player keys. The key help overlay and the Playback menu both read it.
public enum KeyHelp {
    /// The library window's keys, under their own heading in the overlay. They aren't player actions, so the Playback menu skips them.
    public static let libraryEntries: [KeyHelpLine] = [
        KeyHelpLine(title: "Move Down or Up a Recording", keys: "J / K"),
        KeyHelpLine(title: "Play the Selected Recording", keys: "Return"),
        KeyHelpLine(title: "Mark Watched or Unwatched", keys: "X"),
        KeyHelpLine(title: "First or Last Recording", keys: "G / ⇧G"),
    ]

    /// The transcript's keys, under their own heading in the overlay.
    public static let transcriptEntries: [KeyHelpLine] = [
        KeyHelpLine(title: "Move Down or Up a Line", keys: "J / K"),
        KeyHelpLine(title: "Seek to the Highlighted Line", keys: "Return"),
    ]

    /// The keys in menu order. The hidden shortcut buttons in the player use these same keys, so change both together.
    public static let entries: [KeyHelpEntry] = [
        KeyHelpEntry(action: .playPause, title: "Play or Pause", keys: "Space"),
        KeyHelpEntry(action: .skipBack, title: "Back 10 Seconds", keys: "←"),
        KeyHelpEntry(action: .skipForward, title: "Forward 10 Seconds", keys: "→"),
        KeyHelpEntry(action: .slower, title: "Slower", keys: "<"),
        KeyHelpEntry(action: .faster, title: "Faster", keys: ">"),
        KeyHelpEntry(action: .captions, title: "Captions", keys: "C"),
        KeyHelpEntry(action: .transcript, title: "Transcript", keys: "T"),
        KeyHelpEntry(action: .search, title: "Search Transcript", keys: "⌘F"),
        KeyHelpEntry(action: .camera, title: "Camera Panel", keys: "1"),
        KeyHelpEntry(action: .slides, title: "Slides Panel", keys: "2"),
        KeyHelpEntry(action: .whiteboard, title: "Whiteboard Panel", keys: "3"),
        KeyHelpEntry(action: .mute, title: "Mute", keys: "M"),
        KeyHelpEntry(action: .fullScreen, title: "Full Screen", keys: "F"),
        KeyHelpEntry(action: .focus, title: "Focus", keys: "⇧F"),
        KeyHelpEntry(action: .miniPlayer, title: "Mini Player", keys: "P"),
        KeyHelpEntry(action: .quiz, title: "Questions", keys: "Q"),
        KeyHelpEntry(action: .keyHelp, title: "Keyboard Shortcuts", keys: "?"),
    ]
}

/// Where a keyboard step lands in a list, such as the library's rows or the transcript's lines.
public enum ListHighlight {
    /// The index one `step` from `index` (+1 or -1), stopping at the ends. With no highlight yet, a down step lands on the first item and an up step on the last. Nil when `count` is zero.
    public static func moved(from index: Int?, by step: Int, count: Int) -> Int? {
        guard count > 0 else { return nil }
        guard let index else { return step > 0 ? 0 : count - 1 }
        return min(max(index + step, 0), count - 1)
    }
}

/// What the Playback menu and the key help act on: the key player window's model.
/// The view builds it in its body, so the enabled actions follow the model.
@MainActor
public struct PlaybackTarget {
    /// Seconds moved by the skip action, as the buttons and arrow keys do.
    private static let skip = 10.0

    private let model: PlayerModel
    private let showsKeyHelp: Binding<Bool>
    private let toggleFullScreen: () -> Void
    private let enabled: Set<PlayerAction>

    init(
        model: PlayerModel,
        showsKeyHelp: Binding<Bool>,
        toggleFullScreen: @escaping () -> Void = { NSApp.keyWindow?.toggleFullScreen(nil) }
    ) {
        self.model = model
        self.showsKeyHelp = showsKeyHelp
        self.toggleFullScreen = toggleFullScreen
        self.enabled = Set(PlayerAction.allCases.filter { Self.isAvailable($0, in: model) })
    }

    /// Whether the action can run now, the same as its control in the player.
    public func isEnabled(_ action: PlayerAction) -> Bool {
        enabled.contains(action)
    }

    /// Runs the action, the same as its control in the player. Does nothing when it's disabled.
    public func perform(_ action: PlayerAction) {
        guard isEnabled(action) else { return }
        switch action {
        case .playPause: model.togglePlaying()
        case .skipBack: model.skip(by: -Self.skip)
        case .skipForward: model.skip(by: Self.skip)
        case .slower: model.setSpeed(PlayerModel.speed(after: model.speed, steppingBy: -1))
        case .faster: model.setSpeed(PlayerModel.speed(after: model.speed, steppingBy: 1))
        case .captions: model.captionStyle.isOn.toggle()
        case .transcript: model.showsTranscript.toggle()
        case .search: model.requestSearch()
        case .camera: model.layout.toggle(.camera)
        case .slides: model.layout.toggle(.slides)
        case .whiteboard: model.layout.toggle(.whiteboard)
        case .mute: model.toggleMute()
        case .fullScreen: toggleFullScreen()
        case .focus: model.toggleFocus()
        case .miniPlayer: MiniPlayerWindow.shared.toggle(for: model)
        case .quiz: model.toggleQuiz()
        case .keyHelp: showsKeyHelp.wrappedValue.toggle()
        }
    }

    /// The same conditions the player's controls use to disable themselves.
    private static func isAvailable(_ action: PlayerAction, in model: PlayerModel) -> Bool {
        switch action {
        case .playPause: !model.isQuestionOpen
        case .quiz: model.quiz != nil
        case .captions: !model.transcript.isEmpty
        case .transcript: !model.isFocused
        case .camera: panelIsAvailable(.camera, in: model)
        case .slides: panelIsAvailable(.slides, in: model)
        case .whiteboard: panelIsAvailable(.whiteboard, in: model)
        case .focus: model.canFocus
        default: true
        }
    }

    private static func panelIsAvailable(_ panel: PanelKind, in model: PlayerModel) -> Bool {
        !model.isFocused && model.availablePanels.contains(panel)
    }
}

/// The key of the focused-scene value that carries the key player window's `PlaybackTarget`.
fileprivate struct PlaybackTargetKey: FocusedValueKey {
    typealias Value = PlaybackTarget
}

public extension FocusedValues {
    /// The player window's playback target, present only while that window is focused.
    var playbackTarget: PlaybackTarget? {
        get { self[PlaybackTargetKey.self] }
        set { self[PlaybackTargetKey.self] = newValue }
    }
}
