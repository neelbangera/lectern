import Testing
@testable import LecternWorker

@Test func backoffDoublesFromTheInitialDelay() {
    let delays = (1...4).map { RetryPolicy.standard.delay(afterAttempts: $0) }
    #expect(delays == [5, 10, 20, 40])
}

@Test func backoffStopsGrowingAtTheCap() {
    #expect(RetryPolicy.standard.delay(afterAttempts: 10) == 2560)
    #expect(RetryPolicy.standard.delay(afterAttempts: 11) == 3600)
    #expect(RetryPolicy.standard.delay(afterAttempts: 500) == 3600)
}
