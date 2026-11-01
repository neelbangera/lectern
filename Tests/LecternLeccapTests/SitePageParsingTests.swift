import Foundation
import Testing
@testable import LecternLeccap

@Test func sitePageListsEveryRecording() throws {
    let page = try parseSitePage(html: fixtureText("site-page-101.html"))
    #expect(page.title == "TEST 101 - Fall 2026")
    #expect(page.recordings.count == 9)
    #expect(page.recordings.first == SiteRecording(
        id: 1,
        title: "01 Intro, Exampleson",
        start: Date(timeIntervalSince1970: 1_788_294_541),
        fileUnder: "Lecture - 001",
        playerKey: "K00001",
        hasCaptions: true
    ))
}

@Test func sitePageKeepsJunkTitlesAndCaptionFlag() throws {
    let page = try parseSitePage(html: fixtureText("site-page-101.html"))
    let junk = try #require(page.recordings.first(where: { $0.id == 3 }))
    #expect(junk.title == "DISREGARD -- Empty discussion")
    #expect(junk.fileUnder == "Discussion - 012")
    let pending = try #require(page.recordings.first(where: { $0.id == 9 }))
    #expect(pending.hasCaptions == false)
    #expect(pending.title == "05 Hash-based Indexing, Otherprof")
}

@Test func sitePageDecodesEscapedSlashes() throws {
    let page = try parseSitePage(html: fixtureText("site-page-101.html"))
    let recording = try #require(page.recordings.first(where: { $0.id == 6 }))
    #expect(recording.title == "Lecture recorded on 9/17/2026")
}

@Test func sitePageStartTimesAreDetroitLocal() throws {
    let page = try parseSitePage(html: fixtureText("site-page-202.html"))
    #expect(page.title == "TEST 202 001 / 011 / 012 / 013 / 016 - Fall 2026")
    #expect(page.recordings.count == 18)
    let recording = try #require(page.recordings.first(where: { $0.id == 102 }))
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "America/Detroit"))
    let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: recording.start)
    #expect(parts.year == 2026)
    #expect(parts.month == 9)
    #expect(parts.day == 4)
    #expect(parts.hour == 11)
    #expect(parts.minute == 30)
    #expect(recording.fileUnder == "TEST 202 011")
}

@Test func sitePageFileUnderCoversEverySection() throws {
    let page = try parseSitePage(html: fixtureText("site-page-202.html"))
    let sections = Set(page.recordings.compactMap(\.fileUnder))
    #expect(sections == [
        "TEST 202 001", "TEST 202 011", "TEST 202 012", "TEST 202 013", "TEST 202 016",
    ])
}

@Test func sitePageListWithBracketsAndSemicolonsInTitles() throws {
    let html = #"<html><head><title>T</title></head><body><script>var recordings = [{"id":1,"title":"Lecture ] [ 1; part 2","timestamp":1788294541,"fileUnder":"Lecture - 001","url":"\/leccap\/player\/r\/K1","captions":true}];</script></body></html>"#
    let page = try parseSitePage(html: html)
    #expect(page.recordings.map(\.title) == ["Lecture ] [ 1; part 2"])
    #expect(page.recordings.map(\.playerKey) == ["K1"])
}

@Test func sitePageWithEmptyRecordingList() throws {
    let html = "<html><head><title>T - Fall 2026</title></head><script>var recordings = [];\nvar liveRecordings = [];</script></html>"
    let page = try parseSitePage(html: html)
    #expect(page.title == "T - Fall 2026")
    #expect(page.recordings.isEmpty)
}

@Test func sitePageWithoutRecordingListThrows() throws {
    let html = try fixtureText("okta-redirect.html")
    #expect(throws: LeccapParseError.missingRecordings) {
        try parseSitePage(html: html)
    }
}
