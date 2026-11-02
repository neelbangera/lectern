import Foundation

/// The discussion section numbers the owner has been offered, per course. Dismissing a new-section banner or choosing a discussion in Settings records them, so the same section doesn't prompt again.
struct OfferedSections: Equatable {
    /// The UserDefaults key the record is saved under.
    static let defaultsKey = "offeredDiscussionSections"

    /// Section numbers per course, keyed by the course id as a string, so the record saves as plain JSON.
    private var numbersByCourse: [String: [String]] = [:]

    /// An empty record, with nothing offered for any course.
    init() {}

    /// Reads the saved record. A missing or unreadable record starts empty.
    init(defaults: UserDefaults) {
        if let data = defaults.data(forKey: Self.defaultsKey),
           let saved = try? JSONDecoder().decode([String: [String]].self, from: data) {
            numbersByCourse = saved
        }
    }

    /// The section numbers offered for a course, or nil when the course has no record yet.
    func numbers(courseID: Int) -> [String]? {
        numbersByCourse[String(courseID)]
    }

    /// Adds section numbers to a course's record. The record only grows, so a dismissed section never comes back as new.
    mutating func record(_ numbers: [String], courseID: Int) {
        let key = String(courseID)
        let merged = Set(numbersByCourse[key] ?? []).union(numbers)
        numbersByCourse[key] = merged.sorted()
    }

    /// Starts a course's record with section numbers, but only when the course has no record yet. First sight of a course doesn't make all its sections new.
    mutating func seed(_ numbers: [String], courseID: Int) {
        let key = String(courseID)
        guard numbersByCourse[key] == nil else { return }
        numbersByCourse[key] = numbers.sorted()
    }

    /// Saves the record to defaults.
    func save(to defaults: UserDefaults) {
        guard let data = try? JSONEncoder().encode(numbersByCourse) else { return }
        defaults.set(data, forKey: Self.defaultsKey)
    }
}
