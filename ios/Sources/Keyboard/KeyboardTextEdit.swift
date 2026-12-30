import Darwin
import Foundation
import llama
import os

/// Text Edit 0.8B in the dictation keyboard's own process, so that the app can stay closed. It is there only while it
/// cleans up a take: a keyboard may use 176 MB, and the recording and Ribbon 1 need theirs
/// (docs/research/text-edit-in-keyboard.md).
@MainActor
final class KeyboardTextEdit: TextEditModel {
  /// iOS makes a new view controller for each field in one process.
  static let shared = KeyboardTextEdit()

  private let guardian: RibbonKillGuard
  /// All llama.cpp work happens here, one job at a time.
  private let queue = DispatchQueue(label: "openwhispr-local.text-edit", qos: .userInitiated)
  private var running: StopFlag?
  /// Only for a test build (docs/device-testing.md). Never the text.
  private nonisolated let log = TestInput.isTestBuild ? Logger(subsystem: "OpenWhisprLocal", category: "speech") : nil
  private nonisolated let peak: MemoryPeak?

  private init() {
    peak = log.map { log in MemoryPeak { log.notice("\($0, privacy: .public)") } }
    guardian = RibbonKillGuard(
      .cleanup, defaults: AppGroup.defaults ?? .standard,
      build: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "")
    guardian.noteLaunch()
  }

  private static var models: URL? { AppGroup.folder?.appendingPathComponent("Models", isDirectory: true) }

  var isUsable: Bool {
    guard let models = Self.models, CleanupModel.downloaded(in: models).contains(TextEditInKeyboard.model) else { return false }
    return TextEditInKeyboard.fits(limit: TextEditInKeyboard.limit(in: AppGroup.defaults ?? .standard))
      && !guardian.isSetAside
  }

  /// Core ML needs the room while it loads Ribbon 1.
  var isReady: Bool { !KeyboardTranscriber.shared.isLoading }

  /// For `AppSettings.polishedCleanup`. Set aside, Text Edit does not fit here for now, and the app may be opened again.
  func note(limit: Int) {
    TextEditInKeyboard.note(limit: guardian.isSetAside ? 0 : limit, in: AppGroup.defaults ?? .standard)
  }

  /// How long to wait for the memory that Ribbon 1 and Metal give back.
  private static let roomWait: TimeInterval = 3

  private func makeRoom() async -> Bool {
    await KeyboardTranscriber.shared.rest()
    DotScopeMetalPipeline.letGo()
    let start = Date()
    while !Task.isCancelled {
      malloc_zone_pressure_relief(nil, 0)
      if TextEditInKeyboard.hasRoom(available: Int(MemoryProbe.availableBytes())) {
        note(String(format: "room for Text Edit after %.2f s", -start.timeIntervalSinceNow))
        return true
      }
      guard -start.timeIntervalSinceNow < Self.roomWait else { break }
      try? await Task.sleep(nanoseconds: 50_000_000)
    }
    note("no room for Text Edit")
    return false
  }

