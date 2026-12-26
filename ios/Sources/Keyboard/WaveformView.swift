import UIKit

/// The loudness of the recording as bars, newest at the right; a row of dots when nothing is recorded.
final class WaveformView: UIView {
  private static let barWidth: CGFloat = 3
  private static let gap: CGFloat = 3

  var levels: [Float] = [] { didSet { setNeedsDisplay() } }
  var color = UIColor.white { didSet { setNeedsDisplay() } }

  override init(frame: CGRect) {
    super.init(frame: frame)
    isOpaque = false
    contentMode = .redraw
    isAccessibilityElement = false
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("not made from a storyboard") }

  override func draw(_ rect: CGRect) {
    let step = Self.barWidth + Self.gap
    let count = Int((bounds.width + Self.gap) / step)
    guard count > 0 else { return }
    color.setFill()
    let shown = levels.suffix(count)
    for i in 0..<count {
      let fromRight = count - 1 - i
      let level = fromRight < shown.count ? CGFloat(shown[shown.endIndex - 1 - fromRight]) : 0
      let height = max(Self.barWidth, min(1, max(0, level)) * bounds.height)
      let bar = CGRect(x: CGFloat(i) * step, y: (bounds.height - height) / 2, width: Self.barWidth, height: height)
      UIBezierPath(roundedRect: bar, cornerRadius: Self.barWidth / 2).fill()
    }
  }
}
