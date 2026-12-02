import LecternCore
import LecternLibrary
import LecternSlides

/// Runs the local database's synchronous calls off the main thread. The file opens on first use.
actor LibraryStore {
    private let path: String
    private var database: LocalDatabase?

    /// A store for the database file at `path`. Nothing is opened until the first call.
    init(path: String) {
        self.path = path
    }

    /// Every saved course, followed or not.
    func courses() throws -> [Course] {
        try connect().courses()
    }

    /// The recordings of one course, earliest first.
    func recordings(courseID: Int) throws -> [Recording] {
        try connect().recordings(courseID: courseID)
    }

    /// Hides or shows a recording.
    func setHidden(_ hidden: Bool, recordingID: Int) throws {
        try connect().setHidden(hidden, recordingID: recordingID)
    }

    /// Saves the owner's name for a recording, or clears it with nil.
    func setRenameOverride(_ name: String?, recordingID: Int) throws {
        try connect().setRenameOverride(name, recordingID: recordingID)
    }

    /// Follows or unfollows a course by saving it with the new flag.
    func setFollowed(_ followed: Bool, course: Course) throws {
        var updated = course
        updated.isFollowed = followed
        try connect().upsertCourse(updated)
    }

    /// Saves a course's discussion choice and slide folder.
    func setCourseSettings(_ settings: CourseSettings, courseID: Int) throws {
        try connect().setCourseSettings(settings, courseID: courseID)
    }

    /// Saves every course and recording found during onboarding, and the settings of the followed courses.
    func saveOnboarding(_ choices: OnboardingChoices) throws {
        let database = try connect()
        for entry in choices.catalog {
            var course = entry.course
            course.isFollowed = choices.followedIDs.contains(course.id)
            // The course row must exist before its recordings, which reference it.
            try database.upsertCourse(course)
            try database.upsertRecordings(entry.recordings)
            if course.isFollowed {
                try database.setCourseSettings(choices.settings[course.id] ?? CourseSettings(), courseID: course.id)
            }
        }
    }

    /// Topics from a course's slide decks, by lecture number. Empty without a slide folder.
    func deckTopics(course: Course) throws -> [Int: String] {
        guard let folder = course.slideFolderID else { return [:] }
        return DeckTopics.byLecture(try DatabaseSlideDeckStore(database: connect()).decks(inFolder: folder))
    }

    /// The extracted text of a lecture's slide deck: the first deck in the course's folder whose lectures include the recording's standard number, the same rule publishing uses. Nil for a discussion, without a folder or deck, or when the file can't be read.
    func lectureSlideText(recordingID: Int, course: Course) throws -> String? {
        guard let folder = course.slideFolderID else { return nil }
        let database = try connect()
        let recordings = try database.recordings(courseID: course.id)
        let named = RecordingNaming.name(
            courseCode: course.code,
            term: course.term,
            recordings: recordings.map { RawRecording(id: $0.id, title: $0.rawTitle, start: $0.start, fileUnder: $0.fileUnder) },
            timeZone: LibraryListing.timeZone
        )
        guard let name = named.first(where: { $0.id == recordingID }), name.kind == .lecture,
              let number = name.number else { return nil }
        let decks = try DatabaseSlideDeckStore(database: database).decks(inFolder: folder)
        guard let deck = decks.first(where: { $0.lectures?.contains(number) == true }) else { return nil }
        return try? String(contentsOfFile: deck.textPath, encoding: .utf8)
    }

    /// The opened database, for the background work, which shares this connection.
    func openDatabase() throws -> LocalDatabase {
        try connect()
    }

    /// Every recording of the given courses, for the migration's discussion matching.
    func recordings(courseIDs: [Int]) throws -> [Recording] {
        let database = try connect()
        return try courseIDs.flatMap { try database.recordings(courseID: $0) }
    }

    /// A recording's saved transcript, or nil when it has none.
    func transcript(recordingID: Int) throws -> [TranscriptSegment]? {
        try connect().transcript(recordingID: recordingID)
    }

    /// The recording with this id, or nil.
    func recording(id: Int) throws -> Recording? {
        try connect().recording(id: id)
    }

    /// The database, opened and migrated on first use.
    private func connect() throws -> LocalDatabase {
        if let database { return database }
        let opened = try LocalDatabase(path: path)
        database = opened
        return opened
    }
}
