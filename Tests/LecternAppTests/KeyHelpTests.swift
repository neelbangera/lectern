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
}
