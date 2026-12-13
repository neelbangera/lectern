@testable import LecternApp
import Testing

@MainActor
struct PlayerWindowStateTests {
    @Test("The player window's recording is still there after a relaunch, and clearing it is saved too")
    func recordingSurvivesRelaunch() {
        let throwaway = ThrowawayDefaults()
        defer { throwaway.remove() }
        #expect(PlayerWindowState(defaults: throwaway.defaults).recordingID == nil)

        PlayerWindowState(defaults: throwaway.defaults).recordingID = 42
        #expect(PlayerWindowState(defaults: throwaway.defaults).recordingID == 42)

        PlayerWindowState(defaults: throwaway.defaults).recordingID = nil
        #expect(PlayerWindowState(defaults: throwaway.defaults).recordingID == nil)
    }
}
