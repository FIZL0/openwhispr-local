// sources: Sources/App/Meetings/Recording/Meeting.swift Sources/App/Meetings/Recording/MeetingStore.swift
// sources: Sources/App/Meetings/Recording/MeetingRecovery.swift Sources/App/Meetings/Recording/MeetingAudio.swift
// sources: Sources/App/Meetings/Recording/MeetingTranscriber.swift Sources/App/Meetings/Recording/WavHeader.swift
// sources: Sources/App/Meetings/Recording/MeetingRecordingWriter.swift
// sources: Sources/App/Meetings/Recording/CaptureHealthPolicy.swift
// sources: Sources/App/Meetings/Recording/InterruptionWait.swift
// sources: Sources/App/Session/SessionController.swift Sources/App/Session/LiveChunks.swift Sources/App/Session/DictationTimings.swift Sources/App/Session/WarmMic.swift Sources/App/Session/StayReady.swift Sources/App/Session/ModelResidency.swift
//
// The cases for the writer and the health policy are taken from OpenWhispr, openwhispr-mobile/modules/
// live-pcm-streaming/tests/ (commit 41454d8). MIT License, Copyright (c) 2026 Gizmo Labs Inc. See NOTICE.
import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

private let rate = 16_000

/// `seconds` of a loud tone, or of silence.
private func sound(_ seconds: Double, loud: Bool = true) -> [Float] {
  (0..<Int(seconds * Double(rate))).map { loud ? sin(Float($0) * 0.2) * 0.5 : 0 }
}

private func pcm(_ samples: [Float]) -> Data {
  samples.map { Int16($0 * 32767).littleEndian }.withUnsafeBufferPointer { Data(buffer: $0) }
}

private final class Locked<Value>: @unchecked Sendable {
  private let lock = NSLock()
  private var stored: Value
  init(_ value: Value) { stored = value }
  var value: Value {
    get { lock.withLock { stored } }
    set { lock.withLock { stored = newValue } }
  }
  func change<T>(_ body: (inout Value) -> T) -> T { lock.withLock { body(&stored) } }
}

/// As a call that hangs in Core ML: it does not hear that it is cancelled either.
private func never() async {
  await withUnsafeContinuation { (_: UnsafeContinuation<Void, Never>) in }
}

private struct Server: HTTPTransport {
  let answer: @Sendable () throws -> String
  func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
    let text = try answer()
    return (
      Data("{\"text\":\"\(text)\"}".utf8),
      HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
  }
}

/// A store in a folder of its own, with a meeting in it.
private final class Rig {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent("owl-" + UUID().uuidString)
  let store: MeetingStore
  let id: UUID
  var writer: MeetingRecordingWriter!
  /// The seconds of each clip the phone was asked to transcribe.
  let heard = Locked<[Double]>([])
  let failing = Locked<Set<Int>>([])
  /// These clips never come back, and the voice detector never does when `voiceHangs`.
  let hanging = Locked<Set<Int>>([])
  let voiceHangs = Locked(false)
  let voiceAsked = Locked(0)
  /// "ribbon" or "voice", each time one is let go of.
  let givenUp = Locked<[String]>([])

  init() throws {
    store = MeetingStore(directory: directory)
    let meeting = Meeting(startedAt: Date())
    id = meeting.id
    try store.add(meeting)
    writer = try MeetingRecordingWriter(url: store.audio(id))
  }
  deinit { try? FileManager.default.removeItem(at: directory) }

  func record(_ samples: [Float]) {
    writer.append(pcm(samples))
    writer.waitUntilWritten()
  }

  /// Clip number n is transcribed as "part n", or fails when `failing` has n.
  func transcriber(server: (@Sendable () throws -> String)? = nil) -> MeetingTranscriber {
    MeetingTranscriber(
      store: store,
      onPhone: { [heard, failing, hanging] audio, _ in
        let n = heard.change { $0.append(audio.duration); return $0.count }
        if hanging.value.contains(n) { await never() }
        if failing.value.contains(n) { throw CocoaError(.featureUnsupported) }
        return .init(text: "part \(n)", words: [MeetingWord(text: "part", start: 1, end: 1.5)])
      },
      voiceScores: { [voiceHangs, voiceAsked] _ in
        voiceAsked.change { $0 += 1 }
        if voiceHangs.value { await never() }
        return nil
      }, voiceFrame: 4096, language: "en",
      server: server == nil ? nil : RemoteServer(address: "http://desk:1"),
      client: RemoteClient(transport: Server(answer: server ?? { "" })), pollSeconds: 0.01,
      giveUp: { [givenUp] in givenUp.change { $0.append("ribbon") } },
      giveUpVoiceDetector: { [givenUp] in givenUp.change { $0.append("voice") } },
      limits: SpeechLimits(voice: 0.3, transcription: 0.5, load: 0, lengthShare: 0))
  }

