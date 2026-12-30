// How the app keeps running for the keyboard's next cleanup.
// sources: Sources/App/Session/StayReady.swift
import Foundation

@MainActor
final class Sound: Silence {
  var isAllowed = true, isPlaying = false, isRefused = false
  var plays = 0
  var onLost: (() -> Void)?
  var onBack: (() -> Void)?
  func play() -> Bool {
    plays += 1
    isPlaying = !isRefused
    return isPlaying
  }
  func stop() { isPlaying = false }
  func interrupt() { isPlaying = false; onLost?() }
}

@MainActor
final class Rig {
  let suite = "StayReadyTests-\(UUID().uuidString)"
  let defaults: UserDefaults
  let sound = Sound()
  var duration: TimeInterval = 900
  var awake = 0
  var clock = Date(timeIntervalSince1970: 1_800_000_000)
  private(set) var ready: StayReady!

  init() {
    defaults = UserDefaults(suiteName: suite)!
    ReadyUntil.set(clock + 60, in: defaults)  // an app that was killed
    ready = StayReady(
      sound: sound, defaults: defaults, duration: { [unowned self] in duration },
      stayAwake: { [unowned self] in awake += 1; return { [weak self] in self?.awake -= 1 } })
  }
  deinit { UserDefaults.standard.removePersistentDomain(forName: suite) }

  func use() { ready.use(at: clock) }
  func pass(_ seconds: TimeInterval) { clock += seconds; ready.tick(now: clock) }
  var isTold: Bool { ReadyUntil.isReady(in: defaults, now: clock) }
}

@main
@MainActor
struct StayReadyTests {
  static func main() async {
    await Harness.test("it plays until the time has passed since the last use") {
      let rig = Rig()
      expect(!rig.isTold, "what a killed app left is cleared")
      rig.pass(1)
      expectEqual(rig.sound.plays, 0)
      rig.use()
      expect(rig.sound.isPlaying && rig.isTold)
      rig.pass(800)
      rig.use()
      rig.pass(899)
      expect(rig.ready.isOn && rig.isTold)
      expectEqual(rig.sound.plays, 1)
      rig.pass(1)
      expect(!rig.ready.isOn && !rig.sound.isPlaying && !rig.isTold)
    }

    await Harness.test("a changed setting counts at once") {
      let rig = Rig()
      rig.use()
      rig.duration = 3600
      rig.pass(1000)
      expect(rig.ready.isOn && rig.isTold)
      rig.duration = 0
      rig.pass(1)
      expect(!rig.ready.isOn && !rig.isTold)
      rig.use()
      expect(!rig.ready.isOn && !rig.sound.isPlaying)
    }

    await Harness.test("after an interruption it plays again, and not during it") {
      let rig = Rig()
      rig.use()
      rig.sound.interrupt()
      expectEqual(rig.awake, 1)
      rig.pass(1)
      expectEqual(rig.sound.plays, 1)
      expect(rig.isTold, "the keyboard's own recording is an interruption")
      rig.sound.onBack?()
      expect(rig.sound.isPlaying)
      expectEqual(rig.awake, 0)
      // The keyboard hands over before iOS says that the interruption is over.
      rig.sound.interrupt()
      rig.use()
      expect(rig.sound.isPlaying)
      expectEqual(rig.awake, 0)
    }

    await Harness.test("the time also passes during an interruption") {
      let rig = Rig()
      rig.use()
      rig.sound.interrupt()
      rig.pass(900)
      expect(!rig.ready.isOn)
      expectEqual(rig.awake, 0)
      rig.sound.onBack?()
      expect(!rig.sound.isPlaying)
    }

    await Harness.test("a refused sound is tried again, and the keyboard is told only once it plays") {
      let rig = Rig()
      rig.sound.isRefused = true
      rig.use()
      expect(!rig.isTold)
      rig.sound.isRefused = false
      rig.pass(1)
      expect(rig.sound.isPlaying && rig.isTold)
    }

    await Harness.test("a meeting that takes the audio ends it") {
      let rig = Rig()
      rig.use()
      rig.sound.isAllowed = false
      rig.pass(1)
      expect(!rig.ready.isOn && !rig.isTold)
      rig.use()
      expect(!rig.ready.isOn)
    }

    await Harness.test("a clock that was set back does not make the app ready for days") {
      let rig = Rig()
      ReadyUntil.set(rig.clock + 9 * 3600, in: rig.defaults)
      expect(!rig.isTold)
    }

    Harness.finish("StayReadyTests")
  }
}
