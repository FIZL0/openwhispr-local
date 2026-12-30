import UIKit
import os

/// What Hex's dots (`DotScope.swift`) hear in the dictation keyboard, and in a test build how evenly they move and what
/// memory the keyboard uses.
@MainActor
final class DictationDots {
  /// Tells the agents' tests how evenly it moves and what it hears. A build for people logs nothing.
  private static let log = TestInput.isTestBuild ? Logger(subsystem: "OpenWhisprLocal", category: "dots") : nil

  private var heard = HeardLoudness()
  private var frames = FrameTimes()

  var loudness: Float { heard.loudness(at: CACurrentMediaTime()) }

  /// For `DotScopeView`: nil in a build for people.
  var onFrame: ((_ due: CFTimeInterval, _ work: CFTimeInterval) -> Void)? {
    Self.log == nil ? nil : { [weak self] in self?.frames.add(due: $0, work: $1) }
  }

  /// The new levels, oldest first.
  func hear(_ levels: [Float]) {
    heard.hear(levels, at: CACurrentMediaTime())
    guard let log = Self.log else { return }
    let now = Date()
    let new = levels.map { String(format: "%.1f", $0) }.joined(separator: " ")
    let sentAt = AppGroup.defaults.flatMap { IPCChannel(defaults: $0, notifier: DarwinNotifier()).latest(AudioLevels.self)?.sentAt }
    let late = sentAt.map { now.timeIntervalSince($0) * 1000 } ?? -1
    log.notice("heard \(new, privacy: .public) dB, \(late, format: .fixed(precision: 1)) ms after it was sent")
  }

  func phaseEnds(_ phase: KeyboardViewModel.StagePhase, next: KeyboardViewModel.StagePhase) {
    if next == .starting { heard = HeardLoudness() }
    guard let log = Self.log else { return }
    let shader = phase == .idle || phase == .failed || !DotScopeMetalPipeline.isMade ? "" : DotScopeMetalPipeline.shared == nil ? "shader FAILED, " : "shader ready, "
    log.notice("""
      \(String(describing: phase), privacy: .public) ends: \(shader, privacy: .public)\(self.frames.summary, privacy: .public), \
      memory \(Memory.footprint, format: .fixed(precision: 1)) MB, \
      free \(Double(os_proc_available_memory()) / 1_048_576, format: .fixed(precision: 1)) MB
      """)
    frames = FrameTimes()
  }
}

/// How evenly the frames came.
private struct FrameTimes {
  private var count = 0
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
