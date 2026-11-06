import MediaPlayer
import Testing
@testable import LecternPlayer

/// The Now Playing info dictionary: the title, the length once known, the position kept inside the length, and the rate.
struct NowPlayingTests {
    @Test func carriesTitleDurationElapsedAndRate() {
        let info = nowPlayingInfo(title: "Lecture 3", duration: 3600, elapsed: 125, rate: 1.5)
        #expect((info[MPMediaItemPropertyTitle] as? String) == "Lecture 3")
        #expect((info[MPMediaItemPropertyPlaybackDuration] as? Double) == 3600)
        #expect((info[MPNowPlayingInfoPropertyElapsedPlaybackTime] as? Double) == 125)
        #expect((info[MPNowPlayingInfoPropertyPlaybackRate] as? Double) == 1.5)
    }

    @Test func pausedRateIsZero() {
        let info = nowPlayingInfo(title: "Lecture 3", duration: 3600, elapsed: 125, rate: 0)
        #expect((info[MPNowPlayingInfoPropertyPlaybackRate] as? Double) == 0)
    }

    @Test func unknownDurationLeavesTheKeyOut() {
        let info = nowPlayingInfo(title: "Lecture 3", duration: 0, elapsed: 10, rate: 1)
        #expect(info[MPMediaItemPropertyPlaybackDuration] == nil)
        #expect((info[MPNowPlayingInfoPropertyElapsedPlaybackTime] as? Double) == 10)
    }

    @Test func elapsedStaysInsideTheLength() {
        let past = nowPlayingInfo(title: "T", duration: 100, elapsed: 130, rate: 1)
        #expect((past[MPNowPlayingInfoPropertyElapsedPlaybackTime] as? Double) == 100)

        let negative = nowPlayingInfo(title: "T", duration: 100, elapsed: -5, rate: 1)
        #expect((negative[MPNowPlayingInfoPropertyElapsedPlaybackTime] as? Double) == 0)

        let notANumber = nowPlayingInfo(title: "T", duration: 100, elapsed: .nan, rate: 1)
        #expect((notANumber[MPNowPlayingInfoPropertyElapsedPlaybackTime] as? Double) == 0)
    }

    @Test func elapsedIsNotCappedWhileTheLengthIsUnknown() {
        let info = nowPlayingInfo(title: "T", duration: 0, elapsed: 130, rate: 1)
        #expect((info[MPNowPlayingInfoPropertyElapsedPlaybackTime] as? Double) == 130)
    }
}