  var texts: [String] { store.chunks(id).map(\.text) }
  /// Every chunk begins where the one before ended, and the last ends with the recording.
  func expectCovered(line: Int = #line) {
    var end = 0.0
    for chunk in store.chunks(id) {
      expect(abs(chunk.start - end) < 0.001, "a chunk at \(end), got \(chunk.start)", line: line)
      end = chunk.end
    }
    expect(abs(end - MeetingAudio.seconds(of: store.audio(id))) < 0.001, "chunks up to the end, got \(end)", line: line)
  }
}

@main
enum MeetingTests {
  static func main() async {
    await chunking()
    await transcribing()
    await hanging()
    await storing()
    await recovering()
    await writing()
    await health()
    Harness.finish("MeetingTests")
  }

  static func chunking() async {
    await Harness.test("waits for a whole stretch, unless the recording has ended") {
      expectEqual(MeetingChunker.cut(sound(14.9), isLast: false), nil)
      expectEqual(MeetingChunker.cut(sound(14.9), isLast: true), Int(14.9 * 16_000))
      expect(MeetingChunker.cut(sound(15), isLast: false) != nil)
    }
    await Harness.test("cuts in the pause") {
      let cut = MeetingChunker.cut(sound(9) + sound(0.5, loud: false) + sound(5.5), isLast: false) ?? 0
      expect(cut > 9 * rate && cut < Int(9.5 * 16_000), "a cut between 9 and 9.5 s, got \(Double(cut) / 16_000)")
    }
    await Harness.test("a pause too early in it is left alone") {
      let cut = MeetingChunker.cut(sound(2) + sound(1, loud: false) + sound(12), isLast: false) ?? 0
      expect(cut >= MeetingChunker.shortest && cut <= MeetingChunker.longest, "got \(cut)")
    }
    await Harness.test("of equally quiet places the latest") {
      let cut = MeetingChunker.cut(sound(15, loud: false), isLast: false) ?? 0
      expect(cut > 14 * rate && cut <= 15 * rate, "got \(cut)")
    }
  }

