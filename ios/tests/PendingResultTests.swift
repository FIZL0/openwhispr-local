import Foundation

@main
struct PendingResultTests {
  static let start = Date(timeIntervalSince1970: 1_800_000_000)
  static func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

  /// Runs with the app's and the keyboard's view of one new directory.
  static func test(_ name: String, _ body: (_ app: PendingResultStore, _ keyboard: PendingResultStore) async throws -> Void) async {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("PendingResultTests-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: directory) }
    await Harness.test(name) {
      try await body(PendingResultStore(directory: directory), PendingResultStore(directory: directory))
    }
  }

  /// Runs with a channel whose posts call `onPost`.
  static func withChannel(onPost: @escaping () -> Void = {}, _ body: (IPCChannel) async throws -> Void) async rethrows {
    let suite = "PendingResultTests-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    try await body(IPCChannel(defaults: defaults, notifier: PostNotifier(onPost: onPost)))
  }

  static func result(_ text: String, raw: String, notes: [DictationNote] = [], id: UUID = UUID()) -> DictationResult {
    DictationResult(dictation: id, outcome: DictationOutcome(text: text, raw: raw, notes: notes))
  }

  static func main() async {
    await delivery()
    await expiry()
    await cleanup()
    Harness.finish("PendingResultTests")
  }

  static func delivery() async {
    await test("the result is saved before the keyboard is told") { app, keyboard in
      var savedAtPost: [String] = []
      try await withChannel(onPost: {
        savedAtPost = keyboard.toRedeliver(appIsAlive: true, now: at(0)).map(\.text)
      }) { channel in
        let sent = result("Hi there.", raw: "um hi there")
        try app.deliver(sent, over: channel, now: at(0))
        expectEqual(savedAtPost, ["Hi there."])
        expectEqual(channel.latest(DictationResult.self)?.message, sent)
      }
    }
    await test("a confirmed dictation is gone, others stay") { app, keyboard in
      try await withChannel { channel in
        let first = result("One.", raw: "one"), second = result("Two.", raw: "two")
        try app.deliver(first, over: channel, now: at(0))
        try app.deliver(second, over: channel, now: at(1))
        expectEqual(keyboard.toRedeliver(appIsAlive: true, now: at(2)).map(\.text), ["One.", "Two."])
        try keyboard.confirm(first.dictation)
        try keyboard.confirm(first.dictation)
        expectEqual(keyboard.toRedeliver(appIsAlive: true, now: at(2)).map(\.text), ["Two."])
        try keyboard.confirm(second.dictation)
        expectEqual(keyboard.toRedeliver(appIsAlive: true, now: at(2)), [])
        expectEqual(app.recent(now: at(100)), [])
      }
    }
    await test("no speech leaves nothing behind, and is still sent") { app, keyboard in
      try await withChannel { channel in
        try app.deliver(result(" \n", raw: ""), over: channel, now: at(0))
        expect(channel.latest(DictationResult.self) != nil, "a result message")
        expectEqual(keyboard.toRedeliver(appIsAlive: true, now: at(0)), [])
        expectEqual(app.recent(now: at(100)), [])
      }
    }
    await test("a result the word rules left empty still keeps its raw transcript") { app, _ in
      try await withChannel { channel in
        let saved = try app.deliver(result("", raw: "um"), over: channel, now: at(0))
        expect(saved, "saved")
        expectEqual(app.recent(now: at(31)).map(\.raw), ["um"])
      }
    }
    await Harness.test("a result that cannot be saved is still sent") {
      try await withChannel { channel in
        let store = PendingResultStore(directory: URL(fileURLWithPath: "/dev/null/PendingResults"))
        let saved = try store.deliver(result("Hi.", raw: "hi"), over: channel, now: at(0))
        expect(!saved, "to hear that it was not saved")
        expectEqual(channel.latest(DictationResult.self)?.message.text, "Hi.")
      }
    }
  }

  static func expiry() async {
    await test("inserted again for 30 s, then under Recent until removed") { app, keyboard in
      try await withChannel { channel in
        let first = result("One.", raw: "one"), second = result("Two.", raw: "two")
        try app.deliver(first, over: channel, now: at(0))
        expectEqual(keyboard.toRedeliver(appIsAlive: false, now: at(30)).map(\.text), ["One."])
        expectEqual(app.recent(now: at(30)), [])
        expectEqual(keyboard.toRedeliver(appIsAlive: false, now: at(30.5)), [])
        expectEqual(app.recent(now: at(30.5)).map(\.text), ["One."])

        try app.deliver(second, over: channel, now: at(40))
        expectEqual(app.recent(now: at(86_400)).map(\.text), ["Two.", "One."])
        try app.confirm(first.dictation)
        expectEqual(app.recent(now: at(86_400)).map(\.text), ["Two."])
      }
    }
    await test("a clock set back") { app, keyboard in
      try await withChannel { channel in
        try app.deliver(result("Hi.", raw: "hi"), over: channel, now: at(0))
        expectEqual(keyboard.toRedeliver(appIsAlive: true, now: at(-1)).count, 1)
        expectEqual(keyboard.toRedeliver(appIsAlive: true, now: at(-3600)), [])
        expectEqual(app.recent(now: at(-3600)).count, 1)
      }
    }
    await test("a file that cannot be read hides no other") { app, keyboard in
      try app.saveRaw("hi", dictation: UUID(), now: at(0))
      let broken = app.directory.appendingPathComponent("broken.json")
      try Data("{".utf8).write(to: broken)
      expectEqual(keyboard.toRedeliver(appIsAlive: false, now: at(0)).map(\.text), ["hi"])
      expect(FileManager.default.fileExists(atPath: broken.path), "the file is left alone")
    }
  }

  static func cleanup() async {
    await test("a failed cleanup keeps the raw transcript") { app, keyboard in
      let id = UUID()
      let pipeline = DictationPipeline(transcriber: Heard(text: "send it on friday"), cleaner: BrokenCleaner())
      let outcome = try await pipeline.run(
        DictationAudio(samples: [0]), options: DictationOptions(language: "en", mode: .polished)
      ) { step in
        if case .cleaning(let raw) = step { try? app.saveRaw(raw, dictation: id, now: at(0)) }
      }
      // Were the app ended here, the transcript would already be safe.
      expectEqual(keyboard.toRedeliver(appIsAlive: false, now: at(1)).map(\.raw), ["send it on friday"])

      try await withChannel { channel in
        try app.deliver(DictationResult(dictation: id, outcome: outcome), over: channel, now: at(2))
        let kept = keyboard.toRedeliver(appIsAlive: true, now: at(3))
        expectEqual(kept, [PendingResult(
          dictation: id, text: "send it on friday", raw: "send it on friday", notes: [.cleanupFailed], isCleaning: false,
          savedAt: at(2))])
      }
    }
    await test("the cleaned text takes the raw transcript's place") { app, keyboard in
      let id = UUID()
      try app.saveRaw("um hi", dictation: id, now: at(0))
      try await withChannel { channel in
        try app.deliver(result("Hi.", raw: "um hi", id: id), over: channel, now: at(40))
        let kept = keyboard.toRedeliver(appIsAlive: true, now: at(60))
        expectEqual(kept.map(\.text), ["Hi."])
        expectEqual(kept.map(\.raw), ["um hi"])
        expectEqual(kept.map(\.notes), [[]])
      }
    }
    await test("while cleanup runs the raw transcript is held back, unless the app is gone") { app, keyboard in
      let id = UUID()
      try app.saveRaw("um hi", dictation: id, now: at(0))
      expectEqual(app.recent(cleaning: id, now: at(31)), [])
      expectEqual(keyboard.toRedeliver(appIsAlive: true, now: at(6)), [])
      let rescued = keyboard.toRedeliver(appIsAlive: false, now: at(6))
      expectEqual(rescued.map(\.text), ["um hi"])
      expectEqual(rescued.map(\.notes), [[.cleanupFailed]])
      expectEqual(app.recent(now: at(31)).map(\.text), ["um hi"])
    }
  }
}

final class PostNotifier: IPCNotifier {
  private let onPost: () -> Void
  init(onPost: @escaping () -> Void) { self.onPost = onPost }
  func post(_ name: String) { onPost() }
  func observe(_ name: String, _ handler: @escaping () -> Void) {}
}

struct Heard: LocalTranscriber {
  let text: String
  func transcribe(_ audio: DictationAudio, language: String) async throws -> String { text }
}

struct BrokenCleaner: LocalCleaner {
  func downloaded() async -> Set<CleanupModel> { [.textEdit08B] }
  func load(_ model: CleanupModel) async throws {}
  func complete(_ prompt: String, maxTokens: Int) async throws -> String { throw CocoaError(.fileReadUnknown) }
  func unload() async {}
}
