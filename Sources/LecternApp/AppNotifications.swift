import Foundation
import LecternCore
@preconcurrency import UserNotifications

/// One library row that arrived since the last snapshot: a new recording, or one whose transcript became final.
struct Arrival: Hashable {
    enum Kind: Hashable {
        case new
        case finalTranscript
    }

    let kind: Kind
    let row: LibraryRow
}

/// Notices about the library: which recordings arrived or got a final transcript between two snapshots, and posting them as notifications.
enum AppNotifications {
    /// The defaults key for the Settings switch. On by default.
    static let enabledKey = "notifyNewRecordings"

    /// Whether arrivals are posted. Reads the switch's saved value, and on when nothing is saved.
    static func isEnabled(_ defaults: UserDefaults) -> Bool {
        defaults.object(forKey: enabledKey) as? Bool ?? true
    }

    /// The library rows of these courses. `shown` false keeps every non-junk recording, hidden ones too, so a baseline doesn't count unhiding or a discussion section change as new. `shown` true applies each course's discussion choice and drops hidden recordings, as the library list does.
    static func rows(courses: [Course], store: LibraryStore, shown: Bool) async throws -> [LibraryRow] {
        let recordings = try await store.recordings(courseIDs: courses.map(\.id))
        return courses.flatMap { course in
            LibraryListing.rows(
                course: course,
                recordings: recordings.filter { $0.courseID == course.id },
                showAllSections: !shown,
                showHidden: !shown
            )
        }
    }

    /// What arrived between two snapshots. A nil `before` is the first snapshot, so nothing arrived yet. A row is new when `before` doesn't have it. Its transcript became final when it wasn't final before. Hidden rows never count.
    static func arrivals(before: [LibraryRow]?, after: [LibraryRow]) -> [Arrival] {
        guard let before else { return [] }
        let earlier = Dictionary(before.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return after.filter { !$0.isHidden }.compactMap { row in
            guard let old = earlier[row.id] else {
                return Arrival(kind: .new, row: row)
            }
            if old.transcriptState != .final, row.transcriptState == .final {
                return Arrival(kind: .finalTranscript, row: row)
            }
            return nil
        }
    }

    /// The notification's title: `New: EECS 484 · Lecture 06`, or `Final transcript: …` with the same name.
    static func title(for arrival: Arrival) -> String {
        let name = "\(arrival.row.courseCode) · \(LibraryCalendar.shortName(arrival.row))"
        switch arrival.kind {
        case .new: return "New: \(name)"
        case .finalTranscript: return "Final transcript: \(name)"
        }
    }

    /// Posts one notification per arrival when the switch is on. The first time one is sent, this asks for permission. Nothing is posted outside an app bundle, where the notification centre isn't available.
    @MainActor
    static func post(_ arrivals: [Arrival], defaults: UserDefaults) async {
        guard !arrivals.isEmpty, isEnabled(defaults), Bundle.main.bundleIdentifier != nil else { return }
        let center = UNUserNotificationCenter.current()
        guard await isAllowed(center) else { return }
        for arrival in arrivals {
            let content = UNMutableNotificationContent()
            content.title = title(for: arrival)
            content.sound = .default
            let request = UNNotificationRequest(
                identifier: "arrival-\(arrival.row.id)-\(arrival.kind)",
                content: content,
                trigger: nil
            )
            try? await center.add(request)
        }
    }

    /// Whether notifications may be shown. Asks once when the owner hasn't answered yet.
    @MainActor
    private static func isAllowed(_ center: UNUserNotificationCenter) async -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        case .authorized, .provisional:
            return true
        default:
            return false
        }
    }
}
