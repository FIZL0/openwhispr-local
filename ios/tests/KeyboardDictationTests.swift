import Foundation
// sources: Sources/Keyboard/DictationRemote.swift Sources/Keyboard/KeyboardDictation.swift Sources/Keyboard/KeyboardTake.swift

@main
@MainActor
struct KeyboardDictationTests {
  static func main() async {
    await choosing()
    await recording()
    await endings()
    await texts()
    await polished()
    await cleanedInApp()
    Harness.finish("KeyboardDictationTests")
  }

  final class FakeCapture: TakeCapture {
    var onEvent: ((TakeEvent) -> Void)?
    var log: [String] = []
    func start() { log.append("start") }
    func stop() { log.append("stop") }
    func close() { log.append("close") }
    func say(_ event: TakeEvent) { onEvent?(event) }
    func open() { say(.started(sampleRate: 16_000)) }
    /// Sound at half of the loudest.
    func hear(seconds: Double) {
      let samples = [Int16](repeating: 16_384, count: Int(seconds * 16_000))
      say(.samples(samples.withUnsafeBytes { Data($0) }))
    }
  }

  final class FakeTranscriber: TakeTranscriber {
    var canTranscribe = true
    /// What it hears; nil: it fails.
    var hears: String? = "um hello there"
    /// It gives no text until this is false.
    var isHeld = false
    var log: [String] = []
    var seconds: [Double] = []
    func load() { log.append("load") }
    func memoryWarning() { log.append("warning") }
    func appear() {}
    func disappear() {}
    func text(of audio: DictationAudio, language: String) async throws -> String {
      seconds.append(audio.duration)
      log.append(language)
      while isHeld { try await Task.sleep(nanoseconds: 1_000_000) }
      guard let hears else { throw CancellationError() }
      return hears
    }
  }

  final class FakeCleaner: TakeCleaner {
    /// What it makes of the text; nil: it fails.
    var makes: String? = "Hello there."
    var note = DictationNote.cleanupFailed
    var isHeld = false
    var log: [String] = []
    var wasCancelled = false
    func warm(language: String) { log.append("warm \(language)") }
    func clean(_ text: String, language: String) async -> (text: String?, notes: [DictationNote]) {
      log.append("clean \(language) \(text)")
      while isHeld, !Task.isCancelled { try? await Task.sleep(nanoseconds: 1_000_000) }
      wasCancelled = Task.isCancelled
      return makes.map { ($0, []) } ?? (nil, [note])
    }
  }

  @MainActor
  final class Rig {
    let folder: URL
    let recordings: KeptRecordings
    let results: PendingResultStore
    let transcriber = FakeTranscriber()
    let cleaner = FakeCleaner()
    var outcomes: [KeyboardOutcomeNote] = []
    var inserted: [PendingResult] = []

    init() {
      folder = FileManager.default.temporaryDirectory.appendingPathComponent("KeyboardDictation-\(UUID().uuidString)")
      recordings = KeptRecordings(directory: folder.appendingPathComponent("Recordings"))
      results = PendingResultStore(directory: folder.appendingPathComponent("PendingResults"))
    }
    var captures: [FakeCapture] = []
    var clock = Date(timeIntervalSince1970: 1_800_000_000)
    var hints: [String] = []
    var levels: [Float] = []
    var handedOver = 0
    var cleansInApp = false
    /// The app takes what it is given to clean up.
    var takes = true
    var given: [DictationOutcome] = []

    deinit { try? FileManager.default.removeItem(at: folder) }

    @MainActor func keyboard() -> KeyboardDictation {
      let keyboard = KeyboardDictation(recordings: recordings, results: results, transcriber: transcriber, cleaner: cleaner)
      keyboard.onCleaned = { [unowned self] in outcomes.append($0) }
      keyboard.now = { [unowned self] in clock }
      keyboard.onHint = { [unowned self] in hints.append($0) }
      keyboard.onLevels = { [unowned self] in levels += $0 }
      keyboard.onCannotRecord = { [unowned self] _ in handedOver += 1 }
      keyboard.insert = { [unowned self] in inserted.append($0) }
      keyboard.words = { ["Hallo"] }
      keyboard.cleansInApp = { [unowned self] in cleansInApp }
      keyboard.handOver = { [unowned self] in given.append($1); return takes }
      keyboard.makeCapture = { [unowned self] in
        captures.append(FakeCapture())
        return captures.last!
      }
      keyboard.appear()
      keyboard.prepare()
      return keyboard
    }