  static func transcribing() async {
    await Harness.test("covers the whole recording, with word times from its start") {
      let rig = try Rig()
      for _ in 0..<4 { rig.record(sound(9) + sound(1, loud: false)) }
      rig.writer.finish()
      try await rig.transcriber().run(rig.id, isRecording: { false })
      rig.expectCovered()
      let chunks = rig.store.chunks(rig.id)
      expect(chunks.count >= 4, "4 chunks or more, got \(chunks.count)")
      expect(rig.heard.value.allSatisfy { $0 <= 15 }, "no clip over 15 s")
      expectEqual(chunks[1].words.first?.start, chunks[1].start + 1)
    }
    await Harness.test("follows a recording that is still going on") {
      let rig = try Rig()
      let isRecording = Locked(true)
      rig.record(sound(16))
      let run = Task { try await rig.transcriber().run(rig.id, isRecording: { isRecording.value }) }
      while rig.texts.isEmpty { try await Task.sleep(nanoseconds: 5_000_000) }
      expectEqual(rig.texts, ["part 1"])
      rig.record(sound(3))
      rig.writer.finish()
      isRecording.value = false
      try await run.value
      rig.expectCovered()
    }
    await Harness.test("goes on where the transcript ends") {
      let rig = try Rig()
      rig.record(sound(30))
      rig.writer.finish()
      try rig.store.append(MeetingChunk(start: 0, end: 12.5, text: "before"), to: rig.id)
      try await rig.transcriber().run(rig.id, isRecording: { false })
      expectEqual(rig.texts.first, "before")
      rig.expectCovered()
    }
    await Harness.test("silence is not transcribed") {
      let rig = try Rig()
      rig.record(sound(20, loud: false))
      rig.writer.finish()
      try await rig.transcriber().run(rig.id, isRecording: { false })
      expect(rig.heard.value.isEmpty)
      expect(rig.texts.allSatisfy(\.isEmpty))
      rig.expectCovered()
    }
    await Harness.test("a short last piece is filled up for Ribbon 1") {
      let rig = try Rig()
      rig.record(sound(0.6))
      rig.writer.finish()
      try await rig.transcriber().run(rig.id, isRecording: { false })
      expectEqual(rig.heard.value, [1.5])
      rig.expectCovered()
    }
    await Harness.test("one chunk that fails is marked, and the rest goes on") {
      let rig = try Rig()
      rig.failing.value = [2]
      rig.record(sound(50))
      rig.writer.finish()
      try await rig.transcriber().run(rig.id, isRecording: { false })
      expectEqual(rig.store.chunks(rig.id).map(\.failed).prefix(3), [false, true, false])
      rig.expectCovered()
    }
    await Harness.test("two in a row stop it, and both are left for the next try") {
      let rig = try Rig()
      rig.failing.value = [2, 3]
      rig.record(sound(60))
      rig.writer.finish()
      await expectThrows(CocoaError(.featureUnsupported)) {
        try await rig.transcriber().run(rig.id, isRecording: { false })
      }
      expectEqual(rig.texts, ["part 1"])
      try await rig.transcriber().run(rig.id, isRecording: { false })
      expect(!rig.store.chunks(rig.id).contains(where: \.failed))
      rig.expectCovered()
    }
    await Harness.test("chunks that always fail do not hold up the rest") {
      let rig = try Rig()
      rig.failing.value = [2, 3, 4, 5]
      rig.record(sound(100))
      rig.writer.finish()
      await expectThrows(CocoaError(.featureUnsupported)) {
        try await rig.transcriber().run(rig.id, isRecording: { false })
      }
      try await rig.transcriber().run(rig.id, skipsFailures: true, isRecording: { false })
      expectEqual(rig.store.chunks(rig.id).map(\.failed).prefix(4), [false, true, true, false])
      rig.expectCovered()
    }
    await Harness.test("a model that broke loses nothing, also when failures are skipped") {
      let rig = try Rig()
      rig.failing.value = Set(2...40)
      rig.record(sound(100))
      rig.writer.finish()
      for skips in [false, true] {
        await expectThrows(CocoaError(.featureUnsupported)) {
          try await rig.transcriber().run(rig.id, skipsFailures: skips, isRecording: { false })
        }
      }
      expectEqual(rig.texts, ["part 1"])
    }
    await Harness.test("a recording of one chunk that fails is not called done") {
      let rig = try Rig()
      rig.failing.value = [1]
      rig.record(sound(5))
      rig.writer.finish()
      await expectThrows(CocoaError(.featureUnsupported)) {
        try await rig.transcriber().run(rig.id, isRecording: { false })
      }
      expect(rig.texts.isEmpty)
    }
    await Harness.test("the server goes first") {
      let rig = try Rig()
      rig.record(sound(20))
      rig.writer.finish()
      try await rig.transcriber(server: { "from the desk" }).run(rig.id, isRecording: { false })
      expect(rig.heard.value.isEmpty)
      expect(rig.texts.allSatisfy { $0 == "from the desk" })
      rig.expectCovered()
    }
    await Harness.test("a server that is down is asked once, then the phone does it") {
      let rig = try Rig()
      let asked = Locked(0)
      rig.record(sound(50))
      rig.writer.finish()
      try await rig.transcriber(server: { asked.change { $0 += 1 }; throw URLError(.cannotConnectToHost) })
        .run(rig.id, isRecording: { false })
      expectEqual(asked.value, 1)
      expectEqual(rig.texts.first, "part 1")
      rig.expectCovered()
    }
  }

