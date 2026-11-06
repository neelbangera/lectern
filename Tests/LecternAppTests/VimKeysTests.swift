import Testing
@testable import LecternPlayer

struct VimKeysTests {
    @Test func stepDownAndUpMoveOneItem() {
        #expect(ListHighlight.moved(from: 2, by: 1, count: 5) == 3)
        #expect(ListHighlight.moved(from: 2, by: -1, count: 5) == 1)
    }

    @Test func stepStopsAtTheBottom() {
        #expect(ListHighlight.moved(from: 4, by: 1, count: 5) == 4)
        #expect(ListHighlight.moved(from: 4, by: 3, count: 5) == 4)
    }

    @Test func stepStopsAtTheTop() {
        #expect(ListHighlight.moved(from: 0, by: -1, count: 5) == 0)
        #expect(ListHighlight.moved(from: 1, by: -4, count: 5) == 0)
    }

    @Test func firstStepWithNoHighlightLandsAtAnEnd() {
        #expect(ListHighlight.moved(from: nil, by: 1, count: 5) == 0)
        #expect(ListHighlight.moved(from: nil, by: -1, count: 5) == 4)
    }

    @Test func emptyListHasNothingToHighlight() {
        #expect(ListHighlight.moved(from: nil, by: 1, count: 0) == nil)
        #expect(ListHighlight.moved(from: 0, by: -1, count: 0) == nil)
    }

    @Test func singleItemStaysPut() {
        #expect(ListHighlight.moved(from: 0, by: 1, count: 1) == 0)
        #expect(ListHighlight.moved(from: 0, by: -1, count: 1) == 0)
    }

    @Test func libraryKeysHaveNoDuplicates() {
        let keys = KeyHelp.libraryEntries.map(\.keys)
        #expect(Set(keys).count == keys.count)
    }

    @Test func transcriptKeysHaveNoDuplicates() {
        let keys = KeyHelp.transcriptEntries.map(\.keys)
        #expect(Set(keys).count == keys.count)
    }
}
