import UIKit
import os

/// The recording as two soft curves in a grid of small dots that never move; one dim row when nothing is recorded, and
/// a low slow wave while a dictation is processed. `WaveformMotion` says how bright each dot is. The display link runs
/// only while something changes.
final class WaveformView: UIView {
  /// From one dot to the next. A little less where that is not a whole number of pixels, so that all dots look alike.
  private static let pitch: CGFloat = 3.5
  private static let dotSize: CGFloat = 0.8
  private static let glow: Float = 0.3
  /// Tells the agents' tests when it moves, and how evenly. A build for people logs nothing.
  private static let log = TestInput.isTestBuild ? Logger(subsystem: "OpenWhisprLocal", category: "waveform") : nil

  /// One pixel for each dot, made large: seen through `holes` they are the dots, and smoothed they are the glow. So a
  /// frame costs a few hundred pixels and no drawing.
  private let dots = CALayer()
  private let glow = CALayer()
  private let holes = CALayer()
  private var columns = 0
  private var rows = 0
  private var laidOut: (size: CGSize, scale: CGFloat) = (.zero, 0)

  private var motion = WaveformMotion()
  private var link: CADisplayLink?
  private var lastFrame: CFTimeInterval?
  private var isShown = true
  private var frames = FrameTimes()

  override init(frame: CGRect) {
    super.init(frame: frame)
    isOpaque = false
    isAccessibilityElement = false
    dots.magnificationFilter = .nearest
    dots.mask = holes
    glow.magnificationFilter = .linear
    layer.addSublayer(glow)
    layer.addSublayer(dots)
    registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: WaveformView, _) in view.render() }
    registerForTraitChanges([UITraitDisplayScale.self]) { (view: WaveformView, _) in view.setNeedsLayout() }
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
      render()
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
    link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 60, preferred: 60)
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
    Self.log?.notice("bars still, \(self.frames.summary, privacy: .public)")
    frames = FrameTimes()
  }

  private func frame(at time: CFTimeInterval) {
    let start = CACurrentMediaTime()
    if let lastFrame { motion.advance(by: time - lastFrame) }
    render()
    if let log = Self.log, let late = frames.add(gap: lastFrame.map { time - $0 }, work: CACurrentMediaTime() - start) {
      log.notice("late by \(late * 1000, format: .fixed(precision: 1)) ms, \(String(describing: self.motion.mode), privacy: .public)")
    }
    lastFrame = time
    if !motion.isMoving { stop() }
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    if window == nil { stop() } else if isShown { move() }
  }

  // MARK: - The dots

  override func layoutSubviews() {
    super.layoutSubviews()
    let scale = max(1, traitCollection.displayScale)
    guard laidOut != (bounds.size, scale) else { return }
    laidOut = (bounds.size, scale)
    let pitch = (Self.pitch * scale).rounded(.down) / scale
    columns = max(0, Int(bounds.width / pitch))
    rows = max(0, Int(bounds.height / pitch))
    if rows > 0, rows % 2 == 0 { rows -= 1 }  // the row at rest is the middle one
    let size = CGSize(width: CGFloat(columns) * pitch, height: CGFloat(rows) * pitch)
    let corner = CGPoint(
      x: ((bounds.width - size.width) / 2 * scale).rounded() / scale,
      y: ((bounds.height - size.height) / 2 * scale).rounded() / scale)
    withoutAnimation {
      dots.frame = CGRect(origin: corner, size: size)
      glow.frame = dots.frame
      holes.frame = dots.bounds
      holes.contentsScale = scale
      holes.contents = columns > 0 && rows > 0 ? holesImage(size, pitch: pitch, scale: scale) : nil
    }
    render()
  }

  private func holesImage(_ size: CGSize, pitch: CGFloat, scale: CGFloat) -> CGImage? {
    let format = UIGraphicsImageRendererFormat()
    format.scale = scale
    format.opaque = false
    let inset = pitch * (1 - Self.dotSize) / 2
    return UIGraphicsImageRenderer(size: size, format: format).image { context in
      UIColor.black.setFill()
      for row in 0..<rows {
        for column in 0..<columns {
          let place = CGRect(x: CGFloat(column) * pitch, y: CGFloat(row) * pitch, width: pitch, height: pitch)
          context.cgContext.fillEllipse(in: place.insetBy(dx: inset, dy: inset))
        }
      }
    }.cgImage
  }

  private func render() {
    guard columns > 0, rows > 0 else { return }
    var white: CGFloat = 0
    KeyboardColor.text.resolvedColor(with: traitCollection).getWhite(&white, alpha: nil)
    var pixels = [UInt8]()
    pixels.reserveCapacity(columns * rows * 2)
    for dot in motion.dots(columns: columns, rows: rows) {
      let alpha = min(1, max(0, dot)) * 255
      pixels.append(UInt8((alpha * Double(white)).rounded()))  // premultiplied
      pixels.append(UInt8(alpha.rounded()))
    }
    guard let data = CGDataProvider(data: Data(pixels) as CFData) else { return }
    let image = CGImage(
      width: columns, height: rows, bitsPerComponent: 8, bitsPerPixel: 16, bytesPerRow: columns * 2,
      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
      provider: data, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    withoutAnimation {
      dots.contents = image
      glow.contents = image
      glow.opacity = Self.glow * Float(max(motion.listeningAmount, motion.processingAmount))
    }
  }

  private func withoutAnimation(_ change: () -> Void) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    change()
    CATransaction.commit()
  }
}

/// How evenly the frames came, for the log of a test build.
private struct FrameTimes {
  private var count = 0
  private var late = 0
  private var longest = 0.0
  private var work = 0.0
  private var mostWork = 0.0

  /// Gives how late this frame is, when it is.
  mutating func add(gap: CFTimeInterval?, work: CFTimeInterval) -> Double? {
    count += 1
    self.work += work
    mostWork = max(mostWork, work)
    guard let gap else { return nil }
    longest = max(longest, gap)
    guard gap > 1.1 / 60 else { return nil }
    late += 1
    return gap - 1.0 / 60
  }

  var summary: String {
    String(
      format: "%d frames, %d late, longest gap %.1f ms, work %.2f ms on average and %.2f ms at most",
      count, late, longest * 1000, work / Double(max(1, count)) * 1000, mostWork * 1000)
  }
}

/// A display link keeps its target, so the target is not the view.
private final class Frames: NSObject {
  private let run: (CFTimeInterval) -> Void
  init(_ run: @escaping (CFTimeInterval) -> Void) { self.run = run }
  @objc func next(_ link: CADisplayLink) { run(link.targetTimestamp) }
}
