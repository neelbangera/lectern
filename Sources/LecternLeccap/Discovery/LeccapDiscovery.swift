import Foundation
import LecternCore

/// Canvas host for the course list and tool links.
private let canvasHost = "https://umich.instructure.com"
/// Leccap host for site pages and the product API.
private let leccapHost = "https://leccap.engin.umich.edu"
/// Courses per Canvas course-list page. A shorter page is the last one.
private let canvasPageSize = 50
/// Most course-list pages one pass reads. A server that keeps sending full pages ends the pass with `unexpectedResponse`.
let canvasCoursePageLimit = 10
/// Retries of one request after a 429 or 503 response. The first retry waits `spacing`, and each later one waits twice as long.
let backoffRetryLimit = 3

/// One discovery pass: Canvas courses with the recordings tool, then Leccap's site page for each followed course.
///
/// Requests run one at a time, with `spacing` before each one that reaches Leccap and the shorter `canvasSpacing` before each Canvas API call. The view-tracking `statsURL` is never requested. A pass stops at the first expired session or failed request. Whatever it already saved stays saved, and the next pass continues from there.
public struct LeccapDiscovery: Sendable {
    private let fetcher: any LeccapSessionFetcher
    private let store: any DiscoveryStore
    private let spacing: Duration
    private let canvasSpacing: Duration
    private let pause: @Sendable (Duration) async throws -> Void
    private let now: @Sendable () -> Date
    private let timeZone: TimeZone

    /// Creates a discovery pass. Tests pass a `pause` that records instead of waiting, and a `now` that fixes the clock an HTTP-date `Retry-After` is measured from.
    public init(
        fetcher: any LeccapSessionFetcher,
        store: any DiscoveryStore,
        spacing: Duration = .seconds(2),
        canvasSpacing: Duration = .milliseconds(250),
        pause: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        now: @escaping @Sendable () -> Date = { Date() },
        timeZone: TimeZone = TimeZone(identifier: "America/Detroit") ?? .current
    ) {
        self.fetcher = fetcher
        self.store = store
        self.spacing = spacing
        self.canvasSpacing = min(canvasSpacing, spacing)
        self.pause = pause
        self.now = now
        self.timeZone = timeZone
    }

    /// Refreshes every Canvas course that has the recordings tool, and returns the recordings that weren't saved before, in site-page order.
    ///
    /// Each such course is saved with its catalog fields, whether or not the owner follows it. A course already saved skips its tabs request. Only followed courses get Leccap requests. A followed course with no `sitekey` yet goes through first contact: the tool page, then one product call for the `sitekey`.
    public func discover() async throws -> [Recording] {
        var requests = Requests(fetcher: fetcher, spacing: spacing, canvasSpacing: canvasSpacing, pause: pause, now: now)
        var newRecordings: [Recording] = []
        for canvas in try await requests.canvasCourses() {
            guard let term = canvas.termName, let code = courseCode(canvas.code) else { continue }

            let savedCourse = try await storage { try await store.course(id: canvas.id) }
            let followed = savedCourse?.isFollowed ?? false
            var sitekey = savedCourse?.sitekey ?? ""
            // A saved course already had the recordings tool, so its tabs are read again only when first contact needs the tool page.
            var toolPath: String?
            if savedCourse == nil || (followed && sitekey.isEmpty) {
                toolPath = try await requests.recordingsToolPath(courseID: canvas.id)
                guard toolPath != nil else { continue }
            }
            var site: [SiteRecording] = []
            if followed {
                if sitekey.isEmpty, let toolPath {
                    // First contact: the tool page's launch returns the list, and one product call names the sitekey.
                    site = try await requests.sitePage(toolPath: toolPath)
                    if let first = site.first {
                        sitekey = try await requests.productSitekey(playerKey: first.playerKey)
                    }
                } else {
                    site = try await requests.sitePage(sitekey: sitekey)
                }
            }

            let known = try await storage { try await store.recordings(courseID: canvas.id) }
            let knownByID = Dictionary(known.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let named = RecordingNaming.name(
                courseCode: code,
                term: term,
                recordings: site.map { RawRecording(id: $0.id, title: $0.title, start: $0.start, fileUnder: $0.fileUnder) },
                timeZone: timeZone
            )
            let fresh = zip(site, named).map { page, name in
                let old = knownByID[page.id]
                return Recording(
                    id: page.id,
                    playerKey: page.playerKey,
                    courseID: canvas.id,
                    rawTitle: page.title,
                    fileUnder: page.fileUnder,
                    start: page.start,
                    // The site page has no length, so a recording keeps the length it already has.
                    duration: old?.duration ?? 0,
                    kind: name.kind,
                    section: name.section,
                    isJunk: name.isJunk,
                    isHidden: old?.isHidden ?? false,
                    number: name.number,
                    topic: name.topic,
                    renameOverride: old?.renameOverride,
                    captionStatus: page.hasCaptions ? "ready" : old?.captionStatus,
                    transcriptState: old?.transcriptState ?? .none
                )
            }

            let freshIDs = Set(fresh.map(\.id))
            let all = fresh + known.filter { !freshIDs.contains($0.id) }
            // Read the follow flag after the requests, so a change the owner made during the pass is kept.
            let current = try await storage { try await store.course(id: canvas.id) }
            let course = Course(
                id: canvas.id,
                code: code,
                slug: RecordingNaming.courseSlug(code: code),
                term: term,
                termSlug: RecordingNaming.termSlug(term: term),
                sitekey: sitekey,
                isFollowed: current?.isFollowed ?? false,
                discussionChoice: current?.discussionChoice ?? .all,
                slideFolderID: current?.slideFolderID,
                sections: SectionRules.sections(in: all, timeZone: timeZone)
            )
            try await storage { try await store.upsertCourse(course) }
            if !fresh.isEmpty {
                try await storage { try await store.upsertRecordings(fresh) }
            }
            newRecordings += fresh.filter { knownByID[$0.id] == nil }
        }
        return newRecordings
    }
}

/// The Canvas and Leccap calls one pass makes, one at a time. Every call after the first waits `spacing`, or `canvasSpacing` for a Canvas API call.
private struct Requests {
    let fetcher: any LeccapSessionFetcher
    let spacing: Duration
    /// The wait before a Canvas API call, which never reaches Leccap. Canvas tool pages launch into Leccap, so they wait `spacing`.
    let canvasSpacing: Duration
    let pause: @Sendable (Duration) async throws -> Void
    let now: @Sendable () -> Date
    var sent = 0

