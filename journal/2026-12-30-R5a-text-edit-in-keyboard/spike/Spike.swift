import CoreML
import FluidAudio
import Foundation
import os
import llama

/// Spike (R5a): one try of Text Edit inside the keyboard. The app writes `spike/config.json` in the App Group; the
/// keyboard runs it once in a fresh process, logs memory at each step, and ends the process. Never shipped.
struct SpikeConfig: Codable {
  var id = "none"
  var engine = "llama"
  var model = ""
  var ctx = 1024
  var batch = 64
  var ubatch = 64
  var guess = 0
  var outputs = 0
  var threads = 6
  var gpu = false
  var prefill = false
  var ribbon = true
  var set = true
  var units = "ane"
}

enum SpikeLog {
  static var folder: URL { AppGroup.folder!.appendingPathComponent("spike", isDirectory: true) }
  static let lock = NSLock()
  static var mb: (Int, Int) {
    (Int(MemoryProbe.footprintBytes() / 1_048_576), Int(MemoryProbe.availableBytes() / 1_048_576))
  }
  static func write(_ text: String) {
    lock.lock()
    defer { lock.unlock() }
    let line = "\(String(format: "%.3f", Date().timeIntervalSince1970)) pid \(getpid()) [mem \(mb.0) MB, free \(mb.1) MB] \(text)\n"
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let url = folder.appendingPathComponent("spike-log.txt")
    if let handle = try? FileHandle(forWritingTo: url) {
      _ = try? handle.seekToEnd()
      try? handle.write(contentsOf: Data(line.utf8))
      try? handle.close()
    } else {
      try? Data(line.utf8).write(to: url)
    }
  }

  /// Every 20 ms: a line whenever the peak grew by 2 MB, so that the log of a killed keyboard says how far it came.
  static var sampler: DispatchSourceTimer?
  static func watch() {
    var peak = 0
    let timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "spike.mem", qos: .userInteractive))
    timer.schedule(deadline: .now(), repeating: .milliseconds(20))
    timer.setEventHandler {
      let now = mb.0
      if now >= peak + 2 { peak = now; write("peak") }
    }
    timer.resume()
    sampler = timer
  }
}

private let spikeLlamaLog: ggml_log_callback = { _, text, _ in
  guard let text else { return }
  let line = String(cString: text).trimmingCharacters(in: .newlines)
  if line.contains("size") || line.contains("MiB") || line.contains("error") || line.contains("Metal") || line.contains("metal") {
    SpikeLog.write("llama: \(line)")
  }
}

/// llama.cpp behind the pipeline's cleaner, with the settings of one try.
final class SpikeLlama: LocalCleaner, @unchecked Sendable {
  let config: SpikeConfig
  private let queue = DispatchQueue(label: "spike.llama", qos: .userInitiated)
  private var engine: LlamaEngine?
  init(_ config: SpikeConfig) { self.config = config }

  func downloaded() async -> Set<CleanupModel> { [.textEdit08B] }

  func load(_ model: CleanupModel) async throws {
    try await run {
      if self.engine != nil { return }
      llama_log_set(spikeLlamaLog, nil)
      var backend = "none"
      let frameworks = Bundle.main.bundleURL.appendingPathComponent("../../Frameworks").standardizedFileURL.path
      for name in ["ggml_cpu_i8mm", "ggml_cpu_dotprod", "ggml_cpu_base"] where backend == "none" {
        SpikeLog.write("opening \(name)")
        if ggml_backend_load("\(frameworks)/\(name).framework/\(name)") != nil { backend = name }
      }
      SpikeLog.write("backend \(backend), metal devices=\(ggml_backend_dev_count())")
      var settings = LlamaEngine.Settings()
      settings.gpu = self.config.gpu
      settings.contextSize = self.config.ctx
      settings.batchSize = self.config.batch
      settings.ubatchSize = self.config.ubatch
      settings.maxGuess = self.config.guess
      settings.outputsMax = self.config.outputs
      settings.threads = Int32(self.config.threads)
      let path = AppGroup.folder!.appendingPathComponent("Models/\(self.config.model)").path
      SpikeLog.write("loading \(self.config.model) ctx=\(settings.contextSize) batch=\(settings.batchSize)/\(settings.ubatchSize) guess=\(settings.maxGuess) threads=\(settings.threads) gpu=\(settings.gpu)")
      let start = Date()
      self.engine = try LlamaEngine(path: path, settings: settings)
      SpikeLog.write(String(format: "loaded in %.2f s", -start.timeIntervalSinceNow))
    }
  }

  func complete(_ prompt: String, maxTokens: Int) async throws -> String {
    try await run {
      guard let engine = self.engine else { throw LlamaCleanerFailure.notLoaded }
      let source = prompt.range(of: "<transcript>\n", options: .backwards).map { String(prompt[$0.upperBound...]) } ?? ""
      let reply = try engine.complete(prompt, source: source, maxTokens: min(maxTokens, self.config.ctx / 2), stop: StopFlag())
      let s = engine.stats
      SpikeLog.write(String(format: "reply: %d prompt in %.2f s, %d tokens in %.2f s", s.promptTokens, s.promptSeconds, s.replyTokens, s.replySeconds))
      return reply
    }
  }

  func prefill(_ prefix: String) async {
    guard config.prefill else { return }
    try? await run { _ = try self.engine?.prefill(prefix, stop: StopFlag()); SpikeLog.write("prefilled") }
  }

  func unload() async {}

