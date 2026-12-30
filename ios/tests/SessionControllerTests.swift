// sources: Sources/App/Session/SessionController.swift Sources/App/Session/LiveChunks.swift Sources/App/Session/DictationTimings.swift Sources/App/Session/WarmMic.swift Sources/App/Session/StayReady.swift Sources/App/Session/ModelResidency.swift
import Foundation

@MainActor
final class FakeCapture: Capture {
  var error: Error?
  var sound = DictationAudio(samples: (0..<32_000).map { sin(Float($0) * 0.2) * 0.5 })
  var isOpen = false
  var begun = 0
  /// Runs while `open` waits.
  var whileOpening: (() -> Void)?
  var onLevels: (([Float]) -> Void)?
  var onLost: (() -> Void)?
  var onBack: (() -> Void)?
  var opens = 0, pauses = 0, closes = 0
  func open() async throws {
    opens += 1
    await Task.yield()
    whileOpening?()
    if let error { throw error }
    isOpen = true
  }
  func begin() { begun += 1 }
  func finish() async -> DictationAudio { sound }
  func sound(from start: Int) -> [Float] { Array(sound.samples.dropFirst(start)) }
  func close() { isOpen = false; closes += 1 }
  func pause() { isOpen = false; pauses += 1 }
}

final class Speech: LocalTranscriber, @unchecked Sendable {
  var text = "hello there my friend"
  var error: Error?
  /// Runs before the text is given back.
  var before: (@Sendable () async -> Void)?
  var isReady = false
  var givenUp = 0
  var calls = 0
  var failsFrom = Int.max
  func giveUp() async { givenUp += 1 }
  func transcribe(_ audio: DictationAudio, language: String) async throws -> String {
    calls += 1
    if calls >= failsFrom { throw CocoaError(.fileReadCorruptFile) }
    await before?()
    if let error { throw error }
    return text
  }
}

final class Cleaner: LocalCleaner, @unchecked Sendable {
  var reply: String? = "Hello there, my friend."
  var prefilled: [String] = []
  var unloads = 0
  /// Runs as a reply is asked for.
  var before: (@Sendable () async -> Void)?
  func downloaded() async -> Set<CleanupModel> { [.textEdit08B] }
  func load(_ model: CleanupModel) async throws {}
  func complete(_ prompt: String, maxTokens: Int) async throws -> String {
    await before?()
    guard let reply else { throw CocoaError(.fileNoSuchFile) }
    return reply
  }
  func unload() async { unloads += 1 }
  func prefill(_ prefix: String) async { prefilled.append(prefix) }
}

final class Loopback: IPCNotifier {
  var handlers: [String: [() -> Void]] = [:]
  func post(_ name: String) { handlers[name]?.forEach { $0() } }
  func observe(_ name: String, _ handler: @escaping () -> Void) { handlers[name, default: []].append(handler) }
}

final class FakeSilence: Silence {
  var isAllowed = true, isPlaying = false
  var onLost: (() -> Void)?
  var onBack: (() -> Void)?
  func play() -> Bool { isPlaying = true; return true }
  func stop() { isPlaying = false }
}

/// The app's session, and a keyboard at the other end of the channel.
@MainActor
final class Rig {
  let defaults: UserDefaults
  let suite = "owl-tests-" + UUID().uuidString
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  let capture = FakeCapture(), speech = Speech(), cleaner = Cleaner()
  let channel: IPCChannel, results: PendingResultStore, settings: AppSettings
  let session: SessionController
  let silence = FakeSilence()
  var states: [SessionState.Phase] = [], texts: [DictationResult] = [], errors: [DictationError] = []
  var timings: [DictationTimings] = []
  var awake = 0
  var hasModel = true
  /// The voice scores; none by default.
  var voice: (@Sendable () async -> Void)?
  let recordings: KeptRecordings
  var log: [String] = []
  /// Runs when the speech model is dropped.
  var coolDown: (@Sendable () async -> Void)?
  var clock = Date(timeIntervalSince1970: 1_800_000_000)

  init(left: ((IPCChannel) -> Void)? = nil, limits: SpeechLimits = SpeechLimits()) {
    recordings = KeptRecordings(directory: folder.appendingPathComponent("Recordings"))
    defaults = UserDefaults(suiteName: suite)!
    channel = IPCChannel(defaults: defaults, notifier: Loopback())
    results = PendingResultStore(directory: folder)
    settings = AppSettings(defaults: defaults)
    left?(channel)
    var hold: ((Int) -> Void)?
    let box = Box()
    session = SessionController(.init(
      capture: capture, pipeline: DictationPipeline(transcriber: speech, cleaner: cleaner, limits: limits), channel: channel,
      defaults: defaults, settings: settings, results: results, canTranscribe: { box.hasModel() }, warmUp: {},
      coolDown: { await box.coolDown() }, voiceScores: { _ in await box.voice(); return nil },
      voiceFrame: 4096, stayAwake: { hold?(1); return { hold?(-1) } }, recordings: recordings,
      giveUpVoiceDetector: { await box.giveUpVoice() }, limits: limits,
      silence: silence))
    hold = { [weak self] in self?.awake += $0 }
    box.hasModel = { [weak self] in MainActor.assumeIsolated { self?.hasModel ?? true } }
    box.coolDown = { [weak self] in await self?.coolDown?() }
    box.voice = { [weak self] in await self?.voice?() }
    box.giveUpVoice = { [weak self] in await MainActor.run { self?.log.append("voice given up") } }
    session.retryDelay = 0.01
    session.now = { [weak self] in self?.clock ?? Date() }
    session.onTimings = { [weak self] in self?.timings.append($0) }
    channel.observe(SessionState.self) { [weak self] m in MainActor.assumeIsolated { self?.states.append(m.message.phase) } }
    channel.observe(DictationResult.self) { [weak self] m in MainActor.assumeIsolated { self?.texts.append(m.message) } }
    channel.observe(DictationError.self) { [weak self] m in MainActor.assumeIsolated { self?.errors.append(m.message) } }
  }

  deinit {
    UserDefaults.standard.removePersistentDomain(forName: suite)
    try? FileManager.default.removeItem(at: folder)
  }

