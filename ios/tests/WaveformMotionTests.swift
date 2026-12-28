import Foundation
// sources: Sources/Keyboard/WaveformMotion.swift

@main
struct WaveformMotionTests {
  static let count = 27
  static let frame = 1.0 / 60

  static func main() async {
    await Harness.test("a whole dictation, with a level message every 0.1 s, never jumps") {
      var film = Film()
      film.run(0.2)
      film.motion.show(.listening, animated: true)
      film.talk(3)
      expect(film.tallest > 0.5, "the bars grow with the sound")
      film.motion.show(.processing, animated: true)
      film.run(2)
      expect(film.tallest > 0.1 && film.tallest < 0.4, "a low swell")
      film.motion.show(.resting, animated: true)
      film.run(1)
      expectEqual(film.last, Array(repeating: .init(), count: count))
      expect(film.largestStep < 0.2, "largest step \(film.largestStep)")
    }
    await Harness.test("a change in the middle of another goes on from what is on screen") {
      var film = Film()
      for mode in [.listening, .processing, .listening, .resting, .listening, .resting] as [WaveformMotion.Mode] {
        film.motion.show(mode, animated: true)
        film.talk(0.2)
      }
      expect(film.largestStep < 0.2, "largest step \(film.largestStep)")
    }
    await Harness.test("nothing runs at rest, nor when the levels stop coming") {
      var film = Film()
      expect(!film.motion.isMoving)
      film.motion.show(.listening, animated: true)
      expect(film.motion.isMoving)
      film.talk(1)
      film.run(1)
      expect(!film.motion.isMoving, "all levels are shown")
      film.motion.show(.processing, animated: true)
      film.run(5)
      expect(film.motion.isMoving, "the pattern goes on")
      film.motion.show(.resting, animated: true)
      expect(film.motion.isMoving)
      film.run(WaveformMotion.changeSeconds + 0.1)
      expect(!film.motion.isMoving)
    }
    await Harness.test("levels count only while listening: before it the dots stay dim dots") {
      var film = Film()
      film.talk(1)
      expect(!film.motion.isMoving)
      expectEqual(film.last, Array(repeating: .init(), count: count))
      expectEqual(film.motion.listeningAmount, 0)
    }
    await Harness.test("the loudness runs from right to left at an even speed") {
      var motion = WaveformMotion()
      motion.show(.listening, animated: false)
      var levels: [Float] = [0, 0, 1, 0]
      var peaks: [(Double, Int)] = []
      for i in 0..<90 {
        if i % 6 == 0 {
          motion.hear(levels)
          levels = Array((levels + [Float(i + 1) / 10_000, Float(i + 2) / 10_000]).suffix(32))
        }
        motion.advance(by: frame)
        let bars = motion.bars(count)
        if let top = bars.indices.max(by: { bars[$0].height < bars[$1].height }), bars[top].height > 0.4 {
          peaks.append((Double(i) * frame, top))
        }
      }
      expect(zip(peaks, peaks.dropFirst()).allSatisfy { $0.1 >= $1.1 }, "never back")
      let first = peaks[10], last = peaks[peaks.count - 1]
      let speed = Double(first.1 - last.1) / (last.0 - first.0)
      expect(speed > 16 && speed < 24, "\(speed) bars a second")
    }
    await Harness.test("a stall makes no leap") {
      var film = Film()
      film.motion.show(.listening, animated: true)
      film.talk(1)
      film.step(5)
      expect(film.largestStep < 0.6, "largest step \(film.largestStep)")
    }
    await Harness.test("a new dictation does not show the loudness of the one before") {
      var film = Film()
      film.motion.show(.listening, animated: true)
      film.talk(1)
      film.motion.show(.resting, animated: true)
      film.run(1)
      film.motion.show(.listening, animated: true)
      film.run(1)
      expectEqual(film.last, Array(repeating: .init(), count: count))
    }
    await Harness.test("with Reduce Motion no bar changes its height, and they only fade") {
      var film = Film()
      film.motion.isMotionReduced = true
      let shape = film.motion.bars(count).map(\.height)
      var brightest = 0.0
      for mode in [.listening, .processing, .resting] as [WaveformMotion.Mode] {
        film.motion.show(mode, animated: true)
        for _ in 0..<20 {
          film.talk(0.1)
          expectEqual(film.last.map(\.height), shape)
          expectEqual(Set(film.last.map(\.opacity)).count, 1)
          brightest = max(brightest, film.last[0].opacity)
        }
      }
      expect(brightest > 0.3)
      expectEqual(film.last[0].opacity, 0)
      expect(film.largestStep < 0.15, "largest step \(film.largestStep)")
    }
    Harness.finish("WaveformMotionTests")
  }

  /// Runs the motion frame by frame, and keeps the largest change of one bar from one frame to the next.
  struct Film {
    var motion = WaveformMotion()
    var last: [WaveformMotion.Bar] = []
    var largestStep = 0.0
    private var levels: [Float] = []
    private var random = 7

    var tallest: Double { last.map(\.height).max() ?? 0 }

    mutating func step(_ seconds: Double) {
      motion.advance(by: seconds)
      let bars = motion.bars(count)
      for (a, b) in zip(last, bars) {
        largestStep = max(largestStep, abs(a.height - b.height), abs(a.opacity - b.opacity))
      }
      last = bars
    }

    mutating func run(_ seconds: Double) {
      for _ in 0..<Int((seconds / frame).rounded()) { step(frame) }
    }

    /// Loud and quiet speech, as the app sends it: 2 new levels each 0.1 s, with the ones before.
    mutating func talk(_ seconds: Double) {
      for _ in 0..<Int((seconds * 10).rounded()) {
        for _ in 0..<2 {
          random = (random * 1_103 + 12_345) % 65_536
          levels.append(0.3 + 0.5 * Float(random) / 65_536)
        }
        levels = Array(levels.suffix(32))
        motion.hear(levels)
        run(0.1)
      }
    }
  }
}
