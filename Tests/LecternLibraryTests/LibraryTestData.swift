import Foundation
import LecternCore

// Made-up course and dates shared by the library golden tests. Nothing here is real course data.

/// A fake course: `code` in `term`, with slugs given by the caller.
func fakeCourse(_ code: String, slug: String, term: String, termSlug: String) -> Course {
    Course(
        id: 1,
        code: code,
        slug: slug,
        term: term,
        termSlug: termSlug,
        sitekey: "fake-site",
        isFollowed: true
    )
}

/// DEMO 101 in Fall 2030.
func demoCourse() -> Course {
    fakeCourse("DEMO 101", slug: "demo101", term: "Fall 2030", termSlug: "fall-2030")
}

/// A date and time in America/Detroit.
func detroit(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12, minute: Int = 0) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/Detroit")!
    let parts = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
    return calendar.date(from: parts)!
}
