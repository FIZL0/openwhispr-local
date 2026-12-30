import Foundation

/// The most memory the dictation keyboard has used since its process started, looked at every 20 ms. Each new peak is
/// said at once, so that the log of a keyboard that iOS ended has it too. Only in a test build (docs/device-testing.md).
final class MemoryPeak: @unchecked Sendable {
  private let queue = DispatchQueue(label: "openwhispr-local.memory-peak", qos: .userInteractive)
  private let timer: DispatchSourceTimer
  private let say: @Sendable (String) -> Void
  // Only used on `queue`.
  private var peak: UInt64 = 0
  private var said: UInt64 = 0

  init(_ say: @escaping @Sendable (String) -> Void) {
    self.say = say
    timer = DispatchSource.makeTimerSource(queue: queue)
    timer.schedule(deadline: .now(), repeating: .milliseconds(20))
    timer.setEventHandler { [weak self] in self?.look() }
    timer.resume()
  }

  deinit { timer.cancel() }

  /// In MB.
  var highest: Double { queue.sync { Double(peak) / 1_048_576 } }

  private func look() {
    peak = max(peak, MemoryProbe.footprintBytes())
    guard peak >= said + 2 * 1_048_576 else { return }
    said = peak
    say(String(format: "memory peak %.1f MB", Double(peak) / 1_048_576))
  }
}
