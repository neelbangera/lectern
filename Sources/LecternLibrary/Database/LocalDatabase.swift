import Foundation
import GRDB

/// The app's local SQLite database: courses, recordings, settings, renames, playback cache, and jobs.
public struct LocalDatabase: Sendable {
    /// Queue that every repository call runs on.
    let queue: DatabaseQueue

    /// Opens the database file at `path`, creating its folder, and migrates it to the current schema.
    public init(path: String) throws {
        let folder = URL(fileURLWithPath: path).deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try self.init(queue: DatabaseQueue(path: path))
    }

    /// An empty database kept in memory and migrated to the current schema, for tests.
    public static func inMemory() throws -> LocalDatabase {
        try LocalDatabase(queue: DatabaseQueue())
    }

    /// Migrates the queue's database, then keeps the queue.
    private init(queue: DatabaseQueue) throws {
        try LocalDatabaseSchema.migrator().migrate(queue)
        self.queue = queue
    }
}

/// Errors from the local database that are not SQLite failures.
public enum LocalDatabaseError: Error, Equatable {
    /// No saved recording has this Leccap id.
    case unknownRecording(id: Int)
    /// No running job has this id.
    case jobNotRunning(id: Int)
    /// A stored value is not one the app can read, such as an unknown enum name.
    case invalidValue(column: String)
}

extension LocalDatabase {
    /// JSON text for a value kept in a column.
    static func encodeJSON(_ value: some Encodable) throws -> String {
        try String(decoding: JSONEncoder().encode(value), as: UTF8.self)
    }

    /// Reads a value from JSON text kept in a column.
    static func decodeJSON<Value: Decodable>(_ type: Value.Type, from text: String) throws -> Value {
        try JSONDecoder().decode(type, from: Data(text.utf8))
    }
}