    /// A keyboard that has recorded this much.
    @MainActor func recording(_ seconds: Double, mode: DictationMode = .raw) -> KeyboardDictation {
      let keyboard = keyboard()
      keyboard.start(language: "de", mode: mode)
      captures.last!.open()
      captures.last!.hear(seconds: seconds)
      return keyboard
    }

    /// Until the text is made.
    @MainActor func settle(_ keyboard: KeyboardDictation) async {
      let end = Date().addingTimeInterval(20)
      while keyboard.phase != .resting, Date() < end { try? await Task.sleep(nanoseconds: 1_000_000) }
      expectEqual(keyboard.phase, .resting)
    }

    func kept() throws -> (KeptRecording, DictationAudio)? {
      guard let first = recordings.list().first else { return nil }
      return (first, try recordings.audio(of: first.dictation))
    }
    func files() -> Int { (try? FileManager.default.contentsOfDirectory(atPath: recordings.directory.path).count) ?? 0 }
  }

  static func choosing() async {
    await Harness.test("when the keyboard records and when the app is opened") {
      let good = KeyboardDictation.Conditions(
        iOS: 26, hasFullAccess: true, isMicrophoneAllowed: true, mode: .raw, hasCleanupServer: false, ribbonProblem: nil,
        appleHears: false, freeMemory: 160 * 1_048_576)
      func with(_ change: (inout KeyboardDictation.Conditions) -> Void) -> Bool {
        var conditions = good
        change(&conditions)
        return conditions.appReason == nil
      }
      expect(with { _ in })
      expect(with { $0.freeMemory = 0 }, "iOS does not say how much memory is free")
      expect(!with { $0.iOS = 18 })
      expect(!with { $0.iOS = 25 })
      expect(!with { $0.hasFullAccess = false })
      expect(!with { $0.isMicrophoneAllowed = false })
      expect(!with { $0.freeMemory = 31 * 1_048_576 })
      expect(with { $0.mode = .polished })
      expect(with { $0.hasCleanupServer = true }, "Raw needs no server")
      expect(!with { ($0.mode, $0.hasCleanupServer) = (.polished, true) }, "the app asks the person's server")
    }
    // Ribbon 1 ready in the keyboard, then one thing wrong with it.
    let ready = KeyboardDictation.RibbonState(
      isHere: true, hasFailed: false, isSetAside: false, isLoading: false, sinceWarning: .infinity, hasRoom: true)
    func reason(_ ribbon: KeyboardDictation.RibbonState, appleHears: Bool) -> KeyboardDictation.AppReason? {
      KeyboardDictation.Conditions(
        iOS: 27, hasFullAccess: true, isMicrophoneAllowed: true, mode: .raw, hasCleanupServer: false,
        ribbonProblem: ribbon.problem(isAhead: false), appleHears: appleHears, freeMemory: 76 * 1_048_576).appReason
    }
    typealias Change = (inout KeyboardDictation.RibbonState) -> Void
    let problems: [(String, KeyboardDictation.RibbonProblem, Change)] = [
      ("Ribbon 1 not downloaded", .notHere, { $0.isHere = false }),
      ("a load that failed", .didNotLoad, { $0.hasFailed = true }),
      ("Ribbon 1 set aside by the kill guard", .setAside, { $0.isSetAside = true }),
      ("no room for Ribbon 1", .noRoom, { $0.hasRoom = false }),
    ]
    for (name, problem, change) in problems {
      await Harness.test("\(name): the keyboard records when Apple's speech recognition can hear it") {
        var ribbon = ready
        change(&ribbon)
        expectEqual(reason(ribbon, appleHears: true), nil)
        expectEqual(reason(ribbon, appleHears: false), .noSpeech(problem))
        expectEqual(ribbon.problem(isAhead: true), problem)
      }
    }
    await Harness.test("a memory warning in the last 5 minutes: the keyboard records, and Ribbon 1 is not loaded ahead") {
      var ribbon = ready
      ribbon.sinceWarning = 20
      expectEqual(reason(ribbon, appleHears: true), nil)
      expectEqual(reason(ribbon, appleHears: false), nil)
      expectEqual(ribbon.problem(isAhead: true), .memoryWarning)
      ribbon.hasRoom = false
      expectEqual(reason(ribbon, appleHears: false), .noSpeech(.noRoom))
      ribbon.sinceWarning = 301
      ribbon.hasRoom = true
      expectEqual(ribbon.problem(isAhead: true), nil)
    }
    await Harness.test("while Ribbon 1 loads the keyboard records, whatever the room") {
      var ribbon = ready
      (ribbon.isLoading, ribbon.hasRoom, ribbon.sinceWarning) = (true, false, 1)
      expectEqual(reason(ribbon, appleHears: false), nil)
    }
    await Harness.test("a microphone that does not open hands over to the app") {
      for how in 0..<3 {
        let rig = Rig(), keyboard = rig.keyboard()
        keyboard.start(language: "en", mode: .raw)
        switch how {
        case 0: rig.captures[0].say(.failed("NotAllowedError"))
        case 1: rig.captures[0].say(.started(sampleRate: 48_000))
        default:
          rig.clock += 2
          keyboard.tick()
          expectEqual(rig.handedOver, 0)
          rig.clock += 2
          keyboard.tick()
        }
        expectEqual(rig.handedOver, 1)
        expectEqual(keyboard.phase, .resting)
        expectEqual(rig.captures[0].log, ["start", "close"])
        expectEqual(rig.files(), 0)
      }
    }
  }