  func reply(to prompt: String, raw: String, maxTokens: Int) async throws -> String {
    guard let file = Self.models?.appendingPathComponent(TextEditInKeyboard.model.fileName) else { throw CancellationError() }
    if TestInput.keyboardCleanupFails { throw CancellationError() }
    defer { KeyboardTranscriber.shared.load() }
    guard await makeRoom() else { throw TextEditProblem.noMemory }
    let stop = StopFlag()
    running = stop
    guardian.begin()
    var worked = false
    defer {
      if running === stop { running = nil }
      guardian.end(worked: worked)
    }
    let reply = try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { continuation in
        queue.async { [self] in
          continuation.resume(with: Result { try run(file, prompt, raw: raw, maxTokens: maxTokens, stop: stop) })
        }
      }
    } onCancel: {
      stop.raise()
    }
    worked = true
    return reply
  }

  private nonisolated func run(_ file: URL, _ prompt: String, raw: String, maxTokens: Int, stop: StopFlag) throws -> String {
    // What was freed goes back to iOS, before and after: it counts until then.
    malloc_zone_pressure_relief(nil, 0)
    defer { malloc_zone_pressure_relief(nil, 0) }
    guard !stop.isRaised, KeyboardLlama.isReady else { throw CancellationError() }
    let start = Date()
    var settings = LlamaEngine.Settings()
    settings.threads = Int32(max(1, ProcessInfo.processInfo.activeProcessorCount))
    settings.contextSize = TextEditInKeyboard.contextSize
    settings.batchSize = TextEditInKeyboard.batchSize
    // A guess needs a copy of the model's state for each word, and room for more than one output.
    settings.maxGuess = 0
    settings.maxOutputs = 1
    let engine = try LlamaEngine(path: file.path, settings: settings) { try waitForMetal(stop) }
    let loaded = Date()
    note(String(format: "Text Edit loaded in %.2f s", loaded.timeIntervalSince(start)))
    guard try engine.hasRoom(for: prompt, source: raw) else { throw TextEditProblem.tooLong }
    if TestInput.keyboardCleanupDies { DispatchQueue.global().asyncAfter(deadline: .now() + 0.3) { kill(getpid(), SIGKILL) } }
    let reply = try engine.complete(prompt, source: raw, maxTokens: maxTokens, stop: stop)
    let stats = engine.stats
    note(String(
      format: "Text Edit cleaned %d characters to %d in %.2f s, %d prompt tokens in %.2f s, %d reply tokens in %.2f s, highest memory %.1f MB",
      raw.count, reply.count, -loaded.timeIntervalSinceNow, stats.promptTokens, stats.promptSeconds, stats.replyTokens,
      stats.replySeconds, peak?.highest ?? 0))
    return reply
  }

  /// Metal gives its 29 MB back about 2 s after the last frame. The model can load meanwhile: its context can't join them.
  private nonisolated func waitForMetal(_ stop: StopFlag) throws {
    malloc_zone_pressure_relief(nil, 0)
    let start = Date()
    while !TextEditInKeyboard.hasRoomForContext(available: Int(MemoryProbe.availableBytes()), waited: -start.timeIntervalSinceNow) {
      guard !stop.isRaised, -start.timeIntervalSinceNow < TextEditInKeyboard.longestWait + 0.5 else {
        throw stop.isRaised ? CancellationError() as Error : TextEditProblem.noMemory
      }
      Thread.sleep(forTimeInterval: 0.02)
    }
    note(String(format: "Text Edit's model there, waited %.2f s for memory", -start.timeIntervalSinceNow))
  }

  /// iOS warns from about 140 MB on, which the first keyboard after an update reaches. Once loaded, Text Edit takes a few
  /// MB more at most, so it goes on while the margin is there.
  func memoryWarning() {
    guard let running else { return }
    note("memory warning for Text Edit")
    if TextEditInKeyboard.mustStop(available: Int(MemoryProbe.availableBytes())) { running.raise() }
  }

  /// The take's own cancel stops the work. iOS ends hidden keyboards for reasons of its own.
  func disappear() { guardian.pause() }

  private nonisolated func note(_ text: String) {
    guard let log else { return }
    let megabytes = { (bytes: UInt64) in Double(bytes) / 1_048_576 }
    let memory = String(
      format: "memory %.0f MB, free %.0f MB", megabytes(MemoryProbe.footprintBytes()), megabytes(MemoryProbe.availableBytes()))
    log.notice("\(text, privacy: .public), \(memory, privacy: .public)")
  }
}

extension TextEditCleaner {
  static func onPhone(settings: AppSettings) -> TextEditCleaner {
    TextEditCleaner(
      model: KeyboardTextEdit.shared, other: KeyboardCleaner.onPhone(settings: settings), words: { settings.wordList },
      customPrompt: { settings.customCleanupPrompt },
      // Ribbon 1 loads in 0.4 s, but for 12 to 26 s after an update. Apple's model can do it meanwhile, where there is one.
      readyWait: { AppleModel.isOn ? 1 : 30 })
  }
}

/// llama.cpp's CPU code for the keyboard, as `LlamaBackend` in the app: the best of three builds the chip can run.
private enum KeyboardLlama {
  static let isReady: Bool = {
    llama_log_set({ _, _, _ in }, nil)
    // The keyboard is in the app's PlugIns.
    let frameworks = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("Frameworks", isDirectory: true)
    return ["i8mm", "dotprod", "base"].contains {
      ggml_backend_load(frameworks.appendingPathComponent("ggml_cpu_keyboard_\($0).framework/ggml_cpu_keyboard_\($0)").path) != nil
    }
  }()
}
