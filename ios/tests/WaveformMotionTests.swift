import Foundation
// sources: Sources/Keyboard/WaveformMotion.swift

@main
struct WaveformMotionTests {
  // As many as on an iPhone 15 Pro.
  static let columns = 54
  static let rows = 9
  static let frame = 1.0 / 60
  /// The most that one dot may change from one frame to the next, and differ from the one beside or above it.
  static let mostChange = 0.18
  static let mostBeside = 0.4
  static let mostAbove = 0.7

  static func main() async {
    await Harness.test("in a whole dictation no dot flickers, and none stands out from those around it") {
      var film = Film()
      film.run(0.2)
      film.motion.show(.listening, animated: true)
      film.talk(8)
      film.motion.show(.processing, animated: true)
      film.run(2)
      film.motion.show(.resting, animated: true)
      film.run(1)
      film.expectSmooth()
    }
    await Harness.test("a change in the middle of another goes on from what is on screen") {
      var film = Film()
      for mode in [.listening, .processing, .listening, .resting, .listening, .resting] as [WaveformMotion.Mode] {
        film.motion.show(mode, animated: true)
        film.talk(0.2)
      }
      film.expectSmooth()
    }
    await Harness.test("at rest there is one dim row in the middle of a barely visible grid") {
      var film = Film()
      film.run(0.1)
      for row in 0..<rows {
        let brightest = film.row(row).max() ?? 0
        if row == rows / 2 {
          expect(brightest > 0.3 && brightest < 0.5, "the middle row: \(brightest)")
        } else {
          expect(brightest > 0.02 && brightest < 0.1, "row \(row): \(brightest)")
        }
      }
    }
    await Harness.test("two curves part and cross while listening, and fade out at both ends") {
      var film = Film()
      film.motion.show(.listening, animated: true)
      film.talk(3)
      var parted = 0, crossed = 0
      for _ in 0..<40 {
        film.talk(0.1)
        for column in 10..<columns - 10 {
          let lit = (0..<rows).filter { film.last[$0 * columns + column] > 0.6 }
          guard let top = lit.first, let bottom = lit.last else { continue }
          if bottom - top >= 3, lit.count < bottom - top + 1 { parted += 1 }
          if bottom - top <= 1 { crossed += 1 }
        }
        for row in 0..<rows { expect(max(film.row(row)[0], film.row(row)[columns - 1]) < 0.05, "the ends are dark") }
      }
      expect(parted > 200 && crossed > 100, "parted \(parted), crossed \(crossed)")
    }
    await Harness.test("loudness swells the curves, quickly up and slowly down") {
      var film = Film()
      film.motion.show(.listening, animated: true)
      film.say(0, 1)
      let quiet = film.motion.loudness
      film.say(0.9, 0.4)
      let loud = film.motion.loudness
      film.say(0, 0.4)
      let after = film.motion.loudness
      expect(quiet < 0.01 && loud > 0.7, "from \(quiet) to \(loud)")
      expect(after > 0.4 * loud && after < loud, "then \(after)")
      film.expectSmooth()
    }
    await Harness.test("the curves reach further when it is loud, and stay low while processing") {
      func reach(_ level: Float, then mode: WaveformMotion.Mode? = nil) -> Double {
        var film = Film()
        film.motion.show(.listening, animated: true)
        film.say(level, 1)
        if let mode {
          film.motion.show(mode, animated: true)
          film.run(1)
        }
        var sum = 0.0
        for _ in 0..<50 {
          if mode == nil { film.say(level, 0.1) } else { film.run(0.1) }
          sum += film.row(1).reduce(0, +) + film.row(rows - 2).reduce(0, +)
        }
        return sum
      }
      let quiet = reach(0), loud = reach(0.9), processing = reach(0.9, then: .processing)
      expect(loud > 2 * quiet, "\(quiet) and \(loud)")
      expect(processing < 0.5 * loud, "\(processing) and \(loud)")
    }
    await Harness.test("nothing runs at rest") {
      var film = Film()
      expect(!film.motion.isMoving)
      film.motion.show(.listening, animated: true)
      expect(film.motion.isMoving)
      film.talk(1)
      expect(film.motion.isMoving, "the curves drift")
      film.motion.show(.processing, animated: true)
      film.run(5)
      expect(film.motion.isMoving, "the wave goes on")
      film.motion.show(.resting, animated: true)
      expect(film.motion.isMoving)
      film.run(WaveformMotion.changeSeconds + 0.1)
      expect(!film.motion.isMoving)
      let still = film.last
      film.run(1)
      expectEqual(film.last, still)
    }
    await Harness.test("levels count only while listening: before it the row stays dim") {
      var film = Film()
      film.run(0.1)
      let still = film.last
      film.talk(1)
      expect(!film.motion.isMoving)
      expectEqual(film.last, still)
      expectEqual(film.motion.listeningAmount, 0)
    }
    await Harness.test("when the levels stop coming the curves calm down") {
      var film = Film()
      film.motion.show(.listening, animated: true)
      film.talk(1)
      expect(film.motion.loudness > 0.3)
      film.run(4)
      expect(film.motion.loudness < 0.01)
      film.expectSmooth()
    }
    await Harness.test("a stall makes no leap") {
      var film = Film()
      film.motion.show(.listening, animated: true)
      film.talk(1)
      film.step(5)
      expect(film.largestChange < 0.4, "largest change \(film.largestChange)")
    }
    await Harness.test("a new dictation does not show the loudness of the one before") {
      var film = Film()
      film.motion.show(.listening, animated: true)
      film.talk(1)
      film.motion.show(.resting, animated: true)
      film.run(1)
      film.motion.show(.listening, animated: true)
      film.run(0.1)
      expectEqual(film.motion.loudness, 0)
    }
    await Harness.test("with Reduce Motion nothing travels: the same picture only gets brighter and darker") {
      var film = Film()
      film.motion.isMotionReduced = true
      for mode in [.listening, .processing] as [WaveformMotion.Mode] {
        film.motion.show(mode, animated: true)
        film.talk(1)
        let order = film.brightestInEachColumn
        for _ in 0..<20 {
          film.talk(0.1)
          expectEqual(film.brightestInEachColumn, order)
        }
      }
      film.motion.show(.listening, animated: true)
      film.talk(1)
      film.run(6)
      expect(!film.motion.isMoving, "in silence nothing runs")
      film.motion.show(.resting, animated: true)
      film.run(1)
      film.expectSmooth()
      expect(!film.motion.isMoving)
    }
    Harness.finish("WaveformMotionTests")
  }

