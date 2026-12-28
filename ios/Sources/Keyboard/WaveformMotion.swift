import Foundation

/// How the waveform moves: it is told what the keyboard does and how loud it is, and says how tall and how bright each
/// bar is at any moment. Every bar keeps its place; the loudness runs through them from right to left. All that is seen
/// comes from values that only glide, so a change at any moment goes on from what is on screen. It holds no UIKit, so
/// ios/tests/WaveformMotionTests.swift runs it on Linux.
struct WaveformMotion {
  enum Mode {
    /// Dim dots: nothing is recorded, or no sound has come in yet.
    case resting
    case listening
    case processing
  }

  /// One bar. Height 0 is a dot, 1 the whole view.
  struct Bar: Equatable {
    var height = 0.0
    /// With Reduce Motion, how strongly the bar of this height shows over its dot. Else always 1.
    var opacity = 1.0
  }

  static let changeSeconds = 0.35
  /// The app measures 20 levels a second, and sends 2 at a time (`Microphone`).
  static let levelsPerSecond = 20.0
  /// How many levels wait to be shown, on average, so that the next message comes before they run out.
  private static let waiting = 2.0
  private static let catchUp = 2.0
  /// After a stall the motion goes on from where it was.
  private static let longestStep = 0.05
  private static let patternHeight = 0.3
  private static let patternBars = 13.0
  private static let patternSeconds = 1.8

  private(set) var mode = Mode.resting
  /// Reduce Motion: nothing travels. Bars of a fixed shape fade in and out over the dots.
  var isMotionReduced = false

  private var listeningPart = 0.0
  private var processingPart = 0.0
  /// The loudness so far, oldest first. `head` is how far it has been shown, in levels.
  private var history: [Double] = []
  private var head = 0.0
  private var latest: [Float] = []
  private var loudness = 0.0
  private var patternTime = 0.0

  /// How far the waveform has the colours of each, 0 to 1.
  var listeningAmount: Double { Self.eased(listeningPart) }
  var processingAmount: Double { Self.eased(processingPart) }

  // MARK: - What happens

  mutating func show(_ mode: Mode, animated: Bool) {
    if mode != self.mode {
      self.mode = mode
      latest = []
    }
    guard !animated else { return }
    listeningPart = mode == .listening ? 1 : 0
    processingPart = mode == .processing ? 1 : 0
    if mode != .listening { forgetLevels() }
  }

  /// The latest levels, oldest first: some of them came before too. They count only while listening.
  mutating func hear(_ levels: [Float]) {
    guard mode == .listening else { return }
    let new = levels.suffix(Self.countOfNew(in: levels, after: latest))
    latest = levels
    history += new.map { Double(min(1, max(0, $0))) }
  }

  mutating func advance(by seconds: Double) {
    let step = min(Self.longestStep, max(0, seconds))
    listeningPart = Self.glide(listeningPart, to: mode == .listening ? 1 : 0, by: step / Self.changeSeconds)
    processingPart = Self.glide(processingPart, to: mode == .processing ? 1 : 0, by: step / Self.changeSeconds)
    // Steady, not faster just after each message; a longer row waiting is caught up with.
    let rest = Double(history.count) - head
    let speed = Self.levelsPerSecond + Self.catchUp * (rest - Self.waiting)
    head += min(rest, max(0, speed) * step)
    loudness += (level(at: head - 1) - loudness) * (1 - exp(-step / 0.1))
    if processingPart > 0 { patternTime += step } else { patternTime = 0 }
    if listeningPart == 0, mode != .listening { forgetLevels() }
  }

  /// Whether the next `advance` changes anything on screen. When not, nothing needs to run.
  var isMoving: Bool {
    switch mode {
    case .resting: return listeningPart > 0 || processingPart > 0
    case .listening:
      return listeningPart < 1 || processingPart > 0 || head < Double(history.count)
        || (isMotionReduced && abs(level(at: head - 1) - loudness) > 0.005)
    case .processing: return true
    }
  }

  // MARK: - What shows

  func bars(_ count: Int) -> [Bar] {
    (0..<max(0, count)).map { i in
      if isMotionReduced {
        // Together they never pass 1: while one fades in, the other fades out.
        let breath = 0.5 - 0.5 * cos(2 * .pi * patternTime / Self.patternSeconds)
        let opacity = listeningAmount * loudness + processingAmount * 0.6 * breath
        return Bar(height: Self.stillShape(i, of: count), opacity: min(1, opacity))
      }
      let fromRight = Double(count - 1 - i)
      let heard = level(at: head - 1 - fromRight)
      return Bar(height: min(1, listeningAmount * heard + processingAmount * pattern(fromRight)))
    }
  }

  /// A low swell that runs the way the loudness did.
  private func pattern(_ fromRight: Double) -> Double {
    let turn = patternTime / Self.patternSeconds - fromRight / Self.patternBars
    let swell = 0.5 - 0.5 * cos(2 * .pi * turn)
    return Self.patternHeight * swell * swell
  }

  private static func stillShape(_ i: Int, of count: Int) -> Double {
    let across = (Double(i) + 0.5) / Double(count)
    return sin(.pi * across) * (0.45 + 0.3 * abs(sin(Double(i) * 1.9)))
  }

  /// Between two levels it is on the line from one to the other.
  private func level(at place: Double) -> Double {
    let before = Int(place.rounded(.down))
    let part = place - Double(before)
    func at(_ i: Int) -> Double { history.indices.contains(i) ? history[i] : 0 }
    return at(before) * (1 - part) + at(before + 1) * part
  }

  private mutating func forgetLevels() {
    history = []
    head = 0
    loudness = 0
  }

  /// The app sends its last 32 levels each time, so what is new is what moved the rest along.
  private static func countOfNew(in levels: [Float], after old: [Float]) -> Int {
    for new in 0..<levels.count where old.suffix(levels.count - new).elementsEqual(levels.prefix(levels.count - new)) {
      return new
    }
    return levels.count
  }

  private static func glide(_ value: Double, to end: Double, by step: Double) -> Double {
    value < end ? min(end, value + step) : max(end, value - step)
  }

  private static func eased(_ part: Double) -> Double { part * part * (3 - 2 * part) }
}