  @discardableResult
  func start(_ mode: DictationMode = .polished) -> UUID {
    let id = UUID()
    try! channel.send(StartDictation(dictation: id, language: "en", mode: mode), at: clock)
    return id
  }
  /// As the keyboard hands over what it heard itself.
  @discardableResult
  func handOver(_ heard: String) -> UUID {
    let id = UUID()
    try! channel.send(StartDictation(dictation: id, language: "en", mode: .polished, heard: heard), at: clock)
    return id
  }
  func stop(_ id: UUID) { try! channel.send(StopDictation(dictation: id), at: clock) }
  func cancel(_ id: UUID) { try! channel.send(StopDictation(dictation: id, isCancelled: true), at: clock) }

  func wait(for phase: SessionState.Phase, line: Int = #line) async {
    for _ in 0..<400 where session.phase != phase { try? await Task.sleep(nanoseconds: 5_000_000) }
    expect(session.phase == phase, "phase \(phase), is \(session.phase)", line: line)
  }
  var isAlive: Bool { SessionHeartbeat.route(in: defaults, now: clock) == .notifyApp }
}

@main
@MainActor
struct SessionControllerTests {
  static func main() async {
    await Harness.test("the keyboard's first tap opens the session and records at once") {
      let rig = Rig()
      let id = rig.start()  // sent before the link is opened; the app may not even run yet
      await rig.session.open()
      expectEqual(rig.session.phase, .recording)
      expect(rig.isAlive, "a heartbeat")
      rig.stop(id)
      await rig.wait(for: .ready)
      expectEqual(rig.states, [.ready, .recording, .transcribing, .cleaning, .ready])
      expectEqual(rig.texts.map(\.text), ["Hello there, my friend."])
      expectEqual(rig.texts.map(\.dictation), [id])
      expectEqual(rig.results.toRedeliver(appIsAlive: true, now: rig.clock).map(\.text), ["Hello there, my friend."])
      expectEqual(rig.awake, 0)
      expectEqual(rig.timings.count, 1)
      expectEqual(rig.cleaner.prefilled.count, 1)
    }

    await Harness.test("the next dictation needs no link, and raw is not cleaned") {
      let rig = Rig()
      await rig.session.open()
      let id = rig.start(.raw)
      expectEqual(rig.session.phase, .recording)
      rig.stop(id)
      await rig.wait(for: .ready)
      expectEqual(rig.texts.map(\.text), ["hello there my friend"])
      expectEqual(rig.states, [.ready, .recording, .transcribing, .ready])
      expectEqual(rig.cleaner.prefilled, [])
    }

    await Harness.test("a link with no message from the keyboard only opens the session") {
      let rig = Rig()
      await rig.session.open()
      expectEqual(rig.session.phase, .ready)
      expectEqual(rig.capture.begun, 0)
    }

    await Harness.test("a transcript of the keyboard's own is cleaned up with the microphone off, then the session is off") {
      let rig = Rig()
      let id = rig.handOver("um hello there my friend")
      let found = await rig.session.openForCleanup()
      expect(found)
      expect(rig.isAlive, "a heartbeat, or the keyboard would insert the raw text")
      await rig.wait(for: .off)
      expectEqual(rig.states, [.cleaning, .off])
      expectEqual(rig.capture.opens, 0)
      expectEqual(rig.speech.calls, 0)
      expectEqual(rig.texts.map(\.dictation), [id])
      expectEqual(rig.texts.map(\.text), ["Hello there, my friend."])
      expectEqual(rig.texts.map(\.raw), ["um hello there my friend"])
      expectEqual(KeyboardOutcomeNote.about(id, in: rig.defaults)?.notes, [])
      expectEqual(rig.timings.count, 1)
      expectEqual(rig.awake, 0)
      expect(!rig.isAlive)
      let again = await rig.session.openForCleanup()
      expect(!again, "each is cleaned up once")
      rig.start()
      await rig.session.open()
      expectEqual(rig.session.phase, .recording)
    }

    await Harness.test("after a cleanup the app stays ready, and cleans up the next one with no link") {
      let rig = Rig()
      rig.handOver("um hello there my friend")
      _ = await rig.session.openForCleanup()
      await rig.wait(for: .off)
      expect(rig.silence.isPlaying)
      expect(!rig.isAlive, "no session: the keyboard goes on recording itself")
      expect(ReadyUntil.isReady(in: rig.defaults, now: rig.clock + 3590))
      expectEqual(rig.capture.closes, 0)
      for _ in 0..<2 {
        rig.clock += 3000
        rig.session.tick()
        let id = rig.handOver("um hello there my friend")
        for _ in 0..<400 where rig.texts.last?.dictation != id || rig.session.phase != .off {
          try await Task.sleep(nanoseconds: 5_000_000)
        }
        expectEqual(rig.texts.last?.dictation, id)
      }
      expectEqual(rig.texts.count, 3)
      expectEqual(rig.capture.opens, 0)
      expect(ReadyUntil.isReady(in: rig.defaults, now: rig.clock + 3590), "each cleanup starts the time anew")
      rig.clock += 3601
      rig.session.tick()
      expect(!rig.session.isStayingReady)
      expect(!rig.silence.isPlaying)
      expect(!ReadyUntil.isReady(in: rig.defaults, now: rig.clock))
      expectEqual(rig.awake, 0)
    }

    await Harness.test("a start message whose notification got lost is found while the app stays ready") {
      let rig = Rig()
      rig.handOver("hello there my friend")
      _ = await rig.session.openForCleanup()
      await rig.wait(for: .off)
      let id = UUID()
      try IPCChannel(defaults: rig.defaults, notifier: Loopback()).send(
        StartDictation(dictation: id, language: "en", mode: .polished, heard: "hello there my friend"), at: rig.clock)
      rig.session.tick()
      for _ in 0..<400 where rig.texts.count < 2 { try await Task.sleep(nanoseconds: 5_000_000) }
      expectEqual(rig.texts.last?.dictation, id)
    }

    await Harness.test("the app does not stay ready when that is off, or once a session or the person ends it") {
      let off = Rig()
      off.settings.staysReadyFor = 0
      off.handOver("hello there my friend")
      _ = await off.session.openForCleanup()
      await off.wait(for: .off)
      expect(!off.session.isStayingReady)
      expectEqual(off.capture.closes, 1)
      for opens in [true, false] {
        let rig = Rig()
        rig.handOver("hello there my friend")
        _ = await rig.session.openForCleanup()
        await rig.wait(for: .off)
        expect(rig.session.isStayingReady)
        if opens { await rig.session.open() } else { rig.session.end() }
        expect(!rig.session.isStayingReady)
        expect(!rig.silence.isPlaying)
        expectEqual(rig.session.phase, opens ? .ready : .off)
      }
    }

    await Harness.test("a handed over transcript whose cleanup fails comes back raw, with a note") {
      let rig = Rig()
      rig.cleaner.reply = nil
      rig.handOver("hello there my friend")
      _ = await rig.session.openForCleanup()
      await rig.wait(for: .off)
      expectEqual(rig.texts.map(\.text), ["hello there my friend"])
      expectEqual(rig.texts.map(\.notes), [[.cleanupFailed]])
    }

    await Harness.test("a live session cleans it up too, and goes on") {
      let rig = Rig()
      await rig.session.open()
      rig.handOver("hello there my friend")
      expectEqual(rig.session.phase, .cleaning)
      await rig.wait(for: .ready)
      expectEqual(rig.texts.map(\.text), ["Hello there, my friend."])
      expectEqual(rig.capture.begun, 0)
      expect(rig.capture.isOpen)
    }

    await Harness.test("a link for a cleanup with nothing to clean up, or one taken back, does nothing") {
      for isStopped in [false, true] {
        let rig = Rig()
        if isStopped { rig.stop(rig.handOver("hello")) }
        let found = await rig.session.openForCleanup()
        expect(!found)
        expectEqual(rig.session.phase, .off)
        expectEqual(rig.capture.opens, 0)
        expectEqual(rig.texts, [])
      }
    }

    await Harness.test("a cancel of a handed over transcript leaves its words in Recent") {
      let rig = Rig()
      let id = rig.handOver("hello there my friend")
      rig.cleaner.before = { try? await Task.sleep(nanoseconds: 200_000_000) }
      _ = await rig.session.openForCleanup()
      rig.cancel(id)
      expectEqual(rig.session.phase, .off)
      try await Task.sleep(nanoseconds: 300_000_000)
      expectEqual(rig.texts, [])
      expectEqual(rig.results.recent(now: rig.clock).map(\.raw), ["hello there my friend"])
      expectEqual(rig.awake, 0)
    }

    await Harness.test("an old start message starts nothing") {
      let rig = Rig()
      rig.start()
      rig.clock += 60
      await rig.session.open()
      expectEqual(rig.session.phase, .ready)
    }

    await Harness.test("a dictation stopped while the microphone starts is not recorded") {
      let rig = Rig()
      let id = rig.start()
      rig.capture.whileOpening = { rig.stop(id) }
      await rig.session.open()
      expectEqual(rig.session.phase, .ready)
      expectEqual(rig.capture.begun, 0)
    }

    await Harness.test("a discarded recording is not transcribed, and the session goes on") {
      let rig = Rig()
      await rig.session.open()
      let id = rig.start()
      try rig.channel.send(StopDictation(dictation: id, isDiscarded: true), at: rig.clock)
      await rig.wait(for: .ready)
      expectEqual(rig.states, [.ready, .recording, .transcribing, .ready])
      expectEqual(rig.texts, [])
      expectEqual(rig.errors, [])
      expectEqual(rig.results.toRedeliver(appIsAlive: true, now: rig.clock).count, 0)
      expectEqual(rig.awake, 0)
      let next = rig.start()
      expectEqual(rig.session.phase, .recording)
      rig.stop(next)
      await rig.wait(for: .ready)
      expectEqual(rig.texts.map(\.dictation), [next])
    }

    await Harness.test("a discard that comes after the recording has ended still leaves no text") {
      let rig = Rig()
      await rig.session.open()
      let id = rig.start()
      rig.cleaner.before = { [weak rig] in
        await MainActor.run { try! rig!.channel.send(StopDictation(dictation: id, isDiscarded: true), at: rig!.clock) }
      }
      rig.stop(id)
      await rig.wait(for: .ready)
      expectEqual(rig.texts, [])
      expectEqual(rig.errors, [])
      expectEqual(rig.results.toRedeliver(appIsAlive: false, now: rig.clock).count, 0)
    }

    await Harness.test("a stop for another dictation stops nothing") {
      let rig = Rig()
      await rig.session.open()
      let id = rig.start()
      rig.stop(UUID())
      expectEqual(rig.session.phase, .recording)
      rig.stop(id)
      await rig.wait(for: .ready)
      expectEqual(rig.texts.count, 1)
    }

    await Harness.test("a lost stop notification is found on the next tick") {
      let rig = Rig()
      await rig.session.open()
      let id = rig.start()
      let quiet = IPCChannel(defaults: rig.defaults, notifier: Loopback())
      try quiet.send(StopDictation(dictation: id), at: rig.clock)
      expectEqual(rig.session.phase, .recording)
      rig.session.tick()
      expectEqual(rig.session.phase, .transcribing)
      await rig.wait(for: .ready)
    }

    await Harness.test("a start while the last one is worked on begins after it") {
      let rig = Rig()
      await rig.session.open()
      let first = rig.start(.raw)
      rig.stop(first)
      let second = rig.start(.raw)
      expectEqual(rig.session.phase, .transcribing)
      await rig.wait(for: .recording)
      rig.stop(second)
      await rig.wait(for: .ready)
      expectEqual(rig.texts.map(\.dictation), [first, second])
    }

    await Harness.test("cleanup that fails gives the raw text") {
      let rig = Rig()
      rig.cleaner.reply = nil
      await rig.session.open()
      let id = rig.start()
      rig.stop(id)
      await rig.wait(for: .ready)
      expectEqual(rig.texts.map(\.text), ["hello there my friend"])
      expectEqual(rig.texts.first?.notes, [.cleanupFailed])
    }

    await Harness.test("the raw text is saved before cleanup runs") {
      let rig = Rig()
      let results = rig.results, saved = Seen()
      rig.cleaner.before = { saved.texts = results.toRedeliver(appIsAlive: false, now: Date(), any: true) }
      await rig.session.open()
      let id = rig.start()
      rig.stop(id)
      await rig.wait(for: .ready)
      expectEqual(saved.texts, ["hello there my friend"])
    }

    await Harness.test("an accidental tap ends silently; silence says so") {
      let rig = Rig()
      await rig.session.open()
      rig.capture.sound = DictationAudio(samples: [Float](repeating: 0.5, count: 1000))
      var id = rig.start()
      rig.stop(id)
      await rig.wait(for: .ready)
      expectEqual(rig.errors, [])
      rig.capture.sound = DictationAudio(samples: [Float](repeating: 0, count: 32_000))
      id = rig.start()
      rig.stop(id)
      await rig.wait(for: .ready)
      expectEqual(rig.errors.map(\.code), [.noSpeech])
      expectEqual(rig.texts.count, 0)
    }

    await Harness.test("a microphone that gives no sound is an error, and the session ends") {
      let rig = Rig()
      await rig.session.open()
      rig.capture.sound = DictationAudio(samples: [])
      let id = rig.start()
      rig.clock += 5
      rig.stop(id)
      await rig.wait(for: .off)
      expectEqual(rig.errors.map(\.code), [.microphoneBusy])
      expectEqual(rig.errors.map(\.dictation), [id])
    }

    await Harness.test("a transcript with no words says no speech was heard") {
      let rig = Rig()
      rig.speech.text = " "
      await rig.session.open()
      let id = rig.start()
      rig.stop(id)
      await rig.wait(for: .ready)
      expectEqual(rig.errors.map(\.code), [.noSpeech])
      expectEqual(rig.texts.count, 0)
    }

    await Harness.test("no speech model: said before anything is recorded") {
      let rig = Rig()
      rig.hasModel = false
      let id = rig.start()
      await rig.session.open()
      expectEqual(rig.session.phase, .ready)
      expectEqual(rig.capture.begun, 0)
      expectEqual(rig.errors.map(\.code), [.noSpeechModel])
      expectEqual(rig.errors.map(\.dictation), [id])
    }

    await Harness.test("a start while the session ends gets an answer") {
      let rig = Rig()
      await rig.session.open()
      rig.start(.raw)
      rig.session.end()
      let late = rig.start(.raw)
      await rig.wait(for: .off)
      expectEqual(rig.texts.count, 1)
      expectEqual(rig.errors.map(\.dictation), [late])
    }

    await Harness.test("a new session waits until the last one's models are dropped") {
      let rig = Rig()
      let order = Seen()
      rig.coolDown = {
        try? await Task.sleep(nanoseconds: 50_000_000)
        order.texts.append("dropped")
      }
      rig.capture.whileOpening = { order.texts.append("open") }
      await rig.session.open()
      rig.session.end()
      await rig.session.open()
      expectEqual(order.texts, ["open", "dropped", "open"])
      expectEqual(rig.session.phase, .ready)
    }

    await Harness.test("errors name the dictation") {
      let rig = Rig()
      await rig.session.open()
      rig.speech.error = NoSpeechModel()
      let id = rig.start()
      rig.stop(id)
      await rig.wait(for: .ready)
      expectEqual(rig.errors.map(\.code), [.noSpeechModel])
      expectEqual(rig.errors.map(\.dictation), [id])
    }

    await Harness.test("no microphone: the keyboard hears why, and the session stays off") {
      let rig = Rig()
      rig.capture.error = CaptureError.denied
      let id = rig.start()
      await rig.session.open()
      expectEqual(rig.session.phase, .off)
      expectEqual(rig.errors.map(\.code), [.microphoneDenied])
      expectEqual(rig.errors.map(\.dictation), [id])
      expect(!rig.isAlive, "no heartbeat")
      rig.capture.error = nil
      await rig.session.open()
      expectEqual(rig.session.phase, .ready)
    }

    await Harness.test("the session ends after the idle time, counted from the last dictation") {
      let rig = Rig()
      rig.settings.idleTimeout = 60
      await rig.session.open()
      rig.clock += 50
      rig.session.tick()
      let id = rig.start(.raw)
      rig.stop(id)
      await rig.wait(for: .ready)
      rig.clock += 50
      rig.session.tick()
      expectEqual(rig.session.phase, .ready)
      rig.clock += 11
      rig.session.tick()
      expectEqual(rig.session.phase, .off)
      expect(!rig.capture.isOpen, "the microphone is off")
      expect(!rig.isAlive, "no heartbeat")
      expectEqual(rig.states.last, .off)
      for _ in 0..<100 where rig.cleaner.unloads == 0 { try await Task.sleep(nanoseconds: 5_000_000) }
      expectEqual(rig.cleaner.unloads, 1)
    }

    await Harness.test("the cleanup model leaves memory when idle, and the session goes on") {
      let rig = Rig()
      rig.settings.idleTimeout = 600
      rig.settings.cleanupIdleTimeout = 120
      await rig.session.open()
      for round in 1...2 {
        rig.stop(rig.start())
        await rig.wait(for: .ready)
        rig.clock += 119
        rig.session.tick()
        try await Task.sleep(nanoseconds: 20_000_000)
        expectEqual(rig.cleaner.unloads, round - 1)
        rig.clock += 1
        rig.session.tick()
        rig.session.tick()
        for _ in 0..<100 where rig.cleaner.unloads < round { try await Task.sleep(nanoseconds: 5_000_000) }
        expectEqual(rig.cleaner.unloads, round)
        expectEqual(rig.session.phase, .ready)
        expectEqual(rig.texts.count, round)
      }
    }

    await Harness.test("a memory warning during cleanup drops the model only once the text is there") {
      let rig = Rig()
      await rig.session.open()
      rig.cleaner.before = { [weak rig] in
        await rig?.session.memoryWarning()
        try? await Task.sleep(nanoseconds: 30_000_000)
        let unloads = await rig?.cleaner.unloads
        expectEqual(unloads, 0)
      }
      rig.stop(rig.start())
      await rig.wait(for: .ready)
      expectEqual(rig.texts.map(\.text), ["Hello there, my friend."])
      expectEqual(rig.cleaner.unloads, 1)
    }

    await Harness.test("a memory warning while recording drops the model at once") {
      let rig = Rig()
      await rig.session.open()
      let id = rig.start()
      for _ in 0..<100 where rig.cleaner.prefilled.isEmpty { try await Task.sleep(nanoseconds: 5_000_000) }
      rig.session.memoryWarning()
      for _ in 0..<100 where rig.cleaner.unloads == 0 { try await Task.sleep(nanoseconds: 5_000_000) }
      expectEqual(rig.cleaner.unloads, 1)
      expectEqual(rig.session.phase, .recording)
      rig.stop(id)
      await rig.wait(for: .ready)
      expectEqual(rig.texts.count, 1)
    }

    await Harness.test("a call in the middle: what was said is delivered, and the session is back after the call") {
      let rig = Rig()
      await rig.session.open()
      rig.start()
      rig.capture.onLost?()
      expectEqual(rig.session.phase, .transcribing)
      await rig.wait(for: .off)
      expectEqual(rig.texts.count, 1)
      expect(!rig.isAlive, "the keyboard opens the app meanwhile")
      expectEqual(rig.capture.pauses, 1)
      expectEqual(rig.capture.closes, 0)
      expectEqual(rig.awake, 1)
      rig.capture.onBack?()
      await rig.wait(for: .ready)
      expect(rig.isAlive && rig.capture.isOpen, "on again")
      try await Task.sleep(nanoseconds: 50_000_000)
      expectEqual(rig.awake, 0)
      let id = rig.start(.raw)
      rig.stop(id)
      await rig.wait(for: .ready)
      expectEqual(rig.texts.count, 2)
      expectEqual(rig.errors, [])
    }

    await Harness.test("the microphone is back before the text is done: the session starts again after it") {
      let rig = Rig()
      await rig.session.open()
      rig.start()
      rig.capture.onLost?()
      rig.capture.onBack?()
      expectEqual(rig.session.phase, .transcribing)
      await rig.wait(for: .ready)
      expectEqual(rig.texts.count, 1)
      expectEqual(rig.capture.opens, 2)
    }

    await Harness.test("a session that was interrupted keeps its idle time, and stays off when that has run out") {
      let rig = Rig()
      rig.settings.idleTimeout = 60
      await rig.session.open()
      rig.clock += 40
      rig.capture.onLost?()
      expectEqual(rig.session.phase, .off)
      rig.clock += 10
      rig.capture.onBack?()
      await rig.wait(for: .ready)
      rig.clock += 11
      rig.session.tick()
      expectEqual(rig.session.phase, .off)
      await rig.session.open()
      rig.capture.onLost?()
      rig.clock += 61
      rig.capture.onBack?()
      try await Task.sleep(nanoseconds: 50_000_000)
      expectEqual(rig.session.phase, .off)
      expectEqual(rig.capture.opens, 3)
      expectEqual(rig.awake, 0)
    }

    await Harness.test("a microphone refused after a call is tried again, silently, and once more when the app is opened") {
      let rig = Rig()
      await rig.session.open()
      rig.capture.onLost?()
      rig.capture.error = CaptureError.busy
      rig.capture.onBack?()
      try await Task.sleep(nanoseconds: 200_000_000)
      expectEqual(rig.capture.opens, 1 + WarmMic.tries)
      expectEqual(rig.errors, [])
      expectEqual(rig.awake, 0)
      rig.capture.error = nil
      rig.capture.onBack?()
      await rig.wait(for: .ready)
    }

    await Harness.test("a tap during a call says the microphone is busy, and the session still comes back") {
      let rig = Rig()
      await rig.session.open()
      rig.capture.onLost?()
      rig.capture.error = CaptureError.busy
      let id = rig.start()
      await rig.session.open()
      expectEqual(rig.errors.map(\.dictation), [id])
      rig.capture.error = nil
      rig.capture.onBack?()
      await rig.wait(for: .ready)
      expectEqual(rig.capture.begun, 0)
    }

    await Harness.test("a session that was ended before the call does not start again after it") {
      let rig = Rig()
      await rig.session.open()
      rig.start()
      rig.session.end()
      rig.capture.onLost?()
      rig.capture.onBack?()
      await rig.wait(for: .off)
      rig.capture.onBack?()
      try await Task.sleep(nanoseconds: 50_000_000)
      expectEqual(rig.session.phase, .off)
      expectEqual(rig.capture.opens, 1)
      expectEqual(rig.texts.count, 1)
    }

    await Harness.test("a second call right after the session came back: it comes back again") {
      let rig = Rig()
      rig.session.retryDelay = 0.1
      await rig.session.open()
      rig.capture.onLost?()
      rig.capture.onBack?()
      await rig.wait(for: .ready)
      rig.speech.before = { try? await Task.sleep(nanoseconds: 200_000_000) }
      rig.start(.raw)
      rig.capture.onLost?()
      rig.capture.onBack?()
      // It is off only for a moment, too short to be sure to see it.
      for _ in 0..<400 where rig.capture.opens < 3 { try await Task.sleep(nanoseconds: 5_000_000) }
      await rig.wait(for: .ready)
      expect(rig.states.contains(.off), "it was off")
      expectEqual(rig.texts.count, 1)
      expectEqual(rig.capture.opens, 3)
    }

    await Harness.test("a session that was ended does not start again") {
      let rig = Rig()
      await rig.session.open()
      rig.start()
      rig.capture.onLost?()
      rig.session.end()
      rig.capture.onBack?()
      await rig.wait(for: .off)
      rig.capture.onBack?()
      try await Task.sleep(nanoseconds: 50_000_000)
      expectEqual(rig.session.phase, .off)
      expectEqual(rig.capture.opens, 1)
      expectEqual(rig.awake, 0)
    }

    await Harness.test("a forgotten recording stops by itself, and an idle check never cuts one off") {
      let rig = Rig()
      rig.settings.idleTimeout = 60
      await rig.session.open()
      rig.start(.raw)
      rig.clock += 120
      rig.session.tick()
      expectEqual(rig.session.phase, .recording)
      rig.clock += SessionController.longestTake
      rig.session.tick()
      await rig.wait(for: .ready)
      expectEqual(rig.texts.count, 1)
    }

    await Harness.test("levels reach the keyboard while it records, and only then") {
      let rig = Rig()
      await rig.session.open()
      rig.capture.onLevels?([0.9])
      expect(rig.channel.latest(AudioLevels.self) == nil, "no levels yet")
      let id = rig.start()
      rig.capture.onLevels?([0.1])
      rig.capture.onLevels?([0.2, 0.3])
      expectEqual(rig.channel.latest(AudioLevels.self)?.message, AudioLevels(dictation: id, levels: [0.2, 0.3]))
    }

    await Harness.test("an app that was killed in a session starts as off") {
      let rig = Rig(left: { try? $0.send(SessionState(phase: .recording, dictation: UUID())) })
      expectEqual(rig.channel.latest(SessionState.self)?.message.phase, .off)
      expectEqual(rig.session.phase, .off)
    }

    let short = SpeechLimits(voice: 0.05, transcription: 0.1, load: 0.1, stuck: 0.05, teardown: 0.1)
    let tooLong = "Turning speech into text took too long. The recording is in Recent."

    await Harness.test("speech that never ends: an error, the recording is kept, and the next dictation works") {
      let rig = Rig(limits: short), hang = Hang()
      rig.speech.before = { await hang.wait() }
      rig.voice = { await hang.wait() }
      await rig.session.open()
      let first = rig.start()
      rig.stop(first)
      await rig.wait(for: .ready)
      expectEqual(rig.errors.map(\.dictation), [first])
      expectEqual(rig.errors.map(\.message), [tooLong])
      expectEqual(rig.states, [.ready, .recording, .transcribing, .ready])
      expectEqual(rig.log, ["voice given up"])
      expectEqual(rig.speech.givenUp, 1)
      expectEqual(rig.recordings.list().map(\.dictation), [first])
      expectEqual(try rig.recordings.audio(of: first).samples.count, 32_000)
      expectEqual(rig.awake, 0)

      rig.speech.before = nil
      rig.voice = nil
      let second = rig.start()
      rig.stop(second)
      await rig.wait(for: .ready)
      expectEqual(rig.texts.map(\.dictation), [second])

      // The first one's answer, long after.
      expectEqual(hang.count, 2)
      hang.letGo()
      try await Task.sleep(nanoseconds: 50_000_000)
      expectEqual(rig.texts.map(\.dictation), [second])
      expectEqual(rig.results.toRedeliver(appIsAlive: false, now: rig.clock).map(\.dictation), [second])
      expectEqual(rig.errors.count, 1)
      expectEqual(rig.session.phase, .ready)
    }

    await Harness.test("only the voice detector hangs: the text comes all the same") {
      let rig = Rig(limits: short), hang = Hang()
      rig.voice = { await hang.wait() }
      await rig.session.open()
      rig.stop(rig.start())
      await rig.wait(for: .ready)
      expectEqual(rig.texts.map(\.text), ["Hello there, my friend."])
      hang.letGo()
    }

    await Harness.test("a stretch that hung during the recording is let go before the whole recording is run") {
      let limits = SpeechLimits(voice: 1, transcription: 5, load: 0, stuck: 0.4)
      let speech = Speech(), hang = Hang()
      speech.isReady = true
      speech.before = { await hang.wait() }
      let pipeline = DictationPipeline(transcriber: speech, cleaner: Cleaner(), limits: limits)
      let audio = DictationAudio(samples: [Float](repeating: 0.5, count: 16_000))
      // The first is let go of too, a little later: it was cancelled before anyone could tell.
      for (seconds, givenUp) in [(0.0, 0), (0.5, 2)] {
        let before = hang.count
        let stretch = Task { try await pipeline.run(audio, options: DictationOptions(mode: .raw)) }
        for _ in 0..<400 where hang.count == before { try await Task.sleep(nanoseconds: 5_000_000) }
        try await Task.sleep(nanoseconds: UInt64(seconds * 1e9))
        stretch.cancel()
        do { _ = try await stretch.value; expect(false, "cancelled") } catch { expect(error is CancellationError) }
        expectEqual(speech.givenUp, givenUp)
      }
      hang.letGo()
    }

    await Harness.test("a dictation asked for while the one before hangs begins after it") {
      let rig = Rig(limits: short), hang = Hang()
      rig.speech.before = { await hang.wait() }
      await rig.session.open()
      rig.stop(rig.start())
      let second = rig.start()
      await rig.wait(for: .recording)
      rig.speech.before = nil
      rig.stop(second)
      await rig.wait(for: .ready)
      expectEqual(rig.texts.map(\.dictation), [second])
      hang.letGo()
    }

    await Harness.test("a hang that no step's limit ends is ended by the clock, on the main thread") {
      let rig = Rig(), hang = Hang()
      rig.speech.before = { await hang.wait() }
      await rig.session.open()
      let id = rig.start()
      rig.stop(id)
      for _ in 0..<200 where hang.count == 0 { try await Task.sleep(nanoseconds: 5_000_000) }
      rig.session.tick()
      expectEqual(rig.session.phase, .transcribing)
      rig.clock += SpeechLimits().whole(for: 2)
      rig.session.tick()
      expectEqual(rig.session.phase, .ready)
      expectEqual(rig.errors.map(\.message), [tooLong])
      expectEqual(rig.recordings.list().map(\.dictation), [id])
      expectEqual(rig.awake, 0)
      hang.letGo()
      try await Task.sleep(nanoseconds: 50_000_000)
      expectEqual(rig.texts, [])
      expectEqual(rig.session.phase, .ready)
    }

    await Harness.test("a recording that waits long is on disk until its text is there") {
      let rig = Rig(), hang = Hang()
      rig.speech.before = { await hang.wait() }
      await rig.session.open()
      let id = rig.start()
      rig.stop(id)
      for _ in 0..<200 where hang.count == 0 { try await Task.sleep(nanoseconds: 5_000_000) }
      rig.session.tick()
      expectEqual(rig.recordings.list(), [])
      rig.clock += SessionController.saveAfter
      rig.session.tick()
      let saved = rig.recordings.list()
      expectEqual(saved.map(\.dictation), [id])
      expect(await rig.session.retry(saved[0]) != nil, "it is still worked on")
      hang.letGo()
      await rig.wait(for: .ready)
      expectEqual(rig.texts.map(\.dictation), [id])
      expectEqual(rig.recordings.list(), [])
    }

    await Harness.test("a whole run that fails after \"Clean up while I talk\" heard it all inserts what was heard") {
      let rig = Rig(limits: short)
      rig.settings.cleansWhileTalking = true
      // Two stretches of speech, with a pause between them.
      let word = (0..<16_000 * 9).map { sin(Float($0) * 0.2) * 0.5 }
      let speech = rig.speech
      let first = DictationAudio(samples: word + [Float](repeating: 0, count: 16_000))
      rig.capture.sound = first
      // The cleanup of the last stretch fails, so the whole is run.
      let cleaner = rig.cleaner
      cleaner.before = { cleaner.reply = speech.calls == 2 ? nil : "Hello there, my friend." }
      await rig.session.open()
      let id = rig.start()
      rig.capture.onLevels?([0.5])
      rig.capture.sound = DictationAudio(samples: first.samples + word)
      for _ in 0..<200 where speech.calls == 0 { try await Task.sleep(nanoseconds: 5_000_000) }
      speech.failsFrom = 3
      rig.stop(id)
      await rig.wait(for: .ready)
      expectEqual(speech.calls, 3)
      expectEqual(rig.errors, [])
      expectEqual(rig.texts.map(\.raw), ["hello there my friend hello there my friend"])
      expectEqual(rig.recordings.list(), [])
    }

    await Harness.test("the same in cleanup inserts the words as heard") {
      let rig = Rig(), hang = Hang()
      rig.cleaner.before = { await hang.wait() }
      await rig.session.open()
      rig.stop(rig.start())
      await rig.wait(for: .cleaning)
      rig.clock += SpeechLimits().whole(for: 2)
      rig.session.tick()
      expectEqual(rig.session.phase, .ready)
      expectEqual(rig.texts.map(\.text), ["hello there my friend"])
      expectEqual(rig.recordings.list(), [])
      hang.letGo()
      try await Task.sleep(nanoseconds: 50_000_000)
      expectEqual(rig.texts.count, 1)
    }

    await Harness.test("models that hang as the session ends do not hold up the next one") {
      let rig = Rig(limits: short), hang = Hang()
      rig.coolDown = { await hang.wait() }
      await rig.session.open()
      rig.session.end()
      await rig.session.open()
      expectEqual(rig.session.phase, .ready)
      hang.letGo()
    }

    await Harness.test("a recording whose transcription failed is kept; tried again, its text is in Recent, not inserted") {
      let rig = Rig()
      rig.speech.error = CocoaError(.fileReadCorruptFile)
      await rig.session.open()
      let id = rig.start()
      rig.stop(id)
      await rig.wait(for: .ready)
      let kept = rig.recordings.list()
      expectEqual(kept.map(\.dictation), [id])
      expectEqual(kept.map(\.language), ["en"])
      expectEqual(kept.map(\.seconds), [2])
      expect(await rig.session.retry(kept[0]) != nil, "it fails again")
      expectEqual(rig.recordings.list(), kept)

      rig.speech.error = nil
      expectEqual(await rig.session.retry(kept[0]), nil)
      expectEqual(rig.recordings.list(), [])
      expectEqual(rig.texts, [])
      expectEqual(rig.results.toRedeliver(appIsAlive: false, now: rig.clock), [])
      expectEqual(rig.results.recent(now: rig.clock).map(\.text), ["Hello there, my friend."])
      expectEqual(rig.awake, 0)
    }

    await Harness.test("a discarded recording is not kept when its transcription fails") {
      let rig = Rig(), hang = Hang()
      rig.speech.error = CocoaError(.fileReadCorruptFile)
      rig.speech.before = { await hang.wait() }
      await rig.session.open()
      let id = rig.start()
      rig.clock += SessionController.longestTake
      rig.session.tick()  // it stopped by itself
      try rig.channel.send(StopDictation(dictation: id, isDiscarded: true), at: rig.clock)
      hang.letGo()
      await rig.wait(for: .ready)
      expectEqual(rig.recordings.list(), [])
      expectEqual(rig.errors, [])
    }

    await Harness.test("a cancel while the transcriber never returns: the recording is kept, and the next one is delivered") {
      let rig = Rig(limits: SpeechLimits(stuck: 0.2)), hang = Hang()
      rig.speech.isReady = true
      rig.speech.before = { await hang.wait() }
      await rig.session.open()
      let first = rig.start()
      rig.stop(first)
      for _ in 0..<200 where hang.count == 0 { try await Task.sleep(nanoseconds: 5_000_000) }
      rig.cancel(first)
      expectEqual(rig.session.phase, .ready)  // at once
      expectEqual(rig.awake, 0)
      expectEqual(rig.recordings.list().map(\.dictation), [first])

      rig.speech.before = nil
      let second = rig.start()
      expectEqual(rig.session.phase, .recording)
      rig.stop(second)
      await rig.wait(for: .ready)
      expectEqual(rig.texts.map(\.dictation), [second])

      hang.letGo()
      try await Task.sleep(nanoseconds: 50_000_000)
      expectEqual(rig.texts.map(\.dictation), [second])
      expectEqual(rig.errors, [])
      expectEqual(rig.results.toRedeliver(appIsAlive: false, now: rig.clock).map(\.dictation), [second])
      expectEqual(rig.recordings.list().map(\.dictation), [first])
      expectEqual(rig.session.phase, .ready)
    }

    await Harness.test("a cancel while Ribbon 1 hangs, loaded or loading: a dictation right after it still gives its text") {
      for isReady in [true, false] {
        let limits = SpeechLimits(voice: 1, transcription: 5, load: 5, stuck: 0.2, stuckLoad: 0.3)
        let rig = Rig(limits: limits), hang = Hang(), speech = rig.speech
        speech.isReady = isReady
        // Every call hangs until the model is loaded afresh.
        speech.before = { if speech.givenUp == 0 { await hang.wait() } }
        await rig.session.open()
        let first = rig.start()
        rig.stop(first)
        for _ in 0..<200 where hang.count == 0 { try await Task.sleep(nanoseconds: 5_000_000) }
        rig.cancel(first)
        let second = rig.start()
        rig.stop(second)
        await rig.wait(for: .ready)
        expectEqual(rig.texts.map(\.dictation), [second])
        expectEqual(speech.givenUp, 1)
        expectEqual(hang.count, 1)
        hang.letGo()
      }
    }

    await Harness.test("a cancel in cleanup leaves the raw text in Recent, and the next one is delivered") {
      let rig = Rig(), hang = Hang()
      rig.cleaner.before = { await hang.wait() }
      await rig.session.open()
      let first = rig.start()
      rig.stop(first)
      await rig.wait(for: .cleaning)
      rig.cancel(first)
      expectEqual(rig.session.phase, .ready)
      expectEqual(rig.results.toRedeliver(appIsAlive: false, now: rig.clock), [])
      expectEqual(rig.results.recent(now: rig.clock).map(\.raw), ["hello there my friend"])
      expectEqual(rig.recordings.list(), [])

      rig.cleaner.before = nil
      let second = rig.start()
      rig.stop(second)
      await rig.wait(for: .ready)
      hang.letGo()
      try await Task.sleep(nanoseconds: 50_000_000)
      expectEqual(rig.texts.map(\.dictation), [second])
      expectEqual(rig.results.recent(now: rig.clock).map(\.dictation), [first])
      expectEqual(rig.awake, 0)
    }

    await Harness.test("a cancel right after the stop, or in its place, keeps the recording") {
      for hasStop in [true, false] {
        let rig = Rig()
        await rig.session.open()
        let id = rig.start()
        if hasStop { rig.stop(id) }
        rig.cancel(id)
        await rig.wait(for: .ready)
        expectEqual(rig.recordings.list().map(\.dictation), [id])
        expectEqual(rig.texts, [])
        expectEqual(rig.speech.calls, 0)
        expectEqual(rig.awake, 0)
      }
    }

    await Harness.test("a cancel whose notification got lost is found on the next tick") {
      let rig = Rig(), hang = Hang()
      rig.speech.before = { await hang.wait() }
      await rig.session.open()
      let id = rig.start()
      rig.stop(id)
      for _ in 0..<200 where hang.count == 0 { try await Task.sleep(nanoseconds: 5_000_000) }
      let silent = IPCChannel(defaults: rig.defaults, notifier: Loopback())
      try silent.send(StopDictation(dictation: id, isCancelled: true), at: rig.clock)
      rig.session.tick()
      expectEqual(rig.session.phase, .ready)
      expectEqual(rig.recordings.list().map(\.dictation), [id])
      hang.letGo()
    }

    await Harness.test("a transcriber that still hangs some seconds after a cancel is let go of") {
      let rig = Rig(limits: SpeechLimits(voice: 1, transcription: 5, load: 0, stuck: 0.05)), hang = Hang()
      rig.speech.isReady = true
      rig.speech.before = { await hang.wait() }
      await rig.session.open()
      let id = rig.start()
      rig.stop(id)
      for _ in 0..<200 where hang.count == 0 { try await Task.sleep(nanoseconds: 5_000_000) }
      rig.cancel(id)
      for _ in 0..<200 where rig.speech.givenUp == 0 { try await Task.sleep(nanoseconds: 5_000_000) }
      expectEqual(rig.speech.givenUp, 1)
      hang.letGo()
    }

    await Harness.test("the link") {
      expect(SessionLink.matches(SessionLink.url))
      expect(SessionLink.matches(URL(string: "OpenWhisprLocal://dictate?x=1")!))
      expect(!SessionLink.matches(URL(string: "openwhisprlocal://settings")!))
      let link = SessionLink.url(from: "com.apple.mobilenotes")
      expect(SessionLink.matches(link))
      expectEqual(SessionLink.app(in: link), "com.apple.mobilenotes")
      expectEqual(SessionLink.url(from: nil), SessionLink.url)
      expectEqual(SessionLink.purpose(of: link), .dictate)
      for app in [nil, "com.apple.mobilenotes"] {
        let link = SessionLink.url(from: app, for: .cleanUp)
        expect(SessionLink.matches(link))
        expectEqual(SessionLink.purpose(of: link), .cleanUp)
        expectEqual(SessionLink.app(in: link), app)
      }
      expectEqual(SessionLink.app(in: SessionLink.url), nil)
    }

    await Harness.test("the timings of each step add up") {
      let clock = StepClock()
      try await Task.sleep(nanoseconds: 20_000_000)
      clock.mark(.gate)
      try await Task.sleep(nanoseconds: 20_000_000)
      clock.mark(.cleaned)
      expectEqual(clock.seconds(.transcribed), 0)
      expect(clock.seconds(.gate) >= 0.02 && clock.seconds(.cleaned) >= 0.02)
    }

    Harness.finish("SessionControllerTests")
  }
}

