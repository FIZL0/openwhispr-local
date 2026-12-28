// B8's before and after: a meeting of about 20 s where the voice detector and Ribbon 1 never return the first time
// they are asked. It uses only what main had before the fix, and the app's own limits. See journal.md here.
import Foundation

private final class Calls: @unchecked Sendable {
  private let lock = NSLock()
  private var count = 0
  func isFirst() -> Bool { lock.withLock { count += 1; return count == 1 } }
}

private func hang() async { await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in } }

@main
enum HangTests {
  static func main() async {
    await Harness.test("a meeting goes on past a voice detector and a Ribbon 1 that hang") {
      let directory = FileManager.default.temporaryDirectory.appendingPathComponent("owl-" + UUID().uuidString)
      defer { try? FileManager.default.removeItem(at: directory) }
      let store = MeetingStore(directory: directory), meeting = Meeting(startedAt: Date())
      try store.add(meeting)
      let writer = try MeetingRecordingWriter(url: store.audio(meeting.id))
      let tone = (0..<20 * 16_000).map { Int16(sin(Float($0) * 0.2) * 16_000).littleEndian }
      writer.append(tone.withUnsafeBufferPointer { Data(buffer: $0) })
      writer.waitUntilWritten()
      writer.finish()

      let voice = Calls(), ribbon = Calls()
      let transcriber = MeetingTranscriber(
        store: store,
        onPhone: { _, _ in
          if ribbon.isFirst() { await hang() }
          return .init(text: "heard")
        },
        voiceScores: { _ in
          if voice.isFirst() { await hang() }
          return nil
        }, voiceFrame: 4096, language: "en", server: nil)
      let began = Date()
      do {
        try await withDeadline(150) { try await transcriber.run(meeting.id, isRecording: { false }) }
        print(String(format: "  the run ended after %.0f s", -began.timeIntervalSinceNow))
      } catch { expect(false, "the run to end; after \(Int(-began.timeIntervalSinceNow)) s: \(error)") }
      let chunks = store.chunks(meeting.id)
      print("  chunks: \(chunks.map { $0.failed ? "failed" : $0.text })")
      expectEqual(chunks.map(\.failed), [true, false])
    }
    Harness.finish("HangTests")
  }
}
