import Foundation

/// How the waveform moves: it is told what the keyboard does and how loud it is, and says how bright each dot of a
/// fixed grid is at any moment. Two curves drift through the grid and light the dots near them; at rest both lie flat
/// on the middle row. Loudness only swells the curves, and never shows as it comes in. All that is seen comes from
/// values that only glide, so a change at any moment goes on from what is on screen. It holds no UIKit, so
/// ios/tests/WaveformMotionTests.swift runs it on Linux.
struct WaveformMotion {
  enum Mode {
    /// One dim row: nothing is recorded, or no sound has come in yet.
    case resting
    case listening
    case processing
  }

  static let changeSeconds = 0.5
  /// After a stall the motion goes on from where it was.
  private static let longestStep = 0.05
  /// The app sends levels every 0.1 s. After this long without any it counts as quiet.
  private static let quietAfter = 0.4
  private static let riseSeconds = 0.08
  private static let fallSeconds = 0.6
  private static let smoothSeconds = 0.12
  private static let breathSeconds = 2.4

  // Brightness, 0 to 1.
  private static let gridInk = 0.05
  private static let restingInk = 0.42
  private static let listeningInk = 1.0
  /// Paler than while listening: the microphone is off by then.
  private static let processingInk = 0.6

  // How far the curves swing: 1 is from the middle row to the outermost.
  private static let quietSwing = 0.3
  private static let loudSwing = 1.0
  private static let processingSwing = 0.42

  private(set) var mode = Mode.resting
  /// Reduce Motion: nothing travels. Curves that stand still fade in and out.
  var isMotionReduced = false

  private var listeningPart = 0.0
  private var processingPart = 0.0
  /// The last loudness that came in, and how long ago. Only `loudness` shows.
  private var heard = 0.0
  private var sinceHeard = 0.0
  private var held = 0.0
  private(set) var loudness = 0.0
  /// How far the curves have drifted, in seconds of listening.
  private var drift = 0.0
  private var breathTime = 0.0

  /// How far the waveform looks like each, 0 to 1.
  var listeningAmount: Double { Self.eased(listeningPart) }
  var processingAmount: Double { Self.eased(processingPart) }

  // MARK: - What happens

  mutating func show(_ mode: Mode, animated: Bool) {
    if mode != self.mode {
      self.mode = mode
      heard = 0
      sinceHeard = 0
    }
    guard !animated else { return }
    listeningPart = mode == .listening ? 1 : 0
    processingPart = mode == .processing ? 1 : 0
    held = 0
    loudness = 0
  }

  /// The latest levels, oldest first; the last two are new. They count only while listening.
  mutating func hear(_ levels: [Float]) {
    guard mode == .listening, !levels.isEmpty else { return }
    let new = levels.suffix(2).map { Double(min(1, max(0, $0))) }
    heard = new.reduce(0, +) / Double(new.count)
    sinceHeard = 0
  }

  mutating func advance(by seconds: Double) {
    let step = min(Self.longestStep, max(0, seconds))
    listeningPart = Self.glide(listeningPart, to: mode == .listening ? 1 : 0, by: step / Self.changeSeconds)
    processingPart = Self.glide(processingPart, to: mode == .processing ? 1 : 0, by: step / Self.changeSeconds)
    // Up quickly and down slowly, and then smoothed, so that it has no corners either.
    sinceHeard += step
    if sinceHeard > Self.quietAfter { heard = 0 }
    held += (heard - held) * (1 - exp(-step / (heard > held ? Self.riseSeconds : Self.fallSeconds)))
    loudness += (held - loudness) * (1 - exp(-step / Self.smoothSeconds))
    drift += step * (1 - 0.5 * processingAmount)
    if processingPart > 0 { breathTime += step } else { breathTime = 0 }
    if mode == .resting, !isMoving {
      held = 0
      loudness = 0
    }
  }

