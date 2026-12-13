import Foundation
import LecternCore
import LecternLeccap
import LecternLibrary
import LecternSlides
import LecternWorker
import Synchronization

/// Something the background work tells the app.
enum PipelineEvent: Sendable {
    /// A sign-in expired or a job gave up.
    case service(ServiceEvent)
    /// A publish batch ended.
    case publish(PublishEvent)
    /// Saved courses or recordings changed, so the library should read them again.
    case libraryChanged
}

/// Hands each event to every listener. Listeners only hear events sent after they start listening.
final class PipelineEvents: Sendable {
    private let listeners = Mutex<[UUID: AsyncStream<PipelineEvent>.Continuation]>([:])

    /// The events from now on. The stream ends when its listener stops.
    func stream() -> AsyncStream<PipelineEvent> {
        let id = UUID()
        let (stream, continuation) = AsyncStream<PipelineEvent>.makeStream()
        continuation.onTermination = { [weak self] _ in
            _ = self?.listeners.withLock { $0.removeValue(forKey: id) }
        }
        listeners.withLock { $0[id] = continuation }
        return stream
    }

    /// Sends an event to every listener.
    func send(_ event: PipelineEvent) {
        for continuation in listeners.withLock({ Array($0.values) }) {
            continuation.yield(event)
        }
    }
}

/// The service events among the pipeline's events.
struct PipelineServiceEvents: ServiceEventSource {
    let pipeline: PipelineEvents