  static func recording() async {
    await Harness.test("a whole take, with the sound on disk as it comes") {
      let rig = Rig(), keyboard = rig.keyboard()
      expectEqual(rig.captures.count, 1)
      expectEqual(rig.captures[0].log, [])
      keyboard.start(language: "de", mode: .polished)
      guard case .starting(let id) = keyboard.phase else { return expect(false, "starting") }
      rig.captures[0].open()
      expectEqual(keyboard.phase, .recording(id))
      rig.captures[0].hear(seconds: 1.5)
      // The keyboard could be ended here.
      guard let (running, sound) = try rig.kept() else { return expect(false, "a recording on disk") }
      expectEqual(running.seconds, 1.5)
      expectEqual(running.waitsForKeyboard, true)
      expectEqual(sound.samples.count, 24_000)
      let wav = try Data(contentsOf: rig.recordings.wav(of: id))
      expectEqual(wav, DictationAudio(samples: sound.samples).wav())
      expectEqual(rig.levels.count, 1)
      expect(abs(rig.levels[0] + 6.02) < 0.01, "half of the loudest is -6 dB")

      keyboard.stop()
      expectEqual(keyboard.phase, .transcribing(id))
      rig.captures[0].hear(seconds: 0.064)  // what the page still held
      rig.transcriber.isHeld = true
      rig.captures[0].say(.stopped)
      expectEqual(keyboard.phase, .transcribing(id))
      guard let (whole, _) = try rig.kept() else { return expect(false, "the recording") }
      expectEqual(whole.dictation, id)
      expectEqual(whole.language, "de")
      expectEqual(whole.seconds, 1.564)
      expectEqual(whole.waitsForKeyboard, true)
      expectEqual(whole.isWhole, true)
      rig.clock += 30  // the first load takes its time
      keyboard.tick()
      expectEqual(keyboard.phase, .transcribing(id))

      rig.transcriber.isHeld = false
      await rig.settle(keyboard)
      expectEqual(rig.transcriber.seconds, [1.564])
      expect(rig.transcriber.log.contains("load"), "loaded ahead of its use")
      expect(rig.transcriber.log.contains("de"))
      expectEqual(rig.inserted.map(\.dictation), [id])
      expectEqual(rig.inserted.map(\.raw), ["um hello there"])
      expectEqual(rig.hints, [])
      expectEqual(rig.files(), 0)

      keyboard.start(language: "de", mode: .raw)
      expectEqual(rig.captures.count, 1)  // the page is used again
      expectEqual(rig.captures[0].log, ["start", "stop", "start"])
    }
    await Harness.test("a stop the page does not answer") {
      let rig = Rig(), keyboard = rig.recording(1)
      keyboard.stop()
      rig.clock += 1.5
      keyboard.tick()
      await rig.settle(keyboard)
      expectEqual(rig.inserted.count, 1)
    }
    await Harness.test("a cancel after the stop rests at once, and the recording stays") {
      let rig = Rig(), keyboard = rig.recording(1)
      keyboard.stop()
      let late = rig.captures[0].onEvent
      keyboard.cancel()
      expectEqual(keyboard.phase, .resting)
      expectEqual(rig.recordings.list().count, 1)
      keyboard.start(language: "en", mode: .raw)
      rig.captures.last!.open()
      late?(.stopped)
      guard case .recording = keyboard.phase else { return expect(false, "the next take goes on") }
      expectEqual(rig.transcriber.seconds, [])
    }
    await Harness.test("discarded, taken back and accidental taps leave nothing") {
      for how in 0..<3 {
        let rig = Rig()
        let keyboard: KeyboardDictation
        switch how {
        case 0:
          keyboard = rig.recording(2)
          keyboard.discard()
        case 1:
          keyboard = rig.keyboard()
          keyboard.start(language: "en", mode: .raw)
          keyboard.stop()
          rig.captures[0].open()  // too late
        default:
          keyboard = rig.recording(0.2)
          keyboard.stop()
          rig.captures[0].say(.stopped)
        }
        expectEqual(keyboard.phase, .resting)
        expectEqual(rig.files(), 0)
        expectEqual(rig.hints, [])
        expectEqual(rig.handedOver, 0)
      }
    }
    await Harness.test("a forgotten recording is stopped") {
      let rig = Rig(), keyboard = rig.recording(KeyboardDictation.longestTake)
      guard case .transcribing = keyboard.phase else { return expect(false, "stopping") }
      expectEqual(rig.captures[0].log, ["start", "stop"])
    }
  }

