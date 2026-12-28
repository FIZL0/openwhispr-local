import Foundation

/// Runs a summary model on the phone's CPU, as `LlamaCleaner` does the cleanup models: iOS refuses GPU work from an app
/// in the background.
final class SummaryWriter: SummaryWriting, @unchecked Sendable {
  typealias Failure = SummaryFailure

  private let queue = DispatchQueue(label: "openwhispr-local.summary", qos: .userInitiated)
  /// Only used on `queue`.
  private var engine: LlamaEngine?
  private let lock = NSLock()
  private var running: StopFlag?

  private let model: SummaryModel
  private let residency: SummaryResidency
  private let log: @Sendable (String) -> Void

  init(_ model: SummaryModel, residency: SummaryResidency, log: @escaping @Sendable (String) -> Void) {
    self.model = model
    self.residency = residency
    self.log = log
  }

  /// Throws `Failure.interrupted` when `interrupt` ended it.
  func ask(_ prompt: CleanupPrompt) async throws -> String {
    let stop = StopFlag()
    lock.withLock { running = stop }
    defer { lock.withLock { if running === stop { running = nil } } }
    return try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { continuation in
        queue.async {
          continuation.resume(with: Result {
            do { return try self.write(prompt, stop) } catch {
              if stop.isRaised { throw Failure.interrupted }
              throw error
            }
          })
        }
      }
    } onCancel: {
      stop.raise()
    }
  }

  /// Stops what runs and gives the memory back. The next `ask` loads the model again.
  func interrupt() {
    lock.withLock { running?.raise() }
    queue.async { self.engine = nil }
  }

  private func write(_ prompt: CleanupPrompt, _ stop: StopFlag) throws -> String {
    if stop.isRaised { throw Failure.interrupted }
    TestInput.blockIfAsked(.summary)
    let engine = try self.engine ?? load()
    self.engine = engine
    let part = prompt.parts[0]
    let reply = try engine.complete(
      prompt.rendered(part), source: "", maxTokens: part.maxTokens, stop: stop, isDone: SummaryPrompt.isRepeating)
    let stats = engine.stats
    log(String(
      format: "summary: %d prompt tokens in %.1f s, %d reply tokens in %.1f s, memory %.0f MB, %.0f MB free",
      stats.promptTokens, stats.promptSeconds, stats.replyTokens, stats.replySeconds,
      Double(MemoryProbe.footprintBytes()) / 1_048_576, Double(MemoryProbe.availableBytes()) / 1_048_576))
    return stats.replyTokens < part.maxTokens ? reply : SummaryPrompt.wholeLines(reply)
  }

  private func load() throws -> LlamaEngine {
    // A memory warning that came just before this `ask`.
    guard residency.mayLoad(now: Date()) else { throw Failure.interrupted }
    let file = ModelFiles.folder.appendingPathComponent(model.fileName)
    guard FileManager.default.fileExists(atPath: file.path) else { throw Failure.missing }
    guard MemoryBudget.allowsNow(model.peer) else { throw Failure.memory }
    guard LlamaBackend.isReady else { throw Failure.backend }
    var settings = LlamaEngine.Settings()
    settings.threads = LlamaBackend.threads
    settings.maxGuess = 0  // a summary does not repeat its source
    return try LlamaEngine(path: file.path, settings: settings)
  }
}