  static func hanging() async {
    await Harness.test("a voice detector and a Ribbon 1 that hang: the chunk has failed, and the rest goes on") {
      let rig = try Rig()
      rig.voiceHangs.value = true
      rig.hanging.value = [2]
      rig.record(sound(60))
      rig.writer.finish()
      try await rig.transcriber().run(rig.id, isRecording: { false })
      expectEqual(rig.store.chunks(rig.id).map(\.failed).prefix(3), [false, true, false])
      rig.expectCovered()
      // The voice detector is not waited for at every chunk.
      expectEqual(rig.givenUp.value, ["voice", "voice", "ribbon"])
      expectEqual(rig.voiceAsked.value, MeetingTranscriber.mostVoiceHangs)
    }
    await Harness.test("two hangs in a row stop it, and the retry goes on past them") {
      let rig = try Rig()
      rig.hanging.value = [2, 3, 4, 5]
      rig.record(sound(100))
      rig.writer.finish()
      do {
        try await rig.transcriber().run(rig.id, isRecording: { false })
        expect(false, "to throw")
      } catch { expect(error is DeadlineExceeded, "DeadlineExceeded, got \(error)") }
      expectEqual(rig.texts, ["part 1"])
      try await rig.transcriber().run(rig.id, skipsFailures: true, isRecording: { false })
      expectEqual(rig.store.chunks(rig.id).map(\.failed).prefix(4), [false, true, true, false])
      rig.expectCovered()
    }
    await Harness.test("a Ribbon 1 that always hangs ends the retry too, and loses nothing") {
      let rig = try Rig()
      rig.hanging.value = Set(2...40)
      rig.record(sound(100))
      rig.writer.finish()
      do {
        try await rig.transcriber().run(rig.id, skipsFailures: true, isRecording: { false })
        expect(false, "to throw")
      } catch { expect(error is DeadlineExceeded, "DeadlineExceeded, got \(error)") }
      expectEqual(rig.givenUp.value.count, MeetingTranscriber.mostHangs)
      expectEqual(rig.texts, ["part 1"])
    }
    await Harness.test("the server heard nothing and Ribbon 1 hangs: failed, not silence") {
      let rig = try Rig()
      rig.hanging.value = [1]
      rig.record(sound(40))
      rig.writer.finish()
      try await rig.transcriber(server: { "" }).run(rig.id, isRecording: { false })
      expectEqual(rig.store.chunks(rig.id).map(\.failed).prefix(2), [true, false])
    }
    await Harness.test("a meeting deleted while Ribbon 1 hangs: the run ends") {
      let rig = try Rig()
      rig.hanging.value = [1]
      rig.record(sound(5))
      rig.writer.finish()
      let run = Task { try await rig.transcriber().run(rig.id, isRecording: { false }) }
      while rig.heard.value.isEmpty { try await Task.sleep(nanoseconds: 5_000_000) }
      run.cancel()
      do { try await run.value; expect(false, "to throw") } catch { expect(error is CancellationError, "cancelled, got \(error)") }
    }
    await Harness.test("work that was only suspended with the app is not taken for hung") {
      // Stops this program for 1.5 s, as iOS does with an app in the background.
      let me = ProcessInfo.processInfo.processIdentifier
      let shell = Process()
      shell.executableURL = URL(fileURLWithPath: "/bin/sh")
      shell.arguments = ["-c", "sleep 0.1; kill -STOP \(me); sleep 1.5; kill -CONT \(me)"]
      try shell.run()
      let began = Date()
      let steps = try await withDeadline(1, step: 0.05) {
        for _ in 0..<6 { try await Task.sleep(nanoseconds: 50_000_000) }
        return 6
      }
      expectEqual(steps, 6)
      expect(-began.timeIntervalSinceNow >= 1.4, "to have been stopped meanwhile")
    }
  }

  static func storing() async {
    await Harness.test("what was saved is there after a restart, newest first") {
      let rig = try Rig()
      let later = Meeting(startedAt: Date() + 60)
      try rig.store.add(later)
      rig.store.update(rig.id) { ($0.title, $0.status) = ("Budget", .done) }
      let again = MeetingStore(directory: rig.directory)
      expectEqual(again.all, rig.store.all)
      expectEqual(again.all.map(\.id), [later.id, rig.id])
      expectEqual(again.meeting(rig.id)?.title, "Budget")
    }
    await Harness.test("deleting takes the recording and the transcript with it") {
      let rig = try Rig()
      rig.record(sound(1))
      try rig.store.append(MeetingChunk(start: 0, end: 1, text: "a"), to: rig.id)
      try rig.store.delete(rig.id)
      expect(!FileManager.default.fileExists(atPath: rig.store.folder(rig.id).path))
      expect(MeetingStore(directory: rig.directory).all.isEmpty)
    }
    await Harness.test("a line cut off by a kill costs only itself") {
      let rig = try Rig()
      try rig.store.append(MeetingChunk(start: 0, end: 10, text: "one"), to: rig.id)
      let file = rig.store.folder(rig.id).appendingPathComponent("transcript.jsonl")
      let handle = try FileHandle(forWritingTo: file)
      try handle.seekToEnd()
      try handle.write(contentsOf: Data("{\"start\":10,\"en".utf8))
      try handle.close()
      expectEqual(rig.texts, ["one"])
      try rig.store.append(MeetingChunk(start: 10, end: 20, text: "two"), to: rig.id)
      expectEqual(rig.texts, ["one", "two"])
    }
  }

