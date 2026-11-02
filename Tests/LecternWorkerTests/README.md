# LecternWorkerTests

Tests for the durable job queue and scheduler in `LecternWorker`. Every test
uses a fake clock and never waits in real time.

- `JobRepositoryTests`: enqueue dedupe, claim order and per-kind exclusion, requeue, and finishing a job that is not running.
- `JobRunnerTests`: running due jobs, retry backoff, giving up, one job per kind at a time, restart recovery in a file database that is removed afterwards, and the cap on interrupted runs.
- `JobSchedulerTests`: periodic jobs queued on their period, a queued job left alone, and a failed periodic job queued again.
- `RetryPolicyTests`: backoff doubling and its cap.
- `ToolCheckTests`: missing required and optional tools with a fake lookup, the default tool list, PATH search order with the Homebrew fallback, and the real lookup on a temporary folder with fake executables.
- `WorkerTestData.swift`: `FakeClock`, `FakeExecutor`, a `detroit(...)` time helper, and a temporary folder helper. Made-up values only.
