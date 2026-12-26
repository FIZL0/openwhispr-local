// sources: Sources/App/Recent/RecentDictations.swift
import Foundation

@main
struct RecentTests {
  static let start = Date(timeIntervalSince1970: 1_800_000_000)
  static let later = start.addingTimeInterval(PendingResult.redeliveryWindow + 1)

  static func test(_ name: String, _ body: (RecentDictations) throws -> Void) async {
    let id = "RecentTests-\(UUID().uuidString)"
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(id)
    let defaults = UserDefaults(suiteName: id)!
    defer {
      try? FileManager.default.removeItem(at: folder)
      defaults.removePersistentDomain(forName: id)
    }
    await Harness.test(name) {
      try body(RecentDictations(
        results: PendingResultStore(directory: folder), channel: IPCChannel(defaults: defaults, notifier: Silent())))
    }
  }

  static func entry(_ text: String, raw: String) -> PendingResult {
    PendingResult(dictation: UUID(), text: text, raw: raw, notes: [], isCleaning: false, savedAt: start)
  }

  static func main() async {
    await test("the dictation being cleaned up is left out until its cleanup ends") { recent in
      let running = UUID(), old = UUID()
      try recent.results.saveRaw("old", dictation: old, now: start)
      try recent.results.saveRaw("running", dictation: running, now: start)
      try recent.channel.send(SessionState(phase: .cleaning, dictation: running))
      expectEqual(recent.list(now: later).map(\.dictation), [old])
      // What an app killed in the middle of it says when it starts again.
      try recent.channel.send(SessionState(phase: .off, dictation: nil))
      expectEqual(Set(recent.list(now: later).map(\.dictation)), [old, running])
    }
    await test("only cleanup hides a dictation") { recent in
      let id = UUID()
      try recent.results.saveRaw("words", dictation: id, now: start)
      try recent.channel.send(SessionState(phase: .recording, dictation: id))
      expectEqual(recent.list(now: later).count, 1)
    }
    await test("a deleted dictation is gone, and deleting it again is fine") { recent in
      let id = UUID()
      try recent.results.saveRaw("words", dictation: id, now: start)
      try recent.delete(id)
      expectEqual(recent.list(now: later), [])
      try recent.delete(id)
    }
    await test("the raw transcript is shown beside the text only when it differs") { _ in
      expectEqual(entry("Hello.", raw: "um hello").recentText, "Hello.")
      expectEqual(entry("Hello.", raw: "um hello").recentRaw, "um hello")
      expectEqual(entry("hello", raw: "hello").recentRaw, nil)
    }
    await test("an empty text gives way to the raw transcript") { _ in
      expectEqual(entry(" \n", raw: "um").recentText, "um")
      expectEqual(entry("", raw: "um").recentRaw, nil)
    }
    Harness.finish("RecentTests")
  }
}

private final class Silent: IPCNotifier {
  func post(_ name: String) {}
  func observe(_ name: String, _ handler: @escaping () -> Void) {}
}