  /// Whether the next `advance` changes anything on screen. When not, nothing needs to run.
  var isMoving: Bool {
    switch mode {
    case .resting: return listeningPart > 0 || processingPart > 0
    case .listening:
      return !isMotionReduced || listeningPart < 1 || processingPart > 0
        || max(abs(heard - held), abs(held - loudness)) > 0.002
    case .processing: return true
    }
  }

  // MARK: - What shows

  /// How bright each dot is, 0 to 1, row by row from the top left. `rows` is odd, so that there is a middle one.
  func dots(columns: Int, rows: Int) -> [Double] {
    let listening = listeningAmount, processing = processingAmount
    guard isMotionReduced else {
      let swing = listening * (Self.quietSwing + (Self.loudSwing - Self.quietSwing) * loudness)
        + processing * Self.processingSwing
      let ink = Self.restingInk + (Self.listeningInk - Self.restingInk) * listening
        + (Self.processingInk - Self.restingInk) * processing
      return field(columns, rows, swing: swing, ink: ink, soft: min(1, listening + processing), at: drift)
    }
    // Three pictures that stand still, one fading into the other.
    let breath = 0.5 + 0.5 * cos(2 * .pi * breathTime / Self.breathSeconds)
    let pictures = [
      (part: max(0, 1 - listening - processing),
       field(columns, rows, swing: 0, ink: Self.restingInk, soft: 0, at: 0)),
      (part: listening,
       field(columns, rows, swing: 0.7, ink: 0.4 + (Self.listeningInk - 0.4) * loudness, soft: 1, at: 0)),
      (part: processing,
       field(columns, rows, swing: Self.processingSwing, ink: Self.processingInk * (0.6 + 0.4 * breath), soft: 1, at: 0)),
    ]
    return (0..<max(0, columns * rows)).map { i in pictures.reduce(0) { $0 + $1.part * $1.1[i] } }
  }

  /// `soft` is how far the light of a curve reaches: 0 is its own row alone, 1 the dots around it too.
  private func field(_ columns: Int, _ rows: Int, swing: Double, ink: Double, soft: Double, at time: Double) -> [Double] {
    guard columns > 0, rows > 0 else { return [] }
    let middle = Double(rows - 1) / 2
    let width = 0.5 + 0.22 * soft
    let halo = 0.24 * soft
    var dots = [Double](repeating: 0, count: columns * rows)
    for column in 0..<columns {
      let across = (Double(column) + 0.5) / Double(columns)
      let ends = Self.eased(min(1, min(across, 1 - across) / 0.2))
      let curves = Self.curves(across, at: time)
      // The curves close up towards the ends.
      let reach = swing * middle * (0.35 + 0.65 * ends)
      for row in 0..<rows {
        let y = Double(row) - middle
        func light(_ curve: Double) -> Double {
          let away = y - reach * curve
          return (1 - halo) * exp(-(away * away) / (width * width)) + halo * exp(-(away * away) / 6)
        }
        // Where they cross, the light adds up without a hard edge and never passes 1.
        let lit = 1 - (1 - 0.88 * light(curves.0)) * (1 - 0.88 * light(curves.1))
        dots[row * columns + column] = ends * (Self.gridInk + (ink - Self.gridInk) * lit)
      }
    }
    return dots
  }

  /// Where the two curves are, -1 to 1: the same distance above and below a line that itself sways.
  private static func curves(_ across: Double, at time: Double) -> (Double, Double) {
    let turn = 2 * Double.pi * across
    let sway = 0.25 * sin(0.8 * turn + 0.55 * time + 1)
    let apart = 0.58 * sin(1.35 * turn - 1.1 * time) + 0.17 * sin(2.3 * turn - 0.6 * time + 2)
    return (sway + apart, sway - apart)
  }

  private static func glide(_ value: Double, to end: Double, by step: Double) -> Double {
    value < end ? min(end, value + step) : max(end, value - step)
  }

  private static func eased(_ part: Double) -> Double { part * part * (3 - 2 * part) }
}
