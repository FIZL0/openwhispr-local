// Its first cases follow Hex (https://github.com/anomalyco/hex), ios/HEXMobileTests/KeyboardParakeetKillGuardTests.swift,
// commit 0b1583898fa540ce56d1028b6f500183b397801b. MIT License, Copyright (c) 2026 Christopher Langton. See NOTICE.
import Foundation
// sources: Sources/Keyboard/RibbonKillGuard.swift

@main
struct RibbonKillGuardTests {
  static func main() async {
    let suite = "RibbonKillGuardTests-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    var clock = Date(timeIntervalSince1970: 1_800_000_000)
    func keyboard(_ work: RibbonKillGuard.Work = .load, build: String = "1") -> RibbonKillGuard {
      let made = RibbonKillGuard(work, defaults: defaults, build: build, now: { clock })
      made.noteLaunch()
      return made
    }
    func fresh() { defaults.removePersistentDomain(forName: suite) }

    await Harness.test("two in a row set it aside for a day") {
      fresh()
      keyboard().begin()
      expect(!keyboard().isSetAside, "once can be chance")
      keyboard().begin()
      expect(keyboard().isSetAside)
      expect(keyboard().isSetAside, "still, in the keyboard after")
      clock += 25 * 60 * 60
      expect(!keyboard().isSetAside)
      keyboard().begin()
      expect(!keyboard().isSetAside, "it gets two tries again")
    }
    await Harness.test("one that worked in between starts the count again") {
      fresh()
      keyboard().begin()
      let second = keyboard()
      second.begin()
      second.end(worked: true)
      keyboard().begin()
      expect(!keyboard().isSetAside)
    }
    await Harness.test("one that failed without ending the keyboard neither counts nor forgets") {
      fresh()
      keyboard().begin()
      let second = keyboard()
      second.begin()
      second.end(worked: false)
      expect(!keyboard().isSetAside)
      keyboard().begin()
      expect(keyboard().isSetAside)
    }
    await Harness.test("a transcription that ends every keyboard counts although each load works") {
      fresh()
      for _ in 0..<2 {
        let load = keyboard(.load)
        load.begin()
        load.end(worked: true)
        keyboard(.transcription).begin()
      }
      expect(keyboard(.transcription).isSetAside)
      expect(!keyboard(.load).isSetAside)
    }
    await Harness.test("cleanups that end the keyboard set only the cleanup aside") {
      fresh()
      for _ in 0..<2 { keyboard(.cleanup).begin() }
      expect(keyboard(.cleanup).isSetAside)
      expect(!keyboard(.load).isSetAside && !keyboard(.transcription).isSetAside)
    }
    await Harness.test("a keyboard that was hidden does not count") {
      fresh()
      for _ in 0..<3 {
        let hidden = keyboard()
        hidden.begin()
        hidden.pause()
      }
      expect(!keyboard().isSetAside)
    }
    await Harness.test("a new build starts afresh") {
      fresh()
      keyboard().begin()
      keyboard().begin()
      expect(keyboard().isSetAside)
      expect(!keyboard(build: "2").isSetAside)
      keyboard(build: "2").begin()
      expect(!keyboard(build: "2").isSetAside)
    }
    await Harness.test("the memory it needs") {
      let mb = KeyboardRibbonBudget.megabyte
      expect(KeyboardRibbonBudget.allowsLoad(footprint: 16 * mb, available: 160 * mb), "the iPhone 15 Pro's keyboard")
      expect(!KeyboardRibbonBudget.allowsLoad(footprint: 16 * mb, available: 100 * mb), "a limit that is too low")
      expect(!KeyboardRibbonBudget.allowsLoad(footprint: 120 * mb, available: 56 * mb), "too full")
      expect(KeyboardRibbonBudget.allowsLoad(footprint: 16 * mb, available: 0), "no limit")
      expect(KeyboardRibbonBudget.allowsTranscription(available: 62 * mb, seconds: 300))
      expect(!KeyboardRibbonBudget.allowsTranscription(available: 60 * mb, seconds: 300))
      expect(KeyboardRibbonBudget.allowsTranscription(available: 26 * mb, seconds: 10))
    }
    Harness.finish("RibbonKillGuardTests")
  }
}