    /// The Canvas course list, with terms. Reads pages in order until one comes back short, and throws `unexpectedResponse` after `canvasCoursePageLimit` full pages.
    mutating func canvasCourses() async throws -> [CanvasCourse] {
        var courses: [CanvasCourse] = []
        for page in 1...canvasCoursePageLimit {
            let url = try requestURL(canvasHost, "/api/v1/courses", query: [
                URLQueryItem(name: "enrollment_state", value: "active"),
                URLQueryItem(name: "include[]", value: "term"),
                URLQueryItem(name: "per_page", value: String(canvasPageSize)),
                URLQueryItem(name: "page", value: String(page)),
            ])
            let data = try await fetch(url)
            let batch = try readable("course list") { try parseCanvasCourses(data) }
            courses += batch
            if batch.count < canvasPageSize {
                return courses
            }
        }
        throw LeccapDiscoveryError.unexpectedResponse(step: "course list")
    }

    /// The path of the course's "Lecture Recordings" tool, or nil when the course has none.
    mutating func recordingsToolPath(courseID: Int) async throws -> String? {
        let data = try await fetch(try requestURL(canvasHost, "/api/v1/courses/\(courseID)/tabs"))
        guard let path = try readable("course tabs", { try findRecordingsTool(tabsData: data) }) else {
            return nil
        }
        guard path.hasPrefix("/courses/") else {
            throw LeccapDiscoveryError.unexpectedResponse(step: "course tabs")
        }
        return path
    }

    /// The Leccap site page that the Canvas tool page returns on first contact.
    mutating func sitePage(toolPath: String) async throws -> [SiteRecording] {
        try await sitePage(fetchedFrom: requestURL(canvasHost, toolPath))
    }

    /// The Leccap site page for a course's `sitekey`.
    mutating func sitePage(sitekey: String) async throws -> [SiteRecording] {
        guard isSitekey(sitekey) else {
            throw LeccapDiscoveryError.unexpectedResponse(step: "sitekey")
        }
        return try await sitePage(fetchedFrom: requestURL(leccapHost, "/leccap/site/\(sitekey)"))
    }

    /// The `sitekey` of a recording's course, read from one product API call.
    mutating func productSitekey(playerKey: String) async throws -> String {
        let url = try requestURL(leccapHost, "/leccap/player/api/product/", query: [
            URLQueryItem(name: "rk", value: playerKey),
        ])
        let data = try await fetch(url)
        let sitekey = try readable("product") { try JSONDecoder().decode(ProductSitekey.self, from: data).sitekey }
        guard isSitekey(sitekey) else {
            throw LeccapDiscoveryError.unexpectedResponse(step: "product")
        }
        return sitekey
    }

