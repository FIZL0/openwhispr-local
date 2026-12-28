import Foundation

/// The Summary model's `ModelResidency`, shared by the finisher, which hears iOS's memory warnings, and the writer,
/// which asks it before it loads. For a while after a warning the Summary model stays out, whatever was loaded when it
/// came: unlike a dictation, a summary can wait.
final class SummaryResidency: @unchecked Sendable {
  private let lock = NSLock()
  private var residency = ModelResidency()

  func memoryWarning(now: Date) { lock.withLock { _ = residency.memoryWarning(now: now) } }

  func mayLoad(now: Date) -> Bool { lock.withLock { !residency.isCoolingDown(now: now) } }

  /// Until the Summary model may load. A new warning meanwhile makes it longer.
  func untilCooledDown(
    now: @Sendable () -> Date = { Date() },
    sleep: @Sendable () async throws -> Void = { try await Task.sleep(nanoseconds: 1_000_000_000) }
  ) async throws {
    while !mayLoad(now: now()) { try await sleep() }
  }
}
