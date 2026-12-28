import Foundation
import llama

/// Runs the Text Edit models for the pipeline, on the phone's CPU: iOS refuses GPU work from an app in the background,
/// and a dictation is cleaned up while the person is in another app.
final class LlamaCleaner: LocalCleaner, @unchecked Sendable {
  enum Failure: Error { case missing, memory, backend, notLoaded }

  /// All llama.cpp work happens here, one job at a time.
  private let queue = DispatchQueue(label: "openwhispr-local.cleanup", qos: .userInitiated)
  // Only used on `queue`.
  private var engine: LlamaEngine?
  private var loaded: CleanupModel?

  private let lock = NSLock()
  /// The stop flags of the jobs that run or wait, so `unload` can end them all.
  private var jobs: [ObjectIdentifier: StopFlag] = [:]

  /// Whether this model fits in memory now.
  private let fits: @Sendable (CleanupModel) -> Bool
  private let log: @Sendable (String) -> Void

  init(fits: @escaping @Sendable (CleanupModel) -> Bool, log: @escaping @Sendable (String) -> Void) {
    self.fits = fits
    self.log = log
  }

  func downloaded() async -> Set<CleanupModel> { ModelFiles.downloadedCleanupModels() }

  func load(_ model: CleanupModel) async throws {
    try await run { stop in
      if self.loaded == model, self.engine != nil { return }
      self.engine = nil  // the old one first: two do not fit
      self.loaded = nil
      let file = ModelFiles.cleanup(model)
      guard FileManager.default.fileExists(atPath: file.path) else { throw Failure.missing }
      guard self.fits(model) else {
        self.log("\(model.title): not enough free memory")
        throw Failure.memory
      }
      guard LlamaBackend.isReady else { throw Failure.backend }
      let start = DispatchTime.now()
      var settings = LlamaEngine.Settings()
      settings.threads = LlamaBackend.threads
      let engine = try LlamaEngine(path: file.path, settings: settings)
      if stop.isRaised { throw CancellationError() }
      self.engine = engine
      self.loaded = model
      self.log("\(model.title) loaded in \(Self.seconds(since: start)), \(LlamaBackend.name), \(settings.threads) threads")
    }
  }

  func prefill(_ prefix: String) async {
    try? await run { stop in
      guard let engine = self.engine else { return }
      let start = DispatchTime.now()
      if try engine.prefill(prefix, stop: stop) { self.log("prompt start prefilled in \(Self.seconds(since: start))") }
    }
  }

  func complete(_ prompt: String, maxTokens: Int) async throws -> String {
    try await run { stop in
      guard let engine = self.engine else { throw Failure.notLoaded }
      let reply = try engine.complete(prompt, source: Self.transcript(in: prompt), maxTokens: maxTokens, stop: stop)
      let stats = engine.stats
      self.log(String(
        format: "cleanup: %d+%d prompt tokens in %.2f s, %d reply tokens in %.2f s (%d steps, %d of %d guesses right)",
        stats.prefilledTokens, stats.promptTokens - stats.prefilledTokens, stats.promptSeconds, stats.replyTokens,
        stats.replySeconds, stats.decodes, stats.acceptedTokens, stats.guessedTokens))
      return reply
    }
  }

  func unload() async {
    lock.lock()
    jobs.values.forEach { $0.raise() }
    lock.unlock()
    await withCheckedContinuation { done in
      queue.async {
        if let loaded = self.loaded { self.log("\(loaded.title) dropped") }
        self.engine = nil
        self.loaded = nil
        done.resume()
      }
    }
  }

  /// The words a reply is likely to repeat.
  static func transcript(in prompt: String) -> String {
    guard let start = prompt.range(of: "<transcript>\n", options: .backwards),
      let end = prompt.range(of: "\n</transcript>", range: start.upperBound..<prompt.endIndex)
    else { return "" }
    return String(prompt[start.upperBound..<end.lowerBound])
  }

  /// Runs `work` on the queue. Cancelling the task, or `unload`, raises its stop flag.
  private func run<T: Sendable>(_ work: @escaping @Sendable (StopFlag) throws -> T) async throws -> T {
    let stop = StopFlag()
    let key = ObjectIdentifier(stop)
    lock.withLock { jobs[key] = stop }
    defer { lock.withLock { jobs[key] = nil } }
    return try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { continuation in
        queue.async {
          continuation.resume(with: Result {
            if stop.isRaised { throw CancellationError() }
            return try work(stop)
          })
        }
      }
    } onCancel: {
      stop.raise()
    }
  }

  private static func seconds(since start: DispatchTime) -> String {
    String(format: "%.2f s", Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1e9)
  }
}

/// llama.cpp's CPU code comes in three builds (ios/llama.sh). This opens the best one the phone's chip can run.
enum LlamaBackend {
  /// The name of the build in use; "none" when none opened.
  static let name: String = {
    llama_log_set({ level, text, _ in
      guard level == GGML_LOG_LEVEL_ERROR, let text else { return }
      NSLog("llama.cpp: %@", String(cString: text))
    }, nil)
    for name in ["ggml_cpu_i8mm", "ggml_cpu_dotprod", "ggml_cpu_base"] {
      let path = "\(Bundle.main.privateFrameworksPath ?? "")/\(name).framework/\(name)"
      if ggml_backend_load(path) != nil { return name }  // nil when the chip lacks what it needs
    }
    return "none"
  }()

  static var isReady: Bool { name != "none" }

  /// All cores: checking guesses in batches gains from the slow ones too (iPhone 15 Pro, 2B: 1.4 s with all six, 1.9 s
  /// with the two fast ones).
  static let threads = Int32(max(1, ProcessInfo.processInfo.activeProcessorCount))
}