  /// Runs the motion frame by frame, and keeps the largest differences it saw.
  struct Film {
    var motion = WaveformMotion()
    var last: [Double] = []
    var largestChange = 0.0
    var largestBeside = 0.0
    var largestAbove = 0.0
    private var levels: [Float] = []
    private var random = 7

    func row(_ row: Int) -> [Double] { Array(last[row * columns..<(row + 1) * columns]) }

    var brightestInEachColumn: [Int] {
      (0..<columns).map { column in (0..<rows).max { last[$0 * columns + column] < last[$1 * columns + column] } ?? 0 }
    }

    func expectSmooth(line: Int = #line) {
      expect(largestChange < mostChange, "a dot to change less in a frame than \(largestChange)", line: line)
      expect(largestBeside < mostBeside, "dots side by side to differ less than \(largestBeside)", line: line)
      expect(largestAbove < mostAbove, "dots above each other to differ less than \(largestAbove)", line: line)
    }

    mutating func step(_ seconds: Double) {
      motion.advance(by: seconds)
      let dots = motion.dots(columns: columns, rows: rows)
      for (a, b) in zip(last, dots) { largestChange = max(largestChange, abs(a - b)) }
      for i in dots.indices {
        if i % columns > 0 { largestBeside = max(largestBeside, abs(dots[i] - dots[i - 1])) }
        if i >= columns { largestAbove = max(largestAbove, abs(dots[i] - dots[i - columns])) }
      }
      last = dots
    }

    mutating func run(_ seconds: Double) {
      for _ in 0..<Int((seconds / frame).rounded()) { step(frame) }
    }

    /// Loud and quiet speech, as the app sends it: 2 new levels each 0.1 s, with the ones before. Syllables come and
    /// go about four times a second, with a pause now and then.
    mutating func talk(_ seconds: Double) {
      for _ in 0..<Int((seconds * 10).rounded()) {
        for _ in 0..<2 {
          random = (random * 1_103 + 12_345) % 65_536
          let isPause = levels.count % 24 > 20
          levels.append(isPause ? 0.05 : 0.2 + 0.7 * Float(random) / 65_536)
        }
        motion.hear(Array(levels.suffix(32)))
        run(0.1)
      }
    }

    /// One loudness all the time.
    mutating func say(_ level: Float, _ seconds: Double) {
      for _ in 0..<Int((seconds * 10).rounded()) {
        motion.hear([level, level])
        run(0.1)
      }
    }
  }
}