  static func endings() async {
    await Harness.test("a hide ends the take, and the next keyboard inserts its text") {
      let rig = Rig(), keyboard = rig.recording(1.2), page = rig.captures[0]
      let say = page.onEvent
      keyboard.disappear()
      expectEqual(keyboard.phase, .resting)
      expectEqual(page.log.last, "close")
      say?(.samples(Data(count: 32_000)))  // sound after the return
      expectEqual(try rig.kept()?.1.duration, 1.2)
      expectEqual(rig.hints, [])
      expectEqual(rig.transcriber.seconds, [])
      rig.clock += 20
      await rig.settle(rig.keyboard())
      expectEqual(rig.inserted.map(\.raw), ["um hello there"])
      expectEqual(rig.hints.count, 1)
      expectEqual(rig.files(), 0)
      await rig.settle(rig.keyboard())
      expectEqual(rig.inserted.count, 1)
      expectEqual(rig.hints.count, 1)
    }
    await Harness.test("a keyboard iOS ended in the middle: later its text goes to Recent, not into a field") {
      let rig = Rig()
      _ = rig.recording(3)
      rig.clock += 60
      await rig.settle(rig.keyboard())
      expectEqual(rig.hints.count, 1)
      expectEqual(rig.inserted.count, 0)
      expectEqual(rig.results.recent(now: rig.clock).map(\.raw), ["um hello there"])
      expectEqual(rig.results.toRedeliver(appIsAlive: false, now: rig.clock).count, 0)
      expectEqual(rig.files(), 0)
    }
    await Harness.test("two that wait are inserted in the order they were said") {
      let rig = Rig()
      rig.recording(1).disappear()
      let first = rig.recordings.list()[0].dictation
      rig.clock += 5
      rig.transcriber.canTranscribe = true
      let second = KeptRecording(
        dictation: UUID(), language: "en", mode: .raw, recordedAt: rig.clock, seconds: 2, waitsForKeyboard: true)
      try rig.recordings.keep(DictationAudio(samples: [Float](repeating: 0.5, count: 32_000)), as: second)
      await rig.settle(rig.keyboard())
      expectEqual(rig.inserted.map(\.dictation), [first, second.dictation])
    }
    await Harness.test("without Ribbon 1 the next keyboard says once that it is in Recent") {
      let rig = Rig()
      rig.recording(3).disappear()
      rig.transcriber.canTranscribe = false
      _ = rig.keyboard()
      expectEqual(rig.hints.count, 1)
      expectEqual(rig.recordings.list().count, 1)
      rig.transcriber.canTranscribe = true
      _ = rig.keyboard()
      expectEqual(rig.hints.count, 1)
      expectEqual(rig.transcriber.seconds, [])
    }
    await Harness.test("after a day it is only in Recent") {
      let rig = Rig()
      rig.recording(3).disappear()
      rig.clock += 25 * 60 * 60
      _ = rig.keyboard()
      expectEqual(rig.hints, [])
      expectEqual(rig.recordings.list().count, 1)
      expectEqual(rig.transcriber.seconds, [])
    }
    await Harness.test("a lost microphone ends the take, and what was said is inserted") {
      for how in 0..<2 {
        let rig = Rig(), keyboard = rig.recording(1)
        if how == 0 {
          rig.captures[0].say(.lost("mute"))
        } else {
          rig.clock += 2.5
          keyboard.tick()
        }
        await rig.settle(keyboard)
        expectEqual(rig.hints.count, 1)
        expectEqual(rig.transcriber.seconds, [1])
        expectEqual(rig.inserted.count, 1)
        expectEqual(rig.files(), 0)
        expectEqual(rig.captures.count, 2)  // a new page, ready for the next tap
        keyboard.start(language: "en", mode: .raw)
        expectEqual(rig.captures.count, 2)
        expectEqual(rig.captures[1].log, ["start"])
      }
    }
    await Harness.test("a page that ends at rest is made again") {
      let rig = Rig(), keyboard = rig.keyboard()
      rig.captures[0].say(.lost("the page ended"))
      expectEqual(rig.hints, [])
      keyboard.start(language: "en", mode: .raw)
      expectEqual(rig.captures.count, 2)
      expectEqual(rig.captures[1].log, ["start"])
    }
    await Harness.test("a note from before there were keyboard recordings can be read") {
      let rig = Rig()
      try rig.recordings.makeFolder()
      let id = UUID()
      let old = #"{"dictation":"\#(id.uuidString)","language":"en","mode":"raw","recordedAt":0,"seconds":2}"#
      try Data(old.utf8).write(to: rig.recordings.directory.appendingPathComponent(id.uuidString + ".json"))
      expectEqual(rig.recordings.list().map(\.dictation), [id])
    }
  }
  static func texts() async {
    await Harness.test("a take that gives no text stays in Recent") {
      let rig = Rig(), keyboard = rig.recording(2)
      rig.transcriber.hears = nil
      keyboard.stop()
      rig.captures[0].say(.stopped)
      await rig.settle(keyboard)
      expectEqual(rig.inserted.count, 0)
      expectEqual(rig.hints.count, 1)
      expectEqual(try rig.kept()?.1.duration, 2)
      expect(try rig.kept()?.0.waitsForKeyboard == nil, "it is not tried again by itself")
    }
    await Harness.test("a take with no speech leaves nothing") {
      let rig = Rig(), keyboard = rig.recording(2)
      rig.transcriber.hears = " "
      keyboard.stop()
      rig.captures[0].say(.stopped)
      await rig.settle(keyboard)
      expectEqual(rig.hints, ["No speech was heard."])
      expectEqual(rig.files(), 0)
      expectEqual(rig.inserted.count, 0)
    }
    await Harness.test("hidden while the text is made: only the next keyboard inserts it") {
      let rig = Rig(), keyboard = rig.recording(2)
      rig.transcriber.isHeld = true
      keyboard.stop()
      rig.captures[0].say(.stopped)
      while rig.transcriber.seconds.isEmpty { try await Task.sleep(nanoseconds: 1_000_000) }
      keyboard.disappear()
      expectEqual(keyboard.phase, .resting)
      rig.transcriber.isHeld = false
      try await Task.sleep(nanoseconds: 50_000_000)
      expectEqual(rig.inserted.count, 0)
      expectEqual(rig.recordings.list().count, 1)
      await rig.settle(rig.keyboard())
      expectEqual(rig.inserted.count, 1)
      expectEqual(rig.hints, [])  // the person had ended it, so nothing is missing
      expectEqual(rig.files(), 0)
    }
    await Harness.test("a cancel while the text is made: it is not inserted, now or later, and the next take is") {
      let rig = Rig(), keyboard = rig.recording(2)
      rig.transcriber.isHeld = true
      keyboard.stop()
      rig.captures[0].say(.stopped)
      while rig.transcriber.seconds.isEmpty { try await Task.sleep(nanoseconds: 1_000_000) }
      keyboard.cancel()
      expectEqual(keyboard.phase, .resting)
      rig.transcriber.isHeld = false
      try await Task.sleep(nanoseconds: 50_000_000)
      await rig.settle(rig.keyboard())
      expectEqual(rig.inserted.count, 0)
      expectEqual(rig.recordings.list().count, 1)
      let next = rig.recording(1)
      next.stop()
      rig.captures.last!.say(.stopped)
      await rig.settle(next)
      expectEqual(rig.inserted.count, 1)
      expectEqual(rig.recordings.list().count, 1)
    }
    await Harness.test("a page that ends while the text is made changes nothing") {
      let rig = Rig(), keyboard = rig.recording(2)
      rig.transcriber.isHeld = true
      keyboard.stop()
      rig.captures[0].say(.stopped)
      rig.captures[0].say(.lost("the page ended"))
      guard case .transcribing = keyboard.phase else { return expect(false, "still at it") }
      rig.transcriber.isHeld = false
      await rig.settle(keyboard)
      expectEqual(rig.inserted.count, 1)
      keyboard.memoryWarning()
      expectEqual(rig.transcriber.log.last, "warning")
    }
  }

