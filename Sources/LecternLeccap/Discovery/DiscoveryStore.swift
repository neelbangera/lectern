import LecternCore

/// Reads and saves what a discovery pass needs. The app's database adapts to this from outside LecternLeccap.
///
/// `upsertCourse` writes `isFollowed` as given, and the owner's follow choice lives in the same store. The caller keeps that value current: read the course with `course(id:)` just before saving, and never reuse a value from an earlier pass.
public protocol DiscoveryStore: Sendable {
    /// The saved course with this Canvas id, or nil when none is saved.
    func course(id: Int) async throws -> Course?
    /// The recordings saved for a course, with the app's own fields (transcript state, hidden flag, rename).
    func recordings(courseID: Int) async throws -> [Recording]
    /// Saves a course's catalog fields and sections. Discussion choice and slide folder are not written here.
    func upsertCourse(_ course: Course) async throws
    /// Saves Leccap's view of recordings. Existing rows keep the app's own fields.
    func upsertRecordings(_ recordings: [Recording]) async throws
}
