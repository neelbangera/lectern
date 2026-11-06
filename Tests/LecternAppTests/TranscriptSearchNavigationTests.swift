import Testing
@testable import LecternPlayer

// Next and Previous in transcript search: which match each step selects, and where it wraps.

@Test func forwardMovesToTheNextMatch() {
    #expect(nextMatch(from: 2, in: [1, 3, 5, 9], forward: true) == 3)
    #expect(nextMatch(from: 5, in: [1, 3, 5, 9], forward: true) == 9)
}

@Test func forwardFromTheLastMatchWrapsToTheFirst() {
    #expect(nextMatch(from: 9, in: [1, 3, 5, 9], forward: true) == 1)
}

@Test func backwardMovesToThePreviousMatch() {
    #expect(nextMatch(from: 5, in: [1, 3, 5, 9], forward: false) == 3)
    #expect(nextMatch(from: 9, in: [1, 3, 5, 9], forward: false) == 5)
}

@Test func backwardFromTheFirstMatchWrapsToTheLast() {
    #expect(nextMatch(from: 1, in: [1, 3, 5, 9], forward: false) == 9)
}

@Test func withNothingSelectedForwardPicksTheFirstAndBackwardTheLast() {
    #expect(nextMatch(from: nil, in: [1, 3, 5, 9], forward: true) == 1)
    #expect(nextMatch(from: nil, in: [1, 3, 5, 9], forward: false) == 9)
}

@Test func aSelectionOutsideTheMatchesStepsToTheNeighbours() {
    #expect(nextMatch(from: 4, in: [1, 3, 5, 9], forward: true) == 5)
    #expect(nextMatch(from: 4, in: [1, 3, 5, 9], forward: false) == 3)
}

@Test func aSingleMatchStaysPut() {
    #expect(nextMatch(from: nil, in: [7], forward: true) == 7)
    #expect(nextMatch(from: nil, in: [7], forward: false) == 7)
    #expect(nextMatch(from: 7, in: [7], forward: true) == 7)
    #expect(nextMatch(from: 7, in: [7], forward: false) == 7)
}

@Test func noMatchesGivesNothing() {
    #expect(nextMatch(from: nil, in: [], forward: true) == nil)
    #expect(nextMatch(from: nil, in: [], forward: false) == nil)
    #expect(nextMatch(from: 3, in: [], forward: true) == nil)
    #expect(nextMatch(from: 3, in: [], forward: false) == nil)
}

@Test func aForwardCycleVisitsEveryMatchAndWraps() {
    let matches = [2, 4, 6]
    var current: Int?
    var visited: [Int] = []
    for _ in 0..<4 {
        current = nextMatch(from: current, in: matches, forward: true)
        visited.append(current ?? -1)
    }
    #expect(visited == [2, 4, 6, 2])
}
