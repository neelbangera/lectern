import Foundation
import LecternCore
@testable import LecternApp

/// A discussion section with a fake number and no meeting time.
func fakeDiscussion(_ number: String) -> CourseSection {
    CourseSection(number: number, kind: .discussion)
}

/// A lecture section with a fake number and no meeting time.
func fakeLecture(_ number: String) -> CourseSection {
    CourseSection(number: number, kind: .lecture)
}

/// A fake course, `FAKE 101`, with no slide folder. It is followed unless `isFollowed` is false.
func fakeCourse(id: Int = 1, isFollowed: Bool = true, sections: [CourseSection] = []) -> Course {
    Course(
        id: id,
        code: "FAKE 101",
        slug: "fake-101",
        term: "Fake Term",
        termSlug: "fake-term",
        sitekey: "fake-sitekey",
        isFollowed: isFollowed,
        sections: sections
    )
}

/// A fake lecture recording saved under one course. Its start is fixed, so names don't change between runs.
func fakeLectureRecording(id: Int, courseID: Int = 1) -> Recording {
    Recording(
        id: id, playerKey: "fake-key-\(id)", courseID: courseID, rawTitle: "Fake Topic \(id)",
        fileUnder: "Lecture - 001", start: Date(timeIntervalSince1970: 1_000_000_000 + Double(id) * 86_400),
        duration: 3_000, kind: .lecture
    )
}

/// A new, empty folder in the temporary directory. The caller removes it.
func makeTemporaryFolder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appending(path: "lectern-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
}

/// An offered record with the given section numbers for one course.
func offeredRecord(courseID: Int, numbers: [String]) -> OfferedSections {
    var offered = OfferedSections()
    offered.record(numbers, courseID: courseID)
    return offered
}

/// A UserDefaults suite that only one test uses. Call `remove()` in a `defer` so nothing is left behind.
struct ThrowawayDefaults {
    let name = "lectern-tests-\(UUID().uuidString)"
    let defaults: UserDefaults

    init() {
        defaults = UserDefaults(suiteName: name)!
    }

    func remove() {
        defaults.removePersistentDomain(forName: name)
    }
}