  static func cleanedInApp() async {
    @MainActor func stop(_ rig: Rig, _ keyboard: KeyboardDictation) async {
      keyboard.stop()
      rig.captures.last!.say(.stopped)
      await rig.settle(keyboard)
    }
    await Harness.test("with 'Open the app' the raw transcript goes to the app, and the keyboard cleans nothing") {
      let rig = Rig()
      rig.cleansInApp = true
      rig.transcriber.hears = "um hello hallo new line there"
      let keyboard = rig.recording(1, mode: .polished)
      await stop(rig, keyboard)
      expectEqual(rig.given, [DictationOutcome(
        text: TextPass(language: "de", words: ["Hallo"]).apply("um hello hallo new line there"),
        raw: "um hello hallo new line there", notes: [])])
      expectEqual(rig.cleaner.log, [])
      expectEqual(rig.inserted.count, 0)
      expectEqual(rig.outcomes, [])
      expectEqual(rig.hints, [])
      expectEqual(rig.files(), 0)
    }
    await Harness.test("an app that can't be asked: the raw text is inserted, with a hint") {
      let rig = Rig()
      (rig.cleansInApp, rig.takes) = (true, false)
      let keyboard = rig.recording(1, mode: .polished)
      await stop(rig, keyboard)
      expectEqual(rig.inserted.map(\.raw), ["um hello there"])
      expectEqual(rig.hints, [DictationNote.cleanupFailed.message])
      expectEqual(rig.cleaner.log, [])
      expectEqual(rig.files(), 0)
    }
    await Harness.test("the app is not asked for Raw, for silence, or when the keyboard is set to clean up") {
      for how in 0..<3 {
        let rig = Rig()
        rig.cleansInApp = how != 2
        if how == 1 { rig.transcriber.hears = " " }
        let keyboard = rig.recording(1, mode: how == 0 ? .raw : .polished)
        await stop(rig, keyboard)
        expectEqual(rig.given, [])
        expectEqual(rig.inserted.count, how == 1 ? 0 : 1)
      }
    }
    await Harness.test("the app does not come up by itself for what an earlier keyboard left, or after a lost microphone") {
      let rig = Rig()
      rig.cleansInApp = true
      rig.recording(1, mode: .polished).disappear()
      await rig.settle(rig.keyboard())
      expectEqual(rig.inserted.map(\.text), ["Hello there."])
      let keyboard = rig.recording(1, mode: .polished)
      rig.captures.last!.say(.lost("mute"))
      await rig.settle(keyboard)
      expectEqual(rig.inserted.map(\.text), ["Hello there.", "Hello there."])
      expectEqual(rig.given, [])
    }
  }