  private func run<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
    try await withCheckedThrowingContinuation { c in queue.async { c.resume(with: Result { try work() }) } }
  }
}

enum LlamaCleanerFailure: Error { case notLoaded }

private struct NoTranscriber: LocalTranscriber {
  func transcribe(_ audio: DictationAudio, language: String) async throws -> String { "" }
}

@MainActor
enum Spike {
  private static var started = false

  /// True when a try is waiting or running: the keyboard then does nothing else.
  static func runIfAsked(_ ribbonOfKeyboard: KeyboardTranscriber) -> Bool {
    if started { return true }
    guard let data = try? Data(contentsOf: SpikeLog.folder.appendingPathComponent("config.json")),
          let config = try? JSONDecoder().decode(SpikeConfig.self, from: data) else { return false }
    let done = SpikeLog.folder.appendingPathComponent("ran-\(config.id)")
    if FileManager.default.fileExists(atPath: done.path) { return false }
    started = true
    FileManager.default.createFile(atPath: done.path, contents: nil)
    SpikeLog.write("=== try \(config.id) engine=\(config.engine) ===")
    SpikeLog.watch()
    Task { await run(config, ribbonOfKeyboard); SpikeLog.write("=== end \(config.id) ==="); try? await Task.sleep(nanoseconds: 2_000_000_000); exit(0) }
    return true
  }

  /// Through the keyboard's own Ribbon 1, which `prepare` has already begun to load.
  private static func transcribe(_ transcriber: KeyboardTranscriber) async {
    let url = SpikeLog.folder.appendingPathComponent("sample.wav")
    do {
      let samples = try AudioConverter().resampleAudioFile(url)
      let start = Date()
      let text = try await transcriber.text(of: DictationAudio(samples: samples), language: "auto")
      SpikeLog.write(String(format: "ribbon transcribed %.1f s in %.2f s: ", Double(samples.count) / 16000, -start.timeIntervalSinceNow) + text)
    } catch { SpikeLog.write("ribbon failed: \(error)") }
  }

  private static func run(_ config: SpikeConfig, _ ribbonOfKeyboard: KeyboardTranscriber) async {
    // The first load of a build goes to Apple's recognizer: wait until Ribbon 1 itself is there.
    if config.ribbon { try? await Task.sleep(nanoseconds: 15_000_000_000); await transcribe(ribbonOfKeyboard) }
    SpikeLog.write("before the cleanup model")
    let cleaner: LocalCleaner
    if config.engine == "coreml" { cleaner = SpikeCoreML(config) } else { cleaner = SpikeLlama(config) }
    let pipeline = DictationPipeline(transcriber: NoTranscriber(), cleaner: cleaner, memoryBytes: 8 << 30, loadTimeout: 600)
    var options = DictationOptions()
    options.cleanupModel = .textEdit08B
    let set = (try? String(contentsOf: SpikeLog.folder.appendingPathComponent("set.tsv"), encoding: .utf8)) ?? ""
    var rows = set.split(separator: "\n").map { $0.split(separator: "\t", maxSplits: 1).map(String.init) }.filter { $0.count == 2 }
    if !config.set { rows = Array(rows.prefix(3)) }
    var lines = ""
    let out = SpikeLog.folder.appendingPathComponent("scores-\(config.id).txt")
    // Tells a jump tied to the keyboard's age from one tied to the model's load.
    if config.id.contains("wait") { try? await Task.sleep(nanoseconds: 30_000_000_000); SpikeLog.write("waited 30 s") }
    for row in rows {
      let start = Date()
      let outcome = await pipeline.cleanUp(heard: row[1], options: options)
      let notes = outcome.notes.map { "\($0)" }.joined(separator: ",")
      lines += "\(row[0])\t\(String(format: "%.2f", -start.timeIntervalSinceNow))\t\(notes)\t\(outcome.text.replacingOccurrences(of: "\n", with: "\\n"))\n"
      try? lines.write(to: out, atomically: true, encoding: .utf8)
      SpikeLog.write("did \(row[0]) in \(String(format: "%.2f", -start.timeIntervalSinceNow)) \(notes)")
    }
    try? (lines + "# done\n").write(to: out, atomically: true, encoding: .utf8)
    if config.ribbon { await transcribe(ribbonOfKeyboard) }  // both still loaded
    if config.id.contains("long") {
      // Longer takes with the cleanup model still loaded: 1, 2 and 5 minutes of the sample, repeated.
      let samples = (try? AudioConverter().resampleAudioFile(SpikeLog.folder.appendingPathComponent("sample.wav"))) ?? []
      for times in [4, 7, 18] {
        let audio = DictationAudio(samples: Array((0..<times).flatMap { _ in samples }))
        SpikeLog.write("long take \(Int(audio.duration)) s")
        let start = Date()
        do {
          let text = try await ribbonOfKeyboard.text(of: audio, language: "auto")
          SpikeLog.write(String(format: "long take transcribed in %.2f s, %d characters", -start.timeIntervalSinceNow, text.count))
          let cleaning = Date()
          let outcome = await pipeline.cleanUp(heard: text, options: options)
          SpikeLog.write(String(format: "long take cleaned in %.2f s, %d characters ", -cleaning.timeIntervalSinceNow, outcome.text.count) + outcome.notes.map { "\($0)" }.joined(separator: ","))
        } catch { SpikeLog.write("long take failed: \(error)") }
      }
    }
    SpikeLog.write("finished")
  }
}