    /// Fetches a site page and reads its recordings.
    private mutating func sitePage(fetchedFrom url: URL) async throws -> [SiteRecording] {
        let data = try await fetch(url)
        return try readable("site page") { try parseSitePage(html: String(decoding: data, as: UTF8.self)).recordings }
    }

    /// Fetches one page and returns its body. Waits `spacing` (or `canvasSpacing` for a Canvas API call) before every request but the first, and throws `sessionExpired` when the response shows the session has ended.
    ///
    /// A 429 or 503 is retried for the same URL up to `backoffRetryLimit` times. Each retry waits through `pause` for the `Retry-After` header when present, capped at the longest backoff, and otherwise for `spacing` times 1, 2, then 4. Session expiry is checked first and never retried. Any other status outside 2xx throws `requestFailed`.
    private mutating func fetch(_ url: URL) async throws -> Data {
        if sent > 0 {
            try await pause(url.host == canvasDomain && url.path.hasPrefix("/api/") ? canvasSpacing : spacing)
        }
        var retries = 0
        while true {
            sent += 1
            let response: FetchedResponse
            do {
                response = try await fetcher.fetch(url)
            } catch let error as LeccapDiscoveryError {
                throw error
            } catch let error as CancellationError {
                throw error
            } catch {
                throw LeccapDiscoveryError.requestFailed
            }
            let text = String(decoding: response.body, as: UTF8.self)
            if isSessionExpired(responseBody: text, finalURL: response.finalURL) {
                throw LeccapDiscoveryError.sessionExpired
            }
            guard [429, 503].contains(response.statusCode) else {
                guard (200..<300).contains(response.statusCode) else {
                    throw LeccapDiscoveryError.requestFailed
                }
                return response.body
            }
            guard retries < backoffRetryLimit else {
                throw LeccapDiscoveryError.requestFailed
            }
            let computed = spacing * (1 << retries)
            let longest = spacing * (1 << (backoffRetryLimit - 1))
            let wait = retryAfterDelay(response.headers, now: now()).map { min($0, longest) } ?? computed
            try await pause(wait)
            retries += 1
        }
    }
}

/// The `sitekey` field of a product API response; the rest of the response is not read here.
private struct ProductSitekey: Decodable {
    let sitekey: String
}

/// The department and number from a Canvas course code: `TEST 202` from `TEST 202 001 FA 2026`, or nil when there is none.
private func courseCode(_ canvasCode: String) -> String? {
    guard let match = canvasCode.prefixMatch(of: /([A-Za-z]+)\s+(\d+)/) else { return nil }
    return "\(match.1) \(match.2)"
}

/// Whether a value is a plausible Leccap sitekey, safe to put in a URL path.
private func isSitekey(_ value: String) -> Bool {
    !value.isEmpty && value.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
}

/// A request URL from a host, a path, and optional query items. Throws instead of trapping when they don't form a URL.
private func requestURL(_ host: String, _ path: String, query: [URLQueryItem] = []) throws -> URL {
    var components = URLComponents(string: host + path)
    if !query.isEmpty {
        components?.queryItems = query
    }
    guard let url = components?.url else {
        throw LeccapDiscoveryError.unexpectedResponse(step: "request URL")
    }
    return url
}

/// The wait a `Retry-After` header asks for, as delay seconds or an IMF-fixdate HTTP date measured from `now`. A date already past waits zero. Nil when the header is absent or in neither form.
private func retryAfterDelay(_ headers: [String: String], now: Date) -> Duration? {
    guard let value = headers.first(where: { $0.key.caseInsensitiveCompare("Retry-After") == .orderedSame })?.value else {
        return nil
    }
    let text = value.trimmingCharacters(in: .whitespaces)
    if let seconds = Int(text), seconds >= 0 {
        return .seconds(seconds)
    }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(identifier: "GMT")
    formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
    guard let date = formatter.date(from: text) else {
        return nil
    }
    return .seconds(Int(max(0, date.timeIntervalSince(now)).rounded(.up)))
}

/// Runs a parser and turns any failure into `unexpectedResponse`, so the parser's own message (which can carry data) is dropped.
private func readable<Value>(_ step: String, _ parse: () throws -> Value) throws -> Value {
    do {
        return try parse()
    } catch {
        throw LeccapDiscoveryError.unexpectedResponse(step: step)
    }
}

/// Runs one store call. Any failure except cancellation becomes `storageFailed`, because a store's own message can carry SQL or values.
private func storage<Value>(_ work: () async throws -> Value) async throws -> Value {
    do {
        return try await work()
    } catch let error as CancellationError {
        throw error
    } catch {
        throw LeccapDiscoveryError.storageFailed
    }
}
