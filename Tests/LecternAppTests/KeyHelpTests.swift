import AppKit
import Testing
@testable import LecternPlayer

struct KeyHelpTests {
    @Test func noTwoEntriesShareAKey() {
        let keys = KeyHelp.entries.map(\.keys)
        #expect(Set(keys).count == keys.count)
    }

    @Test func everyActionHasExactlyOneEntry() {
        let actions = KeyHelp.entries.map(\.action)
        #expect(actions.count == PlayerAction.allCases.count)
        #expect(Set(actions) == Set(PlayerAction.allCases))
    }

    @Test func fKeyMatchingSeparatesFullScreenFocusAndSearch() {
        #expect(PlayerFKeyAction.match(charactersIgnoringModifiers: "f", modifierFlags: []) == .fullScreen)
        #expect(PlayerFKeyAction.match(charactersIgnoringModifiers: "F", modifierFlags: [.capsLock]) == .fullScreen)
        #expect(PlayerFKeyAction.match(charactersIgnoringModifiers: "F", modifierFlags: [.shift]) == .focus)
        #expect(PlayerFKeyAction.match(charactersIgnoringModifiers: "f", modifierFlags: [.shift]) == .focus)
        #expect(PlayerFKeyAction.match(charactersIgnoringModifiers: "f", modifierFlags: [.control, .command]) == .systemFullScreen)
        #expect(PlayerFKeyAction.match(charactersIgnoringModifiers: "f", modifierFlags: [.command]) == nil)
        #expect(PlayerFKeyAction.match(charactersIgnoringModifiers: "f", modifierFlags: [.option]) == nil)
        #expect(PlayerFKeyAction.match(charactersIgnoringModifiers: "f", modifierFlags: [.control]) == nil)
        #expect(PlayerFKeyAction.match(charactersIgnoringModifiers: "f", modifierFlags: [.command, .shift]) == nil)
        #expect(PlayerFKeyAction.match(charactersIgnoringModifiers: "t", modifierFlags: []) == nil)
    }

    @MainActor
    @Test func windowHookRoutesFAndShiftFWithoutStealingOrTypingConflict() {
        _ = NSApplication.shared
        let window = SpyWindow()
        let otherWindow = SpyWindow()
        let controller = FullScreenController()
        let hook = FullScreenWindow.Hook()
        var typing = false
        var focusCount = 0

        hook.controller = controller
        hook.isTyping = { typing }
        hook.toggleFocus = { focusCount += 1 }
        window.contentView?.addSubview(hook)
        defer { hook.teardown() }

        func keyEvent(
            characters: String,
            ignoring: String,
            modifiers: NSEvent.ModifierFlags,
            window: NSWindow,
            isRepeat: Bool = false
        ) -> NSEvent {
            NSEvent.keyEvent(
                with: .keyDown,
                location: .zero,
                modifierFlags: modifiers,
                timestamp: 0,
                windowNumber: window.windowNumber,
                context: nil,
                characters: characters,
                charactersIgnoringModifiers: ignoring,
                isARepeat: isRepeat,
                keyCode: 3
            )!
        }

        // Plain F always toggles full screen (even if collectionBehavior was reset) and never triggers Focus.
        window.collectionBehavior = [.fullScreenNone]
        let f1 = keyEvent(characters: "f", ignoring: "f", modifiers: [], window: window)
        #expect(hook.handleKeyDown(f1) == nil)
        #expect(window.toggleCount == 1)
        #expect(focusCount == 0)
        #expect(window.collectionBehavior.contains(.fullScreenPrimary))
        #expect(!window.collectionBehavior.contains(.fullScreenNone))

        // Repeat F is swallowed without toggling again.
        let fRepeat = keyEvent(characters: "f", ignoring: "f", modifiers: [], window: window, isRepeat: true)
        #expect(hook.handleKeyDown(fRepeat) == nil)
        #expect(window.toggleCount == 1)

        // Shift+F triggers Focus, not full screen.
        let shiftF = keyEvent(characters: "F", ignoring: "F", modifiers: [.shift], window: window)
        #expect(hook.handleKeyDown(shiftF) == nil)
        #expect(focusCount == 1)
        #expect(window.toggleCount == 1)

        // Cmd+F passes through to Search Transcript.
        let cmdF = keyEvent(characters: "f", ignoring: "f", modifiers: [.command], window: window)
        #expect(hook.handleKeyDown(cmdF) === cmdF)
        #expect(window.toggleCount == 1)
        #expect(focusCount == 1)

        // While typing, F and Shift+F pass through, while Ctrl+Cmd+F still toggles full screen.
        typing = true
        #expect(hook.handleKeyDown(f1) === f1)
        #expect(hook.handleKeyDown(shiftF) === shiftF)
        let ctrlCmdF = keyEvent(characters: "\u{06}", ignoring: "f", modifiers: [.control, .command], window: window)
        #expect(hook.handleKeyDown(ctrlCmdF) == nil)
        #expect(window.toggleCount == 2)
        typing = false

        // An editable text view as first responder blocks plain F; a read-only selectable text view does not.
        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: 100, height: 30))
        window.contentView?.addSubview(textView)
        textView.isEditable = true
        window.makeFirstResponder(textView)
        #expect(hook.handleKeyDown(f1) === f1)
        #expect(window.toggleCount == 2)

        textView.isEditable = false
        #expect(hook.handleKeyDown(f1) == nil)
        #expect(window.toggleCount == 3)

        // Events for another window or when this window isn't key are ignored.
        let otherF = keyEvent(characters: "f", ignoring: "f", modifiers: [], window: otherWindow)
        #expect(hook.handleKeyDown(otherF) === otherF)
        window.simulatedKeyWindow = false
        #expect(hook.handleKeyDown(f1) === f1)
        #expect(window.toggleCount == 3)
    }
}

private final class SpyWindow: NSWindow {
    var simulatedKeyWindow = true
    var toggleCount = 0

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
    }

    override var isKeyWindow: Bool { simulatedKeyWindow }

    override func toggleFullScreen(_ sender: Any?) {
        toggleCount += 1
    }
}
