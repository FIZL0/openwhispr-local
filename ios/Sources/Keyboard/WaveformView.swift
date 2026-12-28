import UIKit
import os

/// The loudness of the recording as bars, newest at the right; dots when nothing is recorded, and a calm swell while a
/// dictation is processed. `WaveformMotion` says how it moves. The display link runs only while something does.
final class WaveformView: UIView {
  private static let barWidth: CGFloat = 3
  private static let gap: CGFloat = 3
  /// Parts of the text's colour, so not green: that is for the Dictate button alone.
  private static let resting: CGFloat = 0.3
  private static let listening: CGFloat = 0.9
  /// Paler than while listening: the microphone is off by then.
  private static let processing: CGFloat = 0.6
  /// Tells the agents' tests when it moves. A build for people logs nothing.
  private static let log = TestInput.isTestBuild ? Logger(subsystem: "OpenWhisprLocal", category: "waveform") : nil

  private var motion = WaveformMotion()
  private var link: CADisplayLink?
  private var lastFrame: CFTimeInterval?
  private var isShown = true

  override init(frame: CGRect) {
    super.init(frame: frame)
    isOpaque = false
    contentMode = .redraw
    isAccessibilityElement = false
    registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: WaveformView, _) in view.setNeedsDisplay() }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("not made from a storyboard") }

  /// Nil fades it away as it is, for a message in its place.
  func show(_ mode: WaveformMotion.Mode?, animated: Bool) {
    motion.isMotionReduced = UIAccessibility.isReduceMotionEnabled
    if let mode {
      // One that was quite away comes back as it will be.
      let isSeen = (layer.presentation() ?? layer).opacity > 0.01
      motion.show(mode, animated: animated && isSeen)
      setNeedsDisplay()
    }
    let isShown = mode != nil
    if isShown != self.isShown {
      self.isShown = isShown
      Fade.run(animated: animated) {
        self.alpha = isShown ? 1 : 0
      } then: { [weak self] in
        if let self, !self.isShown { self.stop() }
      }
    }
    if isShown { move() }
  }

  func hear(_ levels: [Float]) {
    motion.hear(levels)
    if isShown { move() }
  }

  // MARK: - The display link

  private func move() {
    guard link == nil, window != nil, motion.isMoving else { return }
    let link = CADisplayLink(target: Frames { [weak self] in self?.frame(at: $0) }, selector: #selector(Frames.next))
    link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
    link.add(to: .main, forMode: .common)
    self.link = link
    Self.log?.notice("bars move")
  }

  /// Also when the keyboard goes away: iOS keeps it running behind the scenes.
  func stop() {
    guard let link else { return }
    link.invalidate()
    self.link = nil
    lastFrame = nil
    Self.log?.notice("bars still")
  }

  private func frame(at time: CFTimeInterval) {
    if let lastFrame { motion.advance(by: time - lastFrame) }
    lastFrame = time
    setNeedsDisplay()
    if !motion.isMoving { stop() }
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    if window == nil { stop() } else if isShown { move() }
  }

  // MARK: - Drawing

  override func draw(_ rect: CGRect) {
    let step = Self.barWidth + Self.gap
    let count = Int((bounds.width + Self.gap) / step)
    var ink = Self.resting
    ink += (Self.listening - ink) * CGFloat(motion.listeningAmount)
    ink += (Self.processing - ink) * CGFloat(motion.processingAmount)
    let color = KeyboardColor.text.resolvedColor(with: traitCollection).withAlphaComponent(ink)
    for (i, bar) in motion.bars(count).enumerated() {
      let x = CGFloat(i) * step
      if bar.opacity < 1 { fillBar(x: x, height: Self.barWidth, color) }
      let height = Self.barWidth + CGFloat(bar.height) * (bounds.height - Self.barWidth)
      fillBar(x: x, height: height, color.withAlphaComponent(color.cgColor.alpha * CGFloat(bar.opacity)))
    }
  }

  private func fillBar(x: CGFloat, height: CGFloat, _ color: UIColor) {
    color.setFill()
    let bar = CGRect(x: x, y: (bounds.height - height) / 2, width: Self.barWidth, height: height)
    UIBezierPath(roundedRect: bar, cornerRadius: Self.barWidth / 2).fill()
  }
}

/// A display link keeps its target, so the target is not the view.
private final class Frames: NSObject {
  private let run: (CFTimeInterval) -> Void
  init(_ run: @escaping (CFTimeInterval) -> Void) { self.run = run }
  @objc func next(_ link: CADisplayLink) { run(link.targetTimestamp) }
}
