import Foundation
// sources: Sources/Keyboard/HeardLoudness.swift

@main
struct HeardLoudnessTests {
  static func main() async {
    await Harness.test("nothing heard is silence") {
      expectEqual(HeardLoudness().loudness(at: 5), HeardLoudness.silence)
    }
    await Harness.test("the levels come one after the other, and the last one stays") {
      var heard = HeardLoudness()
      heard.hear([-40, -25, -30], at: 1)
      expectEqual(heard.loudness(at: 1), -40)
      expectEqual(heard.loudness(at: 1.04), -40)
      expectEqual(heard.loudness(at: 1.06), -25)
      expectEqual(heard.loudness(at: 1.12), -30)
      expectEqual(heard.loudness(at: 1.2), -30)
    }
    await Harness.test("a single level counts at once") {
      var heard = HeardLoudness()
      heard.hear([-30], at: 1)
      expectEqual(heard.loudness(at: 1), -30)
      expectEqual(heard.loudness(at: 1.06), -30)
    }
    await Harness.test("a new message counts at once, also before the one before it was all given out") {
      var heard = HeardLoudness()
      heard.hear([-40, -30], at: 1)
      heard.hear([-20, -15], at: 1.03)
      expectEqual(heard.loudness(at: 1.03), -20)
    }
    await Harness.test("when no more come it is quiet, and it is never quieter than silence") {
      var heard = HeardLoudness()
      heard.hear([-20, -20], at: 1)
      expectEqual(heard.loudness(at: 1.5), HeardLoudness.silence)
      heard.hear([-100, -100], at: 2)
      expectEqual(heard.loudness(at: 2), HeardLoudness.silence)
    }
    Harness.finish("HeardLoudnessTests")
  }
}
