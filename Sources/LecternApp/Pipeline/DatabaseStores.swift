import Foundation
import LecternCore
import LecternLeccap
import LecternLibrary
import LecternSlides

/// Discovery's store on the local database.
struct DatabaseDiscoveryStore: DiscoveryStore {
    let database: LocalDatabase

    func course(id: Int) throws -> Course? {
        try database.courses().first { $0.id == id }
    }

    func recordings(courseID: Int) throws -> [Recording] {
        try database.recordings(courseID: courseID)
    }

    func upsertCourse(_ course: Course) throws {
        try database.upsertCourse(course)
    }

    func upsertRecordings(_ recordings: [Recording]) throws {
        try database.upsertRecordings(recordings)
    }
}

/// Slide sync's store on the local database: each folder's records as one JSON value.
struct DatabaseSlideDeckStore: SlideDeckStore {
    let database: LocalDatabase

    func decks(inFolder folderID: String) throws -> [SlideDeckRecord] {
        guard let json = try database.slideDecksJSON(folderID: folderID) else { return [] }
        return try JSONDecoder().decode([SlideDeckRecord].self, from: Data(json.utf8))
    }

    func saveDecks(_ decks: [SlideDeckRecord], inFolder folderID: String) throws {
        let json = String(decoding: try JSONEncoder().encode(decks), as: UTF8.self)
        try database.setSlideDecksJSON(json, folderID: folderID)
    }
}

/// Keeps one onboarding pass's discovery in memory and counts every course as followed, so each course's recordings and sections are read before the owner chooses. Nothing reaches the database until onboarding finishes.
actor CatalogDiscoveryStore: DiscoveryStore {
    private var courses: [Int: Course] = [:]
    private var recordings: [Int: [Recording]] = [:]

    func course(id: Int) -> Course? {
        courses[id] ?? Course(id: id, code: "", slug: "", term: "", termSlug: "", sitekey: "", isFollowed: true)
    }

    func recordings(courseID: Int) -> [Recording] {
        recordings[courseID] ?? []
    }

    func upsertCourse(_ course: Course) {
        courses[course.id] = course
    }

    func upsertRecordings(_ fresh: [Recording]) {
        for recording in fresh {
            var saved = recordings[recording.courseID, default: []]
            saved.removeAll { $0.id == recording.id }
            saved.append(recording)
            recordings[recording.courseID] = saved
        }
    }

    /// Every course found, unfollowed, with its recordings, in code order.
    func catalog() -> [CatalogCourse] {
        courses.values.sorted { $0.code < $1.code }.map { course in
            var unfollowed = course
            unfollowed.isFollowed = false
            return CatalogCourse(course: unfollowed, recordings: recordings[course.id] ?? [])
        }
    }
}

/// The real course list for onboarding: one discovery pass on the UMich session, kept in memory.
struct LiveLectureCatalog: LectureCatalog {
    let fetcher: any LeccapSessionFetcher

    func discover() async throws -> [CatalogCourse] {
        let store = CatalogDiscoveryStore()
        _ = try await LeccapDiscovery(fetcher: fetcher, store: store).discover()
        return await store.catalog()
    }
}
