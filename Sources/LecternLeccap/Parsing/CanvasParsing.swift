import Foundation

/// A Canvas course and its term, as the course list returns them.
public struct CanvasCourse: Sendable, Hashable {
    /// Canvas course id.
    public var id: Int
    /// Course code as Canvas shows it, such as `EECS 484 FA 2026`.
    public var code: String
    /// Term name without surrounding spaces, such as `Fall 2026`, or nil when Canvas gives none.
    public var termName: String?

    /// Creates a course.
    public init(id: Int, code: String, termName: String?) {
        self.id = id
        self.code = code
        self.termName = termName
    }
}

/// Parses `GET /api/v1/courses`, removing the `while(1);` prefix first.
public func parseCanvasCourses(_ data: Data) throws -> [CanvasCourse] {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    let courses = try decoder.decode([CanvasCourseResponse].self, from: stripCanvasPrefix(data))
    return courses.map { course in
        CanvasCourse(
            id: course.id,
            code: course.courseCode,
            termName: trimmedName(course.term?.name)
        )
    }
}

/// The path of the "Lecture Recordings" tool in a course's tab list, such as
/// `/courses/100001/external_tools/1262`, or nil when the course has none.
public func findRecordingsTool(tabsData: Data) throws -> String? {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    let tabs = try decoder.decode([CanvasTabResponse].self, from: stripCanvasPrefix(tabsData))
    let tab = tabs.first { candidate in
        candidate.label.trimmingCharacters(in: .whitespacesAndNewlines)
            .caseInsensitiveCompare("Lecture Recordings") == .orderedSame
    }
    return tab?.htmlUrl
}

/// Removes Canvas's `while(1);` anti-hijacking prefix when it is there.
private func stripCanvasPrefix(_ data: Data) -> Data {
    let prefix = Data("while(1);".utf8)
    return data.starts(with: prefix) ? data.dropFirst(prefix.count) : data
}

/// The name with surrounding spaces removed, or nil when nothing is left.
private func trimmedName(_ name: String?) -> String? {
    let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed?.isEmpty == false ? trimmed : nil
}

/// One course in the Canvas course list, with only the fields the parser reads.
private struct CanvasCourseResponse: Decodable {
    let id: Int
    let courseCode: String
    let term: Term?

    /// The term object, which holds the name.
    struct Term: Decodable {
        let name: String?
    }
}

/// One tab in a Canvas course's navigation.
private struct CanvasTabResponse: Decodable {
    let label: String
    let htmlUrl: String?
}
