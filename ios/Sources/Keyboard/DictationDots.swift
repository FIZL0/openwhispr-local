import UIKit
import os

/// Hex's dots (`DotScope.swift`) in the strip of the dictation keyboard: this says what they show and how loud it is.
final class DictationDots: UIView {
  /// Between the dots and a button, as in Hex.
  private static let gap: CGFloat = 6
  /// Tells the agents' tests how evenly it moves and what it hears. A build for people logs nothing.
  private static let log = TestInput.isTestBuild ? Logger(subsystem: "OpenWhisprLocal", category: "dots") : nil

  private let scope: DotScopeHostView
  private var heard = HeardLoudness()
  private var frames = FrameTimes()

  override init(frame: CGRect) {
    let before = CACurrentMediaTime()
    let memory = Self.log == nil ? 0 : Memory.footprint
    // Two pictures at a time in place of three, as Hex does in its keyboard: a keyboard gets little memory.
    scope = DotScopeHostView(tuning: .bar(), maximumDrawableCount: 2)
    super.init(frame: frame)
    Self.log?.notice("""
      made in \((CACurrentMediaTime() - before) * 1000, format: .fixed(precision: 1)) ms, \
      shader \(DotScopeMetalPipeline.shared == nil ? "FAILED" : "ready", privacy: .public), \
      memory \(memory, format: .fixed(precision: 1)) to \(Memory.footprint, format: .fixed(precision: 1)) MB
      """)
    isUserInteractionEnabled = false
    isAccessibilityElement = false
    scope.drawPlate = false
    scope.loudnessProvider = { [weak self] in self?.heard.loudness(at: CACurrentMediaTime()) ?? HeardLoudness.silence }
    if Self.log != nil { scope.onFrame = { [weak self] in self?.count(due: $0, work: $1) } }
    scope.frame = bounds
    scope.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    addSubview(scope)
    followLook()
    registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: DictationDots, _) in view.followLook() }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("not made from a storyboard") }

  private func followLook() { scope.isDark = traitCollection.userInterfaceStyle != .light }

  /// Nil fades them away, for a message in their place.
  func show(_ dots: DictationStateMachine.Dots?, animated: Bool) {
    scope.isHidden = false
    scope.reduceMotion = UIAccessibility.isReduceMotionEnabled
    scope.hostFades = !animated  // then they are there at once
    let phase: DotScopePhase
    switch dots {
    case .resting: phase = .idle
    case .starting: phase = .starting
    case .listening: phase = .recording
    case .processing: phase = .processing
    case nil: phase = .hidden
    }
    guard phase != scope.phase else { return }
    endLog()
    if phase == .starting { heard = HeardLoudness() }
    scope.phase = phase
  }

  /// How much of each end the buttons cover. The dots glide there by themselves.
  func keepClear(leading: CGFloat, trailing: CGFloat) {
    func inset(_ width: CGFloat) -> Float { width > 0 ? Float(width + Self.gap) : 0 }
    scope.updateTuning(.bar(leadingInset: inset(leading), trailingInset: inset(trailing)))
  }

  /// The latest levels, oldest first; the last two are new.
  func hear(_ levels: [Float]) {
    heard.hear(levels, at: CACurrentMediaTime())
    guard let log = Self.log else { return }
    let now = Date()
    let new = levels.suffix(2).map { String(format: "%.1f", $0) }.joined(separator: " ")
    let sentAt = AppGroup.defaults.flatMap { IPCChannel(defaults: $0, notifier: DarwinNotifier()).latest(AudioLevels.self)?.sentAt }
    let late = sentAt.map { now.timeIntervalSince($0) * 1000 } ?? -1
    log.notice("heard \(new, privacy: .public) dB, \(late, format: .fixed(precision: 1)) ms after it was sent")
  }

  /// When the keyboard goes away: iOS keeps it running behind the scenes. `show` starts them again.
  func stop() {
    endLog()
    scope.isHidden = true
  }

  // MARK: - The log of a test build

  private func count(due: CFTimeInterval, work: CFTimeInterval) { frames.add(due: due, work: work) }

  private func endLog() {
    guard let log = Self.log, frames.count > 0 else { return }
    log.notice("""
      \(String(describing: self.scope.phase), privacy: .public): \(self.frames.summary, privacy: .public), \
      memory \(Memory.footprint, format: .fixed(precision: 1)) MB
      """)
    frames = FrameTimes()
  }
}

/// How evenly the frames came.
private struct FrameTimes {
  private(set) var count = 0
  private var gaps: [Double] = []
  private var works: [Double] = []
  private var last: CFTimeInterval?

  mutating func add(due: CFTimeInterval, work: CFTimeInterval) {
    count += 1
    if let last { gaps.append(due - last) }
    last = due
    works.append(work)
  }

  var summary: String {
    let late = gaps.filter { $0 > 1.1 / 60 }.count
    let seconds = gaps.reduce(0, +)
    return String(
      format: "%d frames, %.0f a second, %d later than 1/60 s, longest gap %.1f ms, work %.2f ms on average and %.2f ms at most",
      count, seconds > 0 ? Double(gaps.count) / seconds : 0, late, (gaps.max() ?? 0) * 1000,
      works.reduce(0, +) / Double(max(1, count)) * 1000, (works.max() ?? 0) * 1000)
  }
}

private enum Memory {
  /// What iOS counts against the keyboard's limit, in MB.
  static var footprint: Double {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
    let result = withUnsafeMutablePointer(to: &info) {
      $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
        task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
      }
    }
    return result == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
  }
}