  static func recovering() async {
    await Harness.test("a recording that was cut off is repaired and transcribed") {
      let rig = try Rig()
      for _ in 0..<7 { rig.record(sound(1)) }
      // The app is killed here: `finish` never runs, and the header is 2 s behind.
      let store = MeetingStore(directory: rig.directory)
      expectEqual(MeetingRecovery.recover(store), [rig.id])
      let meeting = store.meeting(rig.id)
      expectEqual(meeting?.status, .transcribing)
      expectEqual(meeting?.wasCutOff, true)
      expectEqual(meeting?.duration, 7)
      let header = try Data(contentsOf: store.audio(rig.id)).prefix(44)
      expectEqual(header, WavHeader.make(sampleRate: rate, channels: 1, bitsPerSample: 16, dataBytes: UInt32(7 * rate * 2)))
      try await rig.transcriber().run(rig.id, isRecording: { false })
      rig.expectCovered()
    }
    await Harness.test("one that ended before any sound is dropped") {
      let rig = try Rig()
      let store = MeetingStore(directory: rig.directory)
      expectEqual(MeetingRecovery.recover(store), [])
      expect(store.all.isEmpty)
      expect(!FileManager.default.fileExists(atPath: store.folder(rig.id).path))
    }
    await Harness.test("a recording whose header is damaged is kept and transcribed") {
      let rig = try Rig()
      rig.record(sound(7))
      rig.writer.finish()
      let file = try FileHandle(forUpdating: rig.store.audio(rig.id))
      try file.write(contentsOf: Data(count: 44))
      try file.close()
      let store = MeetingStore(directory: rig.directory)
      expectEqual(MeetingRecovery.recover(store), [rig.id])
      expectEqual(store.meeting(rig.id)?.duration, 7)
      try await rig.transcriber().run(rig.id, isRecording: { false })
      rig.expectCovered()
    }
    await Harness.test("a lost index is made again from the folders") {
      let rig = try Rig()
      rig.record(sound(3))
      rig.writer.finish()
      try Data("not json".utf8).write(to: rig.directory.appendingPathComponent("index.json"))
      let store = MeetingStore(directory: rig.directory)
      expectEqual(MeetingRecovery.recover(store), [rig.id])
      expectEqual(store.meeting(rig.id)?.duration, 3)
    }
    await Harness.test("a transcription that ends the app each time is given up, one that gets on is not") {
      let rig = try Rig()
      rig.record(sound(20))
      rig.writer.finish()
      rig.store.update(rig.id) { $0.status = .transcribing }
      for _ in 0..<MeetingRecovery.mostResumes { expectEqual(MeetingRecovery.recover(rig.store), [rig.id]) }
      rig.failing.value = [2, 3]
      _ = try? await rig.transcriber().run(rig.id, isRecording: { false })
      expectEqual(rig.store.meeting(rig.id)?.resumes, 0)
      for _ in 0..<MeetingRecovery.mostResumes { expectEqual(MeetingRecovery.recover(rig.store), [rig.id]) }
      expectEqual(MeetingRecovery.recover(rig.store), [])
      expectEqual(rig.store.meeting(rig.id)?.status, .failed)
    }
    await Harness.test("done and failed ones are left alone, one without a model is tried again") {
      let rig = try Rig()
      for (status, unfinished) in [(Meeting.Status.done, false), (.failed, false), (.waiting, true)] {
        rig.store.update(rig.id) { $0.status = status }
        expectEqual(MeetingRecovery.recover(rig.store), unfinished ? [rig.id] : [])
        expectEqual(rig.store.meeting(rig.id)?.status, status)
      }
    }
  }

