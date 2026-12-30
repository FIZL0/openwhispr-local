import Foundation
// sources: Sources/Keyboard/DictationRemote.swift

@main
struct KeyboardTests {
  static func main() async {
    await dictating()
    await discarding()
    await cancelling()
    await trouble()
    await delivery()
    await handingOver()
    Harness.finish("KeyboardTests")
  }

  // MARK: - Both ends

  final class LocalNotifier: IPCNotifier {
    var handlers: [String: [() -> Void]] = [:]
    var isDeaf = false
    func post(_ name: String) { if !isDeaf { handlers[name]?.forEach { $0() } } }
    func observe(_ name: String, _ handler: @escaping () -> Void) { handlers[name, default: []].append(handler) }
  }

  final class Rig {
    let suite = "KeyboardTests-\(UUID().uuidString)"
    let defaults: UserDefaults
    let notifier = LocalNotifier()
    /// The app's end.
    let app: IPCChannel
    let results: PendingResultStore
    var clock = Date(timeIntervalSince1970: 1_800_000_000)
    var inserted: [String] = []
    var hints: [String] = []
    var opened = 0
    var opens = true
    var purpose: SessionLink.Purpose?

    init() {
      defaults = UserDefaults(suiteName: suite)!
      app = IPCChannel(defaults: defaults, notifier: notifier)
      results = PendingResultStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(suite))
    }

    deinit {
      defaults.removePersistentDomain(forName: suite)
      try? FileManager.default.removeItem(at: results.directory)
    }

    func keyboard(appears: Bool = true) -> DictationRemote {
      let remote = DictationRemote(
        channel: IPCChannel(defaults: defaults, notifier: notifier), defaults: defaults,
        settings: AppSettings(defaults: defaults), results: results)
      remote.now = { [unowned self] in clock }
      remote.insert = { [unowned self] in inserted += $0.map(\.text) }
      remote.onHint = { [unowned self] in hints.append($0) }
      remote.onError = { [unowned self] in hints.append($0.message) }
      remote.openApp = { [unowned self] in opened += 1; purpose = $0; $1(opens) }
      if appears { remote.appear() }
      return remote
    }

