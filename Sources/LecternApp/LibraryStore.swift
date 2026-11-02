import LecternCore
import LecternLibrary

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

    /// The database, opened and migrated on first use.
    private func connect() throws -> LocalDatabase {
        if let database { return database }
        let opened = try LocalDatabase(path: path)
        database = opened
        return opened
    }
}