    func events() -> AsyncStream<ServiceEvent> {
        let source = pipeline.stream()
        return AsyncStream { continuation in
            let task = Task {
                for await case .service(let event) in source {
                    continuation.yield(event)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// The publish outcomes among the pipeline's events.
struct PipelinePublishEvents: PublishEventSource {
    let pipeline: PipelineEvents

    func events() -> AsyncStream<PublishEvent> {
        let source = pipeline.stream()
        return AsyncStream { continuation in
            let task = Task {
                for await case .publish(let event) in source {
                    continuation.yield(event)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// Schedules and runs the background jobs: discovery, transcripts, slides, and publishing.
///
/// Jobs live in the database queue, so they survive a relaunch. Kinds run side by side and each kind runs one job at a time. Jobs that need a sign-in wait while it is missing or expired, without using attempts; a job that finds its sign-in expired goes back to the queue as it was.
actor Pipeline {
    /// How often each periodic job runs.
    struct Periods: Sendable {
        var discover: TimeInterval = 3 * 3_600
        var checkCaptions: TimeInterval = 30 * 60
        var slides: TimeInterval = 3 * 3_600
        /// Slide checks in the two hours before a course's usual lecture time.
        var slidesBeforeLecture: TimeInterval = 30 * 60
        /// How long a job that failed for good waits before it may be queued again, such as a recording Leccap hadn't finished processing.
        var failedRetry: TimeInterval = 3_600
    }

    private let database: LocalDatabase
    private let work: PipelineWork
    private let events: PipelineEvents
    private let periods: Periods
    private let now: @Sendable () -> Date
    private let runner: JobRunner
    private var publisher: (any LibraryPublishing)?
    /// Sign-ins that are missing or expired. Their kinds wait.
    private var waitingFor: Set<SignInService>
    /// When each periodic job is next queued. Empty at launch, so every periodic job runs once at launch.
    private var nextDue: [PipelineJob: Date] = [:]
    /// Jobs to queue again once their running copy finishes, because something changed while they ran.
    private var again: Set<PipelineJob> = []
    /// Ids of failed jobs already reported, so each failure is reported once.
    private var reportedFailures: Set<Int> = []
    /// The owner's renames at the last check, or nil before the first. A change queues a publish.
    private var renames: [Int: String]?
    private var loop: Task<Void, Never>?
    /// The loop's wait between cycles, which `wake` ends early.
    private var nap: Task<Void, Never>?
    /// The longest wait between cycles. Periodic jobs and retries are due minutes apart, so a minute late costs nothing, and the app sleeps instead of checking every second.
    static let idleWait: Duration = .seconds(60)

    /// A pipeline on `database`. `signedIn` lists the sign-ins held at launch.
    init(
        database: LocalDatabase,
        work: PipelineWork,
        events: PipelineEvents,
        signedIn: Set<SignInService>,
        periods: Periods = Periods(),
        policy: RetryPolicy = .standard,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.database = database
        // Each slide sync's report becomes a service event, so the app's banners can show what needs checking.
        var work = work
        work.slideReport = { [events] course, report in
            events.send(.service(.slideReview(SlideReview(course: course, report: report))))
        }
        self.work = work
        self.events = events
        self.periods = periods
        self.now = now
        waitingFor = Set([SignInService.umich, .google]).subtracting(signedIn)
        let handler = JobHandler()
        runner = JobRunner(database: database, policy: policy, now: now) { record in
            try await handler.run(record)
        }
        handler.pipeline = self
    }

    /// Requeues jobs the last run left unfinished, queues what the saved recordings still need, and starts the loop.
    func start() {
        guard loop == nil else { return }
        _ = try? runner.recoverInterrupted()
        reportedFailures = Set((try? database.failedJobs().map(\.id)) ?? [])
        queuePendingWork()
        loop = Task { await self.runLoop() }
    }

    /// Stops the loop. Running jobs finish on their own.
    func stop() {
        loop?.cancel()
        nap?.cancel()
        loop = nil
    }

    /// Records a sign-in or sign-out. A new sign-in lets its waiting jobs run, and queues discovery or slide sync right away.
    func setSignedIn(_ signedIn: Bool, service: SignInService) {
        guard signedIn else {
            waitingFor.insert(service)
            return
        }
        waitingFor.remove(service)
        switch service {
        case .umich: nextDue[.discover] = nil
        case .google: nextDue = nextDue.filter { if case .syncSlides = $0.key { false } else { true } }
        }
        wake()
    }

    /// Uses `publisher` for publishing from now on, or turns publishing off with nil. Turning it on publishes the library.
    func setPublisher(_ publisher: (any LibraryPublishing)?) {
        self.publisher = publisher
        if publisher != nil {
            queue(.publish)
        }
    }

    /// Commits files already written into the checkout, such as the migration's.
    func publishWritten(_ paths: [String]) async {
        await publisher?.publish(paths.map { LibraryChange.written(path: $0) })
    }

    /// The owner changed which courses, sections, or slide folders are kept: queues their work, slide syncs, and a publish.
    func coursesChanged() {
        nextDue = nextDue.filter { if case .syncSlides = $0.key { false } else { true } }
        queuePendingWork()
        queue(.publish)
    }

    /// Checks for new recordings, captions, and slides now.
    func refresh() {
        nextDue = [:]
        wake()
    }

    /// Playback info for a recording: the cached copy, or else one product API call now, which is then cached.
    func playbackInfo(recordingID: Int) async throws -> PlaybackInfo {
        if let cached = try database.cachedPlaybackInfo(recordingID: recordingID) {
            return cached
        }
        _ = try await work.run(.resolve(recordingID: recordingID), publisher: nil)
        guard let info = try database.cachedPlaybackInfo(recordingID: recordingID) else {
            throw LeccapDiscoveryError.unexpectedResponse(step: "product")
        }
        queuePendingWork()
        return info
    }

    /// Runs one cycle now, ending the loop's wait.
    func wake() {
        nap?.cancel()
    }

    /// Runs one cycle, then waits up to `idleWait` or until woken, until stopped.
    private func runLoop() async {
        while !Task.isCancelled {
            cycle()
            let nap = Task { _ = try? await Task.sleep(for: Self.idleWait) }
            self.nap = nap
            await nap.value
            self.nap = nil
        }
    }

    /// Queues periodic jobs that are due and deferred jobs, starts any kind that has due work, and reports new failures.
    func cycle() {
        queuePeriodic()
        queueRenamePublish()
        for job in again where requeue(job) {
            again.remove(job)
        }
        let runner = runner
        // Each kind's running job blocks only that kind, so overlapping runs are safe and a long transcription never holds up the rest.
        // Failures are reported as soon as the jobs end, not at the next cycle, which may be a minute away.
        Task { [weak self] in
            try? await runner.runDue { [weak self] kind in await self?.isPaused(kind) ?? true }
            await self?.reportFailures()
        }
        reportFailures()
    }

    /// Whether a kind waits for a missing or expired sign-in.
    private func isPaused(_ kind: String) -> Bool {
        waitingFor.contains { PipelineJob.kinds(needing: $0).contains(kind) }
    }

    /// Runs one claimed job and queues what follows it.
    fileprivate func handle(_ record: JobRecord) async throws {
        guard let job = PipelineJob(kind: record.kind, key: record.key) else { return }
        // A job claimed just before its sign-in expired goes back to the queue.
        if isPaused(job.kind) {
            throw JobPaused()
        }
        do {
            let next = try await work.run(job, publisher: publisher)
            for followUp in next {
                queue(followUp)
            }
            if case .publish = job {} else {
                events.send(.libraryChanged)
            }
            if !next.isEmpty {
                wake()
            }
        } catch LeccapDiscoveryError.sessionExpired {
            // The job didn't fail on its own, so it waits for the new sign-in without using an attempt.
            expired(.umich)
            throw JobPaused()
        } catch GoogleError.signInNeeded {
            expired(.google)
            throw JobPaused()
        }
    }

    /// A sign-in stopped working: its jobs wait, and the app hears about it once.
    private func expired(_ service: SignInService) {
        guard waitingFor.insert(service).inserted else { return }
        events.send(.service(.sessionExpired(service)))
    }

    /// Queues the next job for each kept recording that has no final transcript.
    private func queuePendingWork() {
        guard let jobs = try? work.pendingWork() else { return }
        for job in jobs {
            queue(job)
        }
        if !jobs.isEmpty {
            wake()
        }
    }

    /// Queues a job once. Publishing is queued again even after it ran, since the library changed; one still running is queued again when it ends. A job that failed for good is queued again once `failedRetry` has passed since its last run.
    private func queue(_ job: PipelineJob) {
        let added = (try? database.enqueueJob(kind: job.kind, key: job.key, runAt: now())) ?? false
        if !added {
            if case .publish = job {
                if !requeue(job) { again.insert(job) }
            } else if let record = try? database.job(kind: job.kind, key: job.key), record.state == .failed,
                      now().timeIntervalSince(record.nextRunAt) >= periods.failedRetry {
                requeue(job)
            }
        }
        wake()
    }

    /// Queues a finished job again. Returns false while it is still queued or running.
    @discardableResult
    private func requeue(_ job: PipelineJob) -> Bool {
        if (try? database.requeueJob(kind: job.kind, key: job.key, runAt: now())) == true {
            return true
        }
        // Still queued counts as done; only a running job has to wait.
        return (try? database.job(kind: job.kind, key: job.key))?.state != .running
    }

    /// Queues each periodic job whose time has come: discovery, the caption check, and each followed course's slide folder.
    private func queuePeriodic() {
        let current = now()
        var periodic: [(PipelineJob, TimeInterval)] = [(.discover, periods.discover), (.checkCaptions, periods.checkCaptions)]
        for course in (try? database.courses()) ?? [] where course.isFollowed && course.slideFolderID != nil {
            let soon = Self.lectureSoon(course.sections, at: current, timeZone: work.timeZone)
            periodic.append((.syncSlides(courseID: course.id), soon ? periods.slidesBeforeLecture : periods.slides))
        }
        for (job, every) in periodic where (nextDue[job] ?? .distantPast) <= current {
            let queued = (try? database.enqueueJob(kind: job.kind, key: job.key, runAt: current)) ?? false
            if !queued {
                requeue(job)
            }
            nextDue[job] = current.addingTimeInterval(every)
        }
    }

    /// Queues a publish when the owner's renames changed since the last check, so a renamed recording's file moves with `git mv`. The first check only records them.
    func queueRenamePublish() {
        guard let current = try? database.renameOverrides() else { return }
        if let renames, renames != current {
            queue(.publish)
        }
        renames = current
    }

    /// Reports each job that failed for good since the last check.
    private func reportFailures() {
        guard let failed = try? database.failedJobs() else { return }
        let fresh = failed.filter { !reportedFailures.contains($0.id) }
        reportedFailures.formUnion(failed.map(\.id))
        if !fresh.isEmpty {
            events.send(.service(.jobFailedRepeatedly))
        }
    }

    /// Whether `date` falls in the two hours before a usual lecture start, on one of its usual weekdays.
    static func lectureSoon(_ sections: [CourseSection], at date: Date, timeZone: TimeZone) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.weekday, .hour, .minute], from: date)
        guard let weekdayIndex = parts.weekday, let hour = parts.hour, let minute = parts.minute else { return false }
        // Calendar weekdays start on Sunday as 1; `Weekday` starts on Monday.
        let weekday = Weekday.allCases[(weekdayIndex + 5) % 7]
        let minutes = hour * 60 + minute
        return sections.contains { section in
            guard section.kind == .lecture, let start = section.usualStart, section.usualWeekdays.contains(weekday) else {
                return false
            }
            let lectureMinutes = start.hour * 60 + start.minute
            return (lectureMinutes - 120...lectureMinutes).contains(minutes)
        }
    }
}

/// Passes the runner's claimed jobs to the pipeline. The runner is made before the pipeline exists, so this holds the link.
private final class JobHandler: @unchecked Sendable {
    weak var pipeline: Pipeline?

    func run(_ record: JobRecord) async throws {
        try await pipeline?.handle(record)
    }
}