    func beat() { SessionHeartbeat.beat(in: defaults, now: clock) }
    func say(_ phase: SessionState.Phase, _ id: UUID? = nil) throws {
      beat()
      try app.send(SessionState(phase: phase, dictation: id), at: clock)
    }
    func deliver(_ text: String, _ id: UUID, notes: [DictationNote] = []) throws {
      let outcome = DictationOutcome(text: text, raw: "raw", notes: notes)
      try results.deliver(DictationResult(dictation: id, outcome: outcome), over: app, now: clock)
    }
    func waiting() -> Int { results.toRedeliver(appIsAlive: true, now: clock).count }
  }

  static func dictating() async {
    await Harness.test("a whole dictation in a live session") {
      let rig = Rig()
      try rig.say(.ready)
      AppSettings(defaults: rig.defaults).language = "de"
      AppSettings(defaults: rig.defaults).mode = .raw
      let keyboard = rig.keyboard()
      keyboard.tapDictate()
      guard let start = rig.app.latest(StartDictation.self)?.message else { return expect(false, "a start message") }
      let id = start.dictation
      expectEqual(start, StartDictation(dictation: id, language: "de", mode: .raw))
      expectEqual(rig.opened, 0)
      expectEqual(keyboard.phase, .starting(id))
      try rig.say(.recording, id)
      expectEqual(keyboard.phase, .recording(id))
      try rig.app.send(AudioLevels(dictation: UUID(), levels: [1]))
      expectEqual(keyboard.levels, [])
      try rig.app.send(AudioLevels(dictation: id, levels: [0.5, 1]))
      expectEqual(keyboard.levels, [0.5, 1])
      keyboard.tapDictate()
      expectEqual(rig.app.latest(StopDictation.self)?.message.dictation, id)
      expectEqual(keyboard.phase, .transcribing(id))
      keyboard.tick()  // the app's own state still says recording
      expectEqual(keyboard.phase, .transcribing(id))
      try rig.say(.cleaning, id)
      expectEqual(keyboard.phase, .cleaning(id))
      try rig.deliver("Hallo.", id)
      expectEqual(keyboard.phase, .resting)
      try rig.say(.cleaning, id)  // late
      expectEqual(keyboard.phase, .resting)
      try rig.say(.ready)
      expectEqual(rig.inserted, ["Hallo."])
      expectEqual(rig.waiting(), 0)
      expectEqual(rig.hints, [])
    }
    await Harness.test("with no session the app is opened, and the next keyboard goes on with its dictation") {
      let rig = Rig()
      let before = rig.keyboard()
      before.tapDictate()
      expectEqual(rig.opened, 1)
      guard let id = rig.app.latest(StartDictation.self)?.message.dictation else { return expect(false, "a start") }
      before.disappear()
      try rig.say(.ready)
      try rig.say(.recording, id)
      let after = rig.keyboard()
      expectEqual(after.phase, .recording(id))
      after.tapDictate()
      expectEqual(rig.app.latest(StopDictation.self)?.message.dictation, id)
      try rig.deliver("Hello.", id)
      expectEqual(rig.inserted, ["Hello."])  // once: the keyboard behind the scenes stays out of it
    }
    await Harness.test("a tap while it starts takes the request back") {
      let rig = Rig()
      try rig.say(.ready)
      let keyboard = rig.keyboard()
      keyboard.tapDictate()
      let id = keyboard.phase.dictation
      keyboard.tapDictate()
      expectEqual(keyboard.phase, .resting)
      expectEqual(rig.app.latest(StopDictation.self)?.message.dictation, id)
    }
  }

  static func discarding() async {
    await Harness.test("a discarded recording is over at once, and no text of it is ever inserted") {
      let rig = Rig()
      let id = UUID()
      try rig.say(.recording, id)
      let keyboard = rig.keyboard()
      keyboard.discard()
      expectEqual(keyboard.phase, .resting)
      expectEqual(rig.app.latest(StopDictation.self)?.message, StopDictation(dictation: id, isDiscarded: true))
      try rig.say(.transcribing, id)
      expectEqual(keyboard.phase, .resting)
      // The app had stopped by itself just before, so its text comes all the same.
      try rig.deliver("Hello.", id)
      expectEqual(rig.inserted, [])
      expectEqual(rig.waiting(), 0)
      try rig.app.send(DictationError(dictation: id, code: .noSpeech, message: "None"), at: rig.clock)
      expectEqual(rig.hints, [])
      try rig.say(.ready)
      keyboard.tapDictate()
      expect(keyboard.phase.dictation != nil && keyboard.phase.dictation != id, "a new dictation")
    }
    await Harness.test("only a recording can be discarded") {
      let rig = Rig()
      let id = UUID()
      try rig.say(.cleaning, id)
      let keyboard = rig.keyboard()
      keyboard.discard()
      expectEqual(keyboard.phase, .cleaning(id))
      expect(rig.app.latest(StopDictation.self) == nil)
    }
  }

  static func cancelling() async {
    await Harness.test("a cancel rests at once, a late result is not inserted but stays in Recent, and the next one starts") {
      for phase in [SessionState.Phase.transcribing, .cleaning] {
        let rig = Rig()
        let id = UUID()
        try rig.say(phase, id)
        let keyboard = rig.keyboard()
        if phase == .cleaning { try rig.results.saveRaw("raw", dictation: id, now: rig.clock) }
        keyboard.cancel()
        expectEqual(keyboard.phase, .resting)
        expectEqual(rig.app.latest(StopDictation.self)?.message, StopDictation(dictation: id, isCancelled: true))
        try rig.say(.cleaning, id)  // the app has not seen it yet
        expectEqual(keyboard.phase, .resting)
        keyboard.tapDictate()
        guard case .starting(let next) = keyboard.phase else { return expect(false, "a new dictation") }
        expect(next != id)
        try rig.deliver("Late.", id)
        expectEqual(keyboard.phase, .starting(next))
        try rig.app.send(DictationError(dictation: id, code: .transcriptionFailed, message: "Failed"), at: rig.clock)
        try rig.say(.recording, next)
        expectEqual(keyboard.phase, .recording(next))
        keyboard.tapDictate()
        try rig.deliver("Next.", next)
        _ = rig.keyboard()  // another one does not insert it either
        expectEqual(rig.inserted, ["Next."])
        expectEqual(rig.hints, [])
        expectEqual(rig.results.recent(now: rig.clock + 60).map(\.text), ["Late."])
      }
    }
    await Harness.test("a cancel with an app that is gone leaves the words in Recent") {
      let rig = Rig()
      let id = UUID()
      try rig.say(.cleaning, id)
      try rig.results.saveRaw("raw words", dictation: id, now: rig.clock)
      let keyboard = rig.keyboard()
      rig.notifier.isDeaf = true
      keyboard.cancel()
      expectEqual(keyboard.phase, .resting)
      rig.clock += 10
      _ = rig.keyboard()
      expectEqual(rig.inserted, [])
      expectEqual(rig.results.recent(now: rig.clock + 60).map(\.text), ["raw words"])
    }
    await Harness.test("only a dictation that is processed can be cancelled") {
      let rig = Rig()
      let id = UUID()
      try rig.say(.recording, id)
      let keyboard = rig.keyboard()
      keyboard.cancel()
      expectEqual(keyboard.phase, .recording(id))
      expect(rig.app.latest(StopDictation.self) == nil)
    }
  }

  static func trouble() async {
    await Harness.test("a live app that does not answer is opened, then given up on") {
      let rig = Rig()
      try rig.say(.ready)
      let keyboard = rig.keyboard()
      keyboard.tapDictate()
      rig.clock += 2
      keyboard.tick()
      expectEqual(rig.opened, 0)
      rig.clock += 1
      keyboard.tick()
      keyboard.tick()
      expectEqual(rig.opened, 1)
      rig.clock += 8
      keyboard.tick()
      expectEqual(keyboard.phase, .resting)
      expectEqual(rig.hints.count, 1)
    }
    await Harness.test("an app that can't be opened") {
      let rig = Rig()
      rig.opens = false
      let keyboard = rig.keyboard()
      keyboard.tapDictate()
      expectEqual(keyboard.phase, .resting)
      expectEqual(rig.hints.count, 1)
      // Taken back, so that opening the app by hand records nothing.
      expect(rig.app.latest(StartDictation.self) != nil)
      expectEqual(rig.app.latest(StopDictation.self)?.message.dictation, rig.app.latest(StartDictation.self)?.message.dictation)
    }
    await Harness.test("an app that is gone: its raw text is inserted, else a hint says so") {
      for hasText in [true, false] {
        let rig = Rig()
        let id = UUID()
        try rig.say(.cleaning, id)
        if hasText { try rig.results.saveRaw("raw words", dictation: id, now: rig.clock) }
        let keyboard = rig.keyboard()
        expectEqual(keyboard.phase, .cleaning(id))
        expectEqual(rig.inserted, [])
        rig.clock += 6
        keyboard.tick()
        expectEqual(keyboard.phase, .resting)
        expectEqual(rig.inserted, hasText ? ["raw words"] : [])
        expectEqual(rig.hints, [hasText ? DictationNote.cleanupFailed.message : "OpenWhispr Local was closed. Tap Dictate to start again."])
      }
    }
    await Harness.test("an error ends its dictation and is said once") {
      let rig = Rig()
      let id = UUID()
      try rig.say(.transcribing, id)
      let keyboard = rig.keyboard()
      try rig.app.send(DictationError(dictation: UUID(), code: .transcriptionFailed, message: "Other"), at: rig.clock)
      expectEqual(keyboard.phase, .transcribing(id))
      try rig.app.send(DictationError(dictation: id, code: .transcriptionFailed, message: "Failed"), at: rig.clock)
      expectEqual(keyboard.phase, .resting)
      keyboard.disappear()
      _ = rig.keyboard()
      expectEqual(rig.hints, ["Failed"])
      // One that came while the app was in front.
      let away = Rig()
      try away.app.send(DictationError(dictation: nil, code: .microphoneDenied, message: "Denied"), at: away.clock)
      _ = away.keyboard()
      expectEqual(away.hints, ["Denied"])
    }
    await Harness.test("an error whose message got lost is still said, once") {
      let rig = Rig()
      try rig.say(.ready)
      let keyboard = rig.keyboard()
      keyboard.tapDictate()
      let id = keyboard.phase.dictation!
      try rig.say(.transcribing, id)
      rig.notifier.isDeaf = true
      try rig.app.send(DictationError(dictation: id, code: .transcriptionFailed, message: "Took too long."), at: rig.clock)
      try rig.say(.ready)
      rig.notifier.isDeaf = false
      expectEqual(keyboard.phase, .transcribing(id))
      keyboard.tick()
      expectEqual(keyboard.phase, .resting)
      keyboard.tick()
      expectEqual(rig.hints, ["Took too long."])
    }

    await Harness.test("an error said as the app opens is said again by the next keyboard, and by no other") {
      let rig = Rig()
      let leaving = rig.keyboard()
      leaving.tapDictate()
      expectEqual(rig.opened, 1)
      try rig.app.send(DictationError(dictation: nil, code: .microphoneBusy, message: "Busy"), at: rig.clock)
      expectEqual(rig.hints, ["Busy"])
      leaving.disappear()
      let next = rig.keyboard()
      expectEqual(rig.hints, ["Busy", "Busy"])
      next.disappear()
      leaving.appear()
      expectEqual(rig.hints, ["Busy", "Busy"])
    }
    await Harness.test("a microphone that is not allowed is said until the person acts on it") {
      for acts in [{ $0.forgetError() }, { $0.tapDictate() }] as [(DictationRemote) -> Void] {
        let rig = Rig()
        try rig.app.send(DictationError(dictation: nil, code: .microphoneDenied, message: "Denied"), at: rig.clock)
        rig.keyboard().disappear()
        let next = rig.keyboard()
        expectEqual(rig.hints, ["Denied", "Denied"])
        acts(next)
        next.disappear()
        _ = rig.keyboard()
        expectEqual(rig.hints, ["Denied", "Denied"])
      }
    }
    await Harness.test("a dictation that ends with no text just ends") {
      let rig = Rig()
      let id = UUID()
      try rig.say(.transcribing, id)
      let keyboard = rig.keyboard()
      try rig.say(.ready)
      expectEqual(keyboard.phase, .resting)
      expectEqual(rig.hints, [])
    }
  }

  static func handingOver() async {
    let raw = DictationOutcome(text: "Raw words", raw: "um raw words", notes: [])
    await Harness.test("a transcript of the keyboard's own: the app is opened for it, and its text is inserted once") {
      let rig = Rig()
      let before = rig.keyboard(), id = UUID()
      expect(before.handOver(raw, dictation: id, language: "de"))
      expectEqual(rig.opened, 1)
      expectEqual(rig.purpose, .cleanUp)
      expectEqual(before.phase, .cleaning(id))
      expectEqual(
        rig.app.latest(StartDictation.self)?.message,
        StartDictation(dictation: id, language: "de", mode: .polished, heard: "um raw words"))
      rig.clock += 1
      before.tick()  // the app is still coming up
      expectEqual(rig.inserted, [])
      before.disappear()
      try rig.say(.cleaning, id)
      let after = rig.keyboard()  // the person went back early
      expectEqual(after.phase, .cleaning(id))
      expectEqual(rig.inserted, [])
      try rig.deliver("Clean words.", id)
      try rig.say(.off)
      expectEqual(rig.inserted, ["Clean words."])
      expectEqual(after.phase, .resting)
      after.disappear()
      _ = rig.keyboard()
      expectEqual(rig.inserted, ["Clean words."])
      expectEqual(rig.hints, [])
      expectEqual(rig.waiting(), 0)
    }
    await Harness.test("the same keyboard or a new one is back after the app is done") {
      for isSame in [true, false] {
        let rig = Rig()
        let before = rig.keyboard(), id = UUID()
        _ = before.handOver(raw, dictation: id, language: "de")
        before.disappear()
        try rig.deliver("Clean words.", id)
        try rig.app.send(SessionState(phase: .off, dictation: nil), at: rig.clock)
        SessionHeartbeat.stop(in: rig.defaults)
        let after = isSame ? before : rig.keyboard(appears: false)
        after.appear()
        expectEqual(rig.inserted, ["Clean words."])
        expectEqual(after.phase, .resting)
      }
    }
    await Harness.test("an app that can't be opened or never answers: the raw text is inserted, once") {
      for opens in [false, true] {
        let rig = Rig()
        rig.opens = opens
        let keyboard = rig.keyboard(), id = UUID()
        _ = keyboard.handOver(raw, dictation: id, language: "de")
        if opens {
          expectEqual(rig.inserted, [])
          rig.clock += 11
          keyboard.tick()
        }
        expectEqual(rig.inserted, ["Raw words"])
        expectEqual(keyboard.phase, .resting)
        expectEqual(rig.hints, [DictationNote.cleanupFailed.message])
        expectEqual(rig.app.latest(StopDictation.self)?.message.dictation, id)
        try rig.deliver("Late.", id)
        expectEqual(rig.inserted, ["Raw words"])
        expectEqual(rig.waiting(), 0)
      }
    }
    await Harness.test("an app that answers with an error: the raw text is inserted") {
      let rig = Rig()
      let keyboard = rig.keyboard(), id = UUID()
      _ = keyboard.handOver(raw, dictation: id, language: "de")
      try rig.app.send(DictationError(dictation: id, code: .microphoneBusy, message: "Busy"), at: rig.clock)
      expectEqual(rig.inserted, ["Raw words"])
      expectEqual(keyboard.phase, .resting)
      expectEqual(rig.hints, [DictationNote.cleanupFailed.message])
    }
    await Harness.test("a keyboard that was paused looks at the app before it gives up on it") {
      let rig = Rig()
      let keyboard = rig.keyboard(), id = UUID()
      _ = keyboard.handOver(raw, dictation: id, language: "de")
      rig.notifier.isDeaf = true
      rig.clock += 11
      try rig.say(.cleaning, id)
      keyboard.tick()
      expectEqual(keyboard.phase, .cleaning(id))
      expectEqual(rig.inserted, [])
    }
    await Harness.test("a session that has begun meanwhile cleans up in place; one that does not answer is opened") {
      let rig = Rig()
      try rig.say(.ready)
      let keyboard = rig.keyboard(), id = UUID()
      _ = keyboard.handOver(raw, dictation: id, language: "de")
      keyboard.tick()  // the app still says ready
      expectEqual(keyboard.phase, .cleaning(id))
      expectEqual(rig.opened, 0)
      rig.clock += 3
      keyboard.tick()
      expectEqual(rig.opened, 1)
      try rig.say(.cleaning, id)
      try rig.deliver("Clean words.", id)
      expectEqual(rig.inserted, ["Clean words."])
      expectEqual(keyboard.phase, .resting)
    }
    await Harness.test("an app that stayed ready cleans up in the background, and is not opened") {
      let rig = Rig()
      ReadyUntil.set(rig.clock + 60, in: rig.defaults)
      let keyboard = rig.keyboard(), id = UUID()
      expect(!keyboard.isAppAlive, "no session: the keyboard records itself")
      _ = keyboard.handOver(raw, dictation: id, language: "de")
      rig.clock += 2
      keyboard.tick()  // iOS is still waking it
      expectEqual(keyboard.phase, .cleaning(id))
      try rig.say(.cleaning, id)
      rig.clock += 4
      rig.beat()
      keyboard.tick()
      try rig.deliver("Clean words.", id)
      expectEqual(rig.inserted, ["Clean words."])
      expectEqual(rig.opened, 0)
      expectEqual(keyboard.phase, .resting)
    }
    await Harness.test("an app that should be ready but is gone is opened; with no answer then, the raw text is inserted") {
      let rig = Rig()
      ReadyUntil.set(rig.clock + 60, in: rig.defaults)
      let keyboard = rig.keyboard(), id = UUID()
      _ = keyboard.handOver(raw, dictation: id, language: "de")
      expectEqual(rig.opened, 0)
      rig.clock += 3
      keyboard.tick()
      expectEqual(rig.opened, 1)
      expectEqual(rig.purpose, .cleanUp)
      expectEqual(rig.inserted, [])
      rig.clock += 8
      keyboard.tick()
      expectEqual(rig.inserted, ["Raw words"])
      expectEqual(keyboard.phase, .resting)
    }
    await Harness.test("once the time to stay ready has passed, the app is opened at once") {
      let rig = Rig()
      ReadyUntil.set(rig.clock - 1, in: rig.defaults)
      _ = rig.keyboard().handOver(raw, dictation: UUID(), language: "de")
      expectEqual(rig.opened, 1)
    }
    await Harness.test("a cancel while the app is asked: nothing is inserted, and the words are in Recent") {
      let rig = Rig()
      let keyboard = rig.keyboard(), id = UUID()
      _ = keyboard.handOver(raw, dictation: id, language: "de")
      keyboard.cancel()
      expectEqual(keyboard.phase, .resting)
      rig.clock += 11
      _ = rig.keyboard()
      expectEqual(rig.inserted, [])
      expectEqual(rig.results.recent(now: rig.clock + 60).map(\.text), ["Raw words"])
    }
  }

  static func delivery() async {
    await Harness.test("a result whose message got lost is still inserted, once") {
      let rig = Rig()
      let id = UUID()
      try rig.say(.cleaning, id)
      let keyboard = rig.keyboard()
      rig.notifier.isDeaf = true
      try rig.deliver("Hello.", id, notes: [.cleanupFailed])
      keyboard.tick()
      keyboard.tick()
      rig.notifier.isDeaf = false
      try rig.app.send(DictationResult(
        dictation: id, outcome: DictationOutcome(text: "Hello.", raw: "hello", notes: [])), at: rig.clock)
      expectEqual(rig.inserted, ["Hello."])
      expectEqual(rig.hints, [DictationNote.cleanupFailed.message])
      expectEqual(keyboard.phase, .resting)
    }
    await Harness.test("a keyboard that appears inserts what waits, oldest first, and leaves what is too old") {
      let rig = Rig()
      try rig.deliver("Old.", UUID())
      rig.clock += 60
      try rig.deliver("One.", UUID())
      rig.clock += 1
      try rig.deliver("Two.", UUID())
      _ = rig.keyboard()
      expectEqual(rig.inserted, ["One.", "Two."])
      expectEqual(rig.results.recent(now: rig.clock + 60).map(\.text), ["Old."])
    }
    await Harness.test("a keyboard that iOS paused does not insert an old result") {
      let rig = Rig()
      let keyboard = rig.keyboard()
      try rig.app.send(DictationResult(
        dictation: UUID(), outcome: DictationOutcome(text: "Old.", raw: "old", notes: [])), at: rig.clock - 60)
      expectEqual(rig.inserted, [])
      expectEqual(keyboard.phase, .resting)
    }
    await Harness.test("a result with no words is not inserted, and stays in Recent") {
      let rig = Rig()
      let id = UUID()
      try rig.say(.transcribing, id)
      let keyboard = rig.keyboard()
      try rig.deliver("", id)
      expectEqual(keyboard.phase, .resting)
      try rig.say(.ready)
      expectEqual(rig.inserted, [])
      expectEqual(rig.hints.count, 1)
      expectEqual(rig.waiting(), 1)
    }
  }
}
