import Testing
@testable import LecternPlayer

struct MiniPlayerTests {
    @Test func savedPanelIsRestored() {
        let throwaway = ThrowawayDefaults()
        defer { throwaway.remove() }
        MiniPlayerChoice.save(.camera, to: throwaway.defaults)
        #expect(MiniPlayerChoice.restore(from: throwaway.defaults) == .camera)
    }

    @Test func nothingSavedRestoresSlides() {
        let throwaway = ThrowawayDefaults()
        defer { throwaway.remove() }
        #expect(MiniPlayerChoice.restore(from: throwaway.defaults) == .slides)
    }

    @Test func whiteboardIsNotAChoiceSoSlidesIsRestored() {
        let throwaway = ThrowawayDefaults()
        defer { throwaway.remove() }
        throwaway.defaults.set(PanelKind.whiteboard.rawValue, forKey: MiniPlayerChoice.key)
        #expect(MiniPlayerChoice.restore(from: throwaway.defaults) == .slides)
    }

    @Test func saveWritesTheMiniPlayerKey() {
        let throwaway = ThrowawayDefaults()
        defer { throwaway.remove() }
        MiniPlayerChoice.save(.camera, to: throwaway.defaults)
        #expect(throwaway.defaults.string(forKey: "miniPlayerPanel") == "camera")
    }

    @Test func choiceFallsBackToAPanelTheRecordingHas() {
        #expect(MiniPlayerChoice.panel(for: .camera, available: [.camera, .slides]) == .camera)
        #expect(MiniPlayerChoice.panel(for: .camera, available: [.slides]) == .slides)
        #expect(MiniPlayerChoice.panel(for: .slides, available: [.camera]) == .camera)
        #expect(MiniPlayerChoice.panel(for: .slides, available: [.whiteboard]) == nil)
    }
}