  static func polished() async {
    /// Until the take is being cleaned up.
    @MainActor func cleaning(_ rig: Rig, _ keyboard: KeyboardDictation) async throws {
      rig.cleaner.isHeld = true
      keyboard.stop()
      rig.captures.last!.say(.stopped)
      let end = Date().addingTimeInterval(20)
      while !rig.cleaner.log.contains(where: { $0.hasPrefix("clean") }), Date() < end {
        try await Task.sleep(nanoseconds: 1_000_000)
      }
      guard case .cleaning = keyboard.phase else { return expect(false, "cleaning up") }
    }
    await Harness.test("Polished is cleaned up before it is inserted, by a model warmed when the take starts") {
      let rig = Rig(), keyboard = rig.keyboard()
      expectEqual(rig.cleaner.log, [])
      keyboard.start(language: "en", mode: .polished)
      expectEqual(rig.cleaner.log, ["warm en"])
      rig.captures[0].open()
      rig.captures[0].hear(seconds: 1)
      rig.transcriber.hears = "um hello hallo new line there"
      try await cleaning(rig, keyboard)
      expectEqual(rig.recordings.list().count, 1)
      rig.cleaner.isHeld = false
      await rig.settle(keyboard)
      expectEqual(rig.cleaner.log.last, "clean en hello Hallo new line there")
      expectEqual(rig.inserted.map(\.text), ["Hello there."])
      expectEqual(rig.inserted.map(\.raw), ["um hello hallo new line there"])
      expectEqual(rig.outcomes, [KeyboardOutcomeNote(dictation: rig.inserted[0].dictation, mode: .polished, notes: [])])
      expectEqual(rig.hints, [])
      expectEqual(rig.files(), 0)
    }
    await Harness.test("Raw asks no cleanup") {
      let rig = Rig(), keyboard = rig.recording(1)
      keyboard.stop()
      rig.captures[0].say(.stopped)
      await rig.settle(keyboard)
      expectEqual(rig.cleaner.log, [])
      expectEqual(rig.outcomes, [])
      expectEqual(rig.inserted.count, 1)
    }
    await Harness.test("a failed cleanup inserts the raw text and says why") {
      let rig = Rig(), keyboard = rig.recording(1, mode: .polished)
      rig.cleaner.makes = nil
      rig.transcriber.hears = "hello there new line bye"
      keyboard.stop()
      rig.captures[0].say(.stopped)
      await rig.settle(keyboard)
      expectEqual(rig.inserted.map(\.text), [TextPass(language: "de").apply("hello there new line bye")])
      expectEqual(rig.hints, [DictationNote.cleanupFailed.message])
      expectEqual(rig.outcomes.map(\.notes), [[.cleanupFailed]])
      expectEqual(rig.files(), 0)
    }
    await Harness.test("a lost microphone and a failed cleanup are both said") {
      let rig = Rig(), keyboard = rig.recording(1, mode: .polished)
      rig.cleaner.makes = nil
      rig.captures[0].say(.lost("mute"))
      await rig.settle(keyboard)
      expectEqual(rig.hints.count, 1)
      expect(rig.hints[0].hasPrefix("The microphone was taken away"))
      expect(rig.hints[0].hasSuffix(DictationNote.cleanupFailed.message))
    }
    await Harness.test("a cancel while it is cleaned up inserts nothing, and the recording stays") {
      let rig = Rig(), keyboard = rig.recording(1, mode: .polished)
      try await cleaning(rig, keyboard)
      keyboard.cancel()
      expectEqual(keyboard.phase, .resting)
      try await Task.sleep(nanoseconds: 50_000_000)
      expect(rig.cleaner.wasCancelled)
      expectEqual(rig.inserted.count, 0)
      expectEqual(rig.recordings.list().map(\.waitsForKeyboard), [nil])
    }
    await Harness.test("hidden while it is cleaned up: the next keyboard does it again") {
      let rig = Rig(), keyboard = rig.recording(1, mode: .polished)
      try await cleaning(rig, keyboard)
      keyboard.disappear()
      expectEqual(keyboard.phase, .resting)
      try await Task.sleep(nanoseconds: 50_000_000)
      expect(rig.cleaner.wasCancelled)
      expectEqual(rig.inserted.count, 0)
      rig.cleaner.isHeld = false
      await rig.settle(rig.keyboard())
      expectEqual(rig.inserted.map(\.text), ["Hello there."])
      expectEqual(rig.files(), 0)
    }
    await Harness.test("the words are on disk before they are cleaned up, and a keyboard that the cleanup ended inserts them") {
      let rig = Rig(), ended = rig.recording(1, mode: .polished)
      rig.transcriber.hears = "um hello there"
      try await cleaning(rig, ended)
      expectEqual(rig.recordings.list().map(\.heard), ["um hello there"])
      expectEqual(rig.recordings.list().map(\.isCleaning), [true])
      // Nothing more of that keyboard: iOS killed it. The next one has no Ribbon 1 either.
      let asked = rig.cleaner.log.count, transcribed = rig.transcriber.seconds.count
      rig.transcriber.canTranscribe = false
      await rig.settle(rig.keyboard())
      expectEqual(rig.inserted.map(\.text), ["um hello there"])  // a German take: "um" is a word
      expectEqual(rig.inserted.map(\.raw), ["um hello there"])
      expectEqual(rig.inserted.map(\.notes), [[.cleanupFailed]])
      expectEqual(rig.cleaner.log.count, asked)
      expectEqual(rig.transcriber.seconds.count, transcribed)
      expectEqual(rig.files(), 0)
      ended.cancel()
    }
    await Harness.test("later than that its words go to Recent") {
      let rig = Rig(), ended = rig.recording(1, mode: .polished)
      try await cleaning(rig, ended)
      rig.clock += 60
      await rig.settle(rig.keyboard())
      expectEqual(rig.inserted.count, 0)
      expectEqual(rig.results.recent(now: rig.clock).map(\.text), ["um hello there"])
      ended.cancel()
    }
    await Harness.test("hidden while it is cleaned up, the words need not be heard again") {
      let rig = Rig(), keyboard = rig.recording(1, mode: .polished)
      try await cleaning(rig, keyboard)
      keyboard.disappear()
      expectEqual(rig.recordings.list().map(\.isCleaning), [nil])
      expectEqual(rig.recordings.list().map(\.heard), ["um hello there"])
      rig.cleaner.isHeld = false
      await rig.settle(rig.keyboard())
      expectEqual(rig.transcriber.seconds.count, 1)
      expectEqual(rig.inserted.map(\.text), ["Hello there."])
    }
    await Harness.test("too late for the field, the cleaned text goes to Recent") {
      let rig = Rig()
      rig.recording(1, mode: .polished).disappear()
      rig.clock += 60
      await rig.settle(rig.keyboard())
      expectEqual(rig.inserted.count, 0)
      expectEqual(rig.results.recent(now: rig.clock).map(\.text), ["Hello there."])
      expectEqual(rig.files(), 0)
    }
  }
}
