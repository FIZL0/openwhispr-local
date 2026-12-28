import Foundation

struct DeadlineExceeded: Error {}

/// Runs `work` for at most `seconds`, then cancels it and throws `DeadlineExceeded` without waiting for it to stop:
/// a hung model or server must not hold back the raw transcript.
///
/// With `step` the time is counted in steps of that many seconds. Time in which iOS had the app suspended then counts
/// as one step at most, so work that was only suspended is not taken for hung.
func withDeadline<T: Sendable>(
  _ seconds: TimeInterval, step: TimeInterval = .infinity, _ work: @escaping @Sendable () async throws -> T
) async throws -> T {
  let race = Race<T>()
  return try await withTaskCancellationHandler {
    try await withCheckedThrowingContinuation { continuation in
      race.begin(continuation)
      let job = Task {
        do { race.finish(.success(try await work())) } catch { race.finish(.failure(error)) }
      }
      let timer = Task {
        var left = seconds
        while left > 0, !Task.isCancelled {
          try? await Task.sleep(nanoseconds: UInt64(min(left, step) * 1_000_000_000))
          left -= step
        }
        if !Task.isCancelled { race.finish(.failure(DeadlineExceeded())) }
      }
      race.onEnd { job.cancel(); timer.cancel() }
    }
  } onCancel: {
    race.finish(.failure(CancellationError()))
  }
}

/// Hands the first result to the continuation and drops the rest.
private final class Race<T: Sendable>: @unchecked Sendable {
  private let lock = NSLock()
  private var continuation: CheckedContinuation<T, Error>?
  private var result: Result<T, Error>?
  private var cleanup: (() -> Void)?

  func begin(_ continuation: CheckedContinuation<T, Error>) {
    lock.lock()
    let early = result
    if early == nil { self.continuation = continuation }
    lock.unlock()
    if let early { continuation.resume(with: early) }
  }

  func onEnd(_ cleanup: @escaping () -> Void) {
    lock.lock()
    let ended = result != nil
    if !ended { self.cleanup = cleanup }
    lock.unlock()
    if ended { cleanup() }
  }

  func finish(_ result: Result<T, Error>) {
    lock.lock()
    guard self.result == nil else { lock.unlock(); return }
    self.result = result
    let continuation = self.continuation
    let cleanup = self.cleanup
    self.continuation = nil
    self.cleanup = nil
    lock.unlock()
    continuation?.resume(with: result)
    cleanup?()
  }
}