  static func writing() async {
    func size(_ data: Data, at offset: Int) -> Int {
      (0..<4).reduce(0) { $0 | Int(data[offset + $1]) << (8 * $1) }
    }
    await Harness.test("the header is right every 5 seconds, and after a repair") {
      let rig = try Rig()
      let file = rig.store.audio(rig.id)
      for _ in 0..<60 { rig.record(sound(0.1)) }
      expectEqual(size(try Data(contentsOf: file), at: 40), 160_000)
      let tail = try FileHandle(forWritingTo: file)
      try tail.seekToEnd()
      try tail.write(contentsOf: Data([9]))  // half a sample
      try tail.close()
      expect(MeetingRecordingWriter.repairHeader(at: file))
      expectEqual(size(try Data(contentsOf: file), at: 40), 192_000)
      expectEqual(size(try Data(contentsOf: file), at: 4), 192_036)
    }
    await Harness.test("nothing is written after the end, and an empty recording goes") {
      let rig = try Rig()
      rig.record(sound(1))
      rig.writer.finish()
      rig.record(sound(1))
      expectEqual(MeetingAudio.seconds(of: rig.store.audio(rig.id)), 1)
      let empty = try Rig()
      empty.writer.finish()
      expect(!FileManager.default.fileExists(atPath: empty.store.audio(empty.id).path))
    }
    await Harness.test("a file it did not write is not repaired") {
      let rig = try Rig()
      let other = rig.directory.appendingPathComponent("other.wav")
      expect(!MeetingRecordingWriter.repairHeader(at: other))
      try Data(count: 100).write(to: other)
      expect(!MeetingRecordingWriter.repairHeader(at: other))
      expectEqual(try Data(contentsOf: other), Data(count: 100))
    }
  }

  static func health() async {
    await Harness.test("no sound for 3 seconds is an interruption") {
      var policy = CaptureHealthPolicy(startedAtMs: 0)
      expectEqual(policy.tick(atMs: 2_999), .none)
      expectEqual(policy.tick(atMs: 3_000), .restart)
      expectEqual(policy.state, .interrupted)
    }
    await Harness.test("it is tried again each second for 25 seconds, then every 5") {
      var policy = CaptureHealthPolicy(startedAtMs: 0)
      expect(policy.interrupted(atMs: 1_000))
      for at in stride(from: Int64(1_000), to: 26_000, by: 1_000) {
        expectEqual(policy.tick(atMs: at), .restart)
        policy.restartAttempted(atMs: at)
        policy.restartFailed(atMs: at)
      }
      expect(!policy.wantsBackgroundTime(atMs: 26_000))
      expectEqual(policy.tick(atMs: 29_000), .none)
      expectEqual(policy.tick(atMs: 30_000), .restart)
    }
    await Harness.test("the end of a long call starts the quick tries again") {
      var policy = CaptureHealthPolicy(startedAtMs: 0)
      expect(policy.interrupted(atMs: 1_000))
      expectEqual(policy.interruptionEnded(atMs: 60_000), .restart)
      policy.restartAttempted(atMs: 60_005)
      policy.restartFailed(atMs: 60_010)
      expectEqual(policy.tick(atMs: 61_000), .restart)
      policy.restartAttempted(atMs: 61_000)
      expect(policy.frameArrived(atMs: 61_400))
      expectEqual(policy.state, .capturing)
      expectEqual(policy.interruptionEnded(atMs: 61_500), .none)
    }
    await Harness.test("in the background nothing is tried before iOS says the interruption is over") {
      var wait = InterruptionWait()
      expect(wait.mayTry(atMs: 0, isOnScreen: false))
      wait.began(atMs: 1_000)
      expect(!wait.mayTry(atMs: 2_000, isOnScreen: false))
      expect(!wait.mayTry(atMs: 3_600_000, isOnScreen: false))
      wait.ended()
      expect(wait.mayTry(atMs: 3_600_100, isOnScreen: false))
    }
    await Harness.test("on screen it is tried after 10 seconds without that") {
      var wait = InterruptionWait()
      wait.began(atMs: 1_000)
      expect(!wait.mayTry(atMs: 10_999, isOnScreen: true))
      expect(wait.mayTry(atMs: 11_000, isOnScreen: true))
    }
  }
}
