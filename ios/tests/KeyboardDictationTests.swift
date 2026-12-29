import Foundation
// sources: Sources/Keyboard/DictationRemote.swift Sources/Keyboard/KeyboardDictation.swift Sources/Keyboard/KeyboardTake.swift

@main
@MainActor
struct KeyboardDictationTests {
  static func main() async {
    await choosing()
    await recording()
    await endings()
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

  final class Rig {
    let recordings = KeptRecordings(
      directory: FileManager.default.temporaryDirectory.appendingPathComponent("KeyboardDictation-\(UUID().uuidString)"))
    var captures: [FakeCapture] = []
    var clock = Date(timeIntervalSince1970: 1_800_000_000)
    var hints: [String] = []
    var levels: [Float] = []
    var handedOver = 0

    deinit { try? FileManager.default.removeItem(at: recordings.directory) }

    @MainActor func keyboard() -> KeyboardDictation {
      let keyboard = KeyboardDictation(recordings: recordings)
      keyboard.now = { [unowned self] in clock }
      keyboard.onHint = { [unowned self] in hints.append($0) }
      keyboard.onLevels = { [unowned self] in levels += $0 }
      keyboard.onCannotRecord = { [unowned self] in handedOver += 1 }
      keyboard.makeCapture = { [unowned self] in
        captures.append(FakeCapture())
        return captures.last!
      }
      keyboard.appear()
      keyboard.prepare()
      return keyboard
    }

    /// A keyboard that has recorded this much.
    @MainActor func recording(_ seconds: Double) -> KeyboardDictation {
      let keyboard = keyboard()
      keyboard.start(language: "de", mode: .raw)
      captures.last!.open()
      captures.last!.hear(seconds: seconds)
      return keyboard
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
        iOS: 26, hasFullAccess: true, isMicrophoneAllowed: true, freeMemory: 160 * 1_048_576)
      func with(_ change: (inout KeyboardDictation.Conditions) -> Void) -> Bool {
        var conditions = good
        change(&conditions)
        return conditions.canRecord
      }
      expect(with { _ in })
      expect(with { $0.freeMemory = 0 }, "iOS does not say how much memory is free")
      expect(!with { $0.iOS = 18 })
      expect(!with { $0.iOS = 25 })
      expect(!with { $0.hasFullAccess = false })
      expect(!with { $0.isMicrophoneAllowed = false })
      expect(!with { $0.freeMemory = 31 * 1_048_576 })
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
      rig.captures[0].say(.stopped)
      expectEqual(keyboard.phase, .resting)
      guard let (whole, _) = try rig.kept() else { return expect(false, "the recording") }
      expectEqual(whole.dictation, id)
      expectEqual(whole.language, "de")
      expectEqual(whole.mode, .polished)
      expectEqual(whole.seconds, 1.564)
      expect(whole.waitsForKeyboard == nil)
      expectEqual(rig.hints.count, 1)

      keyboard.start(language: "de", mode: .raw)
      expectEqual(rig.captures.count, 1)  // the page is used again
      expectEqual(rig.captures[0].log, ["start", "stop", "start"])
    }
    await Harness.test("a stop the page does not answer") {
      let rig = Rig(), keyboard = rig.recording(1)
      keyboard.stop()
      rig.clock += 1.5
      keyboard.tick()
      expectEqual(keyboard.phase, .resting)
      expectEqual(rig.recordings.list().count, 1)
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
    await Harness.test("a hide ends the take, and the next keyboard says so once") {
      let rig = Rig(), keyboard = rig.recording(1.2), page = rig.captures[0]
      let say = page.onEvent
      keyboard.disappear()
      expectEqual(keyboard.phase, .resting)
      expectEqual(page.log.last, "close")
      say?(.samples(Data(count: 32_000)))  // sound after the return
      expectEqual(try rig.kept()?.1.duration, 1.2)
      expectEqual(rig.hints, [])
      _ = rig.keyboard()
      expectEqual(rig.hints.count, 1)
      _ = rig.keyboard()
      expectEqual(rig.hints.count, 1)
      expectEqual(rig.recordings.list().count, 1)
    }
    await Harness.test("a keyboard iOS ended in the middle") {
      let rig = Rig()
      _ = rig.recording(3)
      rig.clock += 60
      _ = rig.keyboard()
      expectEqual(rig.hints.count, 1)
      expectEqual(try rig.kept()?.0.seconds, 3)
    }
    await Harness.test("after a day it is only in Recent") {
      let rig = Rig()
      rig.recording(3).disappear()
      rig.clock += 25 * 60 * 60
      _ = rig.keyboard()
      expectEqual(rig.hints, [])
      expectEqual(rig.recordings.list().count, 1)
    }
    await Harness.test("a lost microphone ends the take and keeps it") {
      for how in 0..<2 {
        let rig = Rig(), keyboard = rig.recording(1)
        if how == 0 {
          rig.captures[0].say(.lost("mute"))
        } else {
          rig.clock += 2.5
          keyboard.tick()
        }
        expectEqual(keyboard.phase, .resting)
        expectEqual(rig.hints.count, 1)
        expectEqual(try rig.kept()?.1.duration, 1)
        expect(try rig.kept()?.0.waitsForKeyboard == nil)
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
}