final class Box: @unchecked Sendable {
  var hasModel: () -> Bool = { true }
  var coolDown: () async -> Void = {}
  var voice: () async -> Void = {}
  var giveUpVoice: () async -> Void = {}
}

/// Something that hangs until the test lets it go.
final class Hang: @unchecked Sendable {
  private let lock = NSLock()
  private var waiting: [CheckedContinuation<Void, Never>] = []
  private var isOpen = false
  /// How many have hung.
  var count: Int { lock.withLock { waiting.count } }
  func wait() async {
    await withCheckedContinuation { continuation in
      let passes = lock.withLock { () -> Bool in
        if !isOpen { waiting.append(continuation) }
        return isOpen
      }
      if passes { continuation.resume() }
    }
  }
  func letGo() {
    let all = lock.withLock { () -> [CheckedContinuation<Void, Never>] in
      isOpen = true
      defer { waiting = [] }
      return waiting
    }
    all.forEach { $0.resume() }
  }
}

final class Seen: @unchecked Sendable { var texts: [String] = [] }

extension PendingResultStore {
  /// Every saved text, however old by the test's clock.
  func toRedeliver(appIsAlive: Bool, now: Date, any: Bool) -> [String] {
    recent(now: now.addingTimeInterval(1e9)).map(\.text)
  }
}
