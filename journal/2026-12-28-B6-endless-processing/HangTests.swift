// The bug as it was on main, with the app's own limits: a transcriber and a voice detector that never return. It needs
// nothing B6 added, so it also builds on the code before the fix, where every line fails. It takes about 2 minutes.
// Build it from ios/ in place of tests/SessionControllerTests.swift (see journal.md).
import Foundation

@MainActor
final class Mic: Capture {
  var onLevels: (([Float]) -> Void)?
  var onLost: (() -> Void)?
  var onBack: (() -> Void)?
  let samples = (0..<32_000).map { sin(Float($0) * 0.2) * 0.5 }
  func open() async throws {}
  func begin() {}
  func finish() async -> DictationAudio { DictationAudio(samples: samples) }
  func sound(from start: Int) -> [Float] { [] }
  func close() {}
  func pause() {}
}
/// Hangs once: the first dictation's call never returns.
final class Once: @unchecked Sendable {
  private let lock = NSLock()
  private var used = false
  func hang() async {
    let first = lock.withLock { defer { used = true }; return !used }
    if first { await withUnsafeContinuation { (_: UnsafeContinuation<Void, Never>) in } }
  }
}
struct Speech: LocalTranscriber {
  let once = Once()
  func transcribe(_ audio: DictationAudio, language: String) async throws -> String { await once.hang(); return "hello there" }
}
struct NoCleaner: LocalCleaner {
  func downloaded() async -> Set<CleanupModel> { [] }
  func load(_ model: CleanupModel) async throws {}
  func complete(_ prompt: String, maxTokens: Int) async throws -> String { "" }
  func unload() async {}
}
final class Loop: IPCNotifier {
  var handlers: [String: [() -> Void]] = [:]
  func post(_ name: String) { handlers[name]?.forEach { $0() } }
  func observe(_ name: String, _ handler: @escaping () -> Void) { handlers[name, default: []].append(handler) }
}

@main
@MainActor
struct HangTests {
  static func main() async {
    await Harness.test("a transcriber and a voice detector that never return, then a second dictation") {
      let suite = "hang-" + UUID().uuidString, defaults = UserDefaults(suiteName: suite)!
      defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
      let channel = IPCChannel(defaults: defaults, notifier: Loop()), voice = Once()
      let folder = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
      let session = SessionController(.init(
        capture: Mic(), pipeline: DictationPipeline(transcriber: Speech(), cleaner: NoCleaner()), channel: channel,
        defaults: defaults, settings: AppSettings(defaults: defaults), results: PendingResultStore(directory: folder),
        canTranscribe: { true }, warmUp: {}, coolDown: {}, voiceScores: { _ in await voice.hang(); return nil },
        voiceFrame: 4096, stayAwake: { {} }))
      @MainActor func dictate() async -> UUID {
        let id = UUID()
        try! channel.send(StartDictation(dictation: id, language: "auto", mode: .polished))
        try! channel.send(StopDictation(dictation: id))
        let start = Date()
        while session.phase != .ready, -start.timeIntervalSinceNow < 120 {
          session.tick()
          try? await Task.sleep(nanoseconds: 1_000_000_000)
        }
        print(String(format: "  the app says \(session.phase) after %.0f s", -start.timeIntervalSinceNow))
        return id
      }
      await session.open()
      let first = await dictate()
      expectEqual(session.phase, .ready)
      expectEqual(channel.latest(DictationError.self)?.message.dictation, first)
      print("  the keyboard is told: \(channel.latest(DictationError.self)?.message.message ?? "nothing")")
      let second = await dictate()
      expectEqual(channel.latest(DictationResult.self)?.message.dictation, second)
    }
    Harness.finish("HangTests")
  }
}
