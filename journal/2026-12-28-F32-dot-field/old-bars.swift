// The bars of F26b, read as dots: runs the new test's film over the old motion. To repeat, from the repo's root:
//   git show 5e0d908:ios/Sources/Keyboard/WaveformMotion.swift >OLD.swift
//   swiftc -parse-as-library OLD.swift journal/2026-12-28-F32-dot-field/old-bars.swift
// It adds the `dots` that the new test asks for, on the grid of the bars (6 pt apart, 9 places high), and measures.
import Foundation

@main
struct OldBars {
  static func main() {
    let columns = 27, rows = 9, height = 32.0, bar = 3.0
    var motion = WaveformMotion(), last: [Double] = [], lastHeights: [Double] = [], levels: [Float] = [], random = 7
    var change = 0.0, beside = 0.0, heightChange = 0.0, heightBeside = 0.0, jumps = 0
    motion.show(.listening, animated: true)
    for frame in 0..<480 {
      if frame % 6 == 0 {
        for _ in 0..<2 {
          random = (random * 1_103 + 12_345) % 65_536
          levels.append(levels.count % 24 > 20 ? 0.05 : 0.2 + 0.7 * Float(random) / 65_536)
        }
        motion.hear(Array(levels.suffix(32)))
      }
      motion.advance(by: 1.0 / 60)
      let ink = 0.3 + 0.6 * motion.listeningAmount
      let heights = motion.bars(columns).map(\.height)
      // How much of each place (3.5 pt high) the bar covers.
      let dots = (0..<rows * columns).map { i -> Double in
        let half = (bar + heights[i % columns] * (height - bar)) / 2
        let middle = abs(Double(i / columns) - 4) * 3.5
        return ink * min(1, max(0, (half - middle + 1.75) / 3.5))
      }
      for (a, b) in zip(last, dots) {
        change = max(change, abs(a - b))
        if abs(a - b) > 0.18 { jumps += 1 }
      }
      for (a, b) in zip(lastHeights, heights) { heightChange = max(heightChange, abs(a - b)) }
      for i in dots.indices where i % columns > 0 { beside = max(beside, abs(dots[i] - dots[i - 1])) }
      for (a, b) in zip(heights, heights.dropFirst()) { heightBeside = max(heightBeside, abs(a - b)) }
      last = dots
      lastHeights = heights
    }
    print(String(format: "dots: change in a frame %.2f (limit 0.18), beside %.2f (limit 0.4), %d changes over the limit in 8 s",
      change, beside, jumps))
    print(String(format: "bars: height change in a frame %.2f (F26b's limit 0.2), beside %.2f (no limit then)",
      heightChange, heightBeside))
  }
}
