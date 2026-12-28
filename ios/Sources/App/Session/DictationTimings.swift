import Foundation

/// How long each step of one dictation took, for the Debug screen and the app's log. It never holds the text.
struct DictationTimings: Equatable, Sendable {
  let date: Date
  let mode: DictationMode
  let audioSeconds: Double
  /// What the speech gate left of it.
  let speechSeconds: Double
  let words: Int
  let usedVoiceModel: Bool
  let gateSeconds: Double
  let transcribeSeconds: Double
  let cleanSeconds: Double
  let notes: [String]
  /// How "Clean up while I talk" went; nil when it was off or had nothing to do.
  var live: String?

  /// From the stop to the text on its way to the keyboard.
  var totalSeconds: Double { gateSeconds + transcribeSeconds + cleanSeconds }

  var line: String {
    var parts = [
      "dictation \(mode.rawValue)", String(format: "%.1f s of sound, %.1f s of speech", audioSeconds, speechSeconds),
      "\(words) words",
      String(
        format: "gate %.2f s, transcribe %.2f s, clean up %.2f s", gateSeconds, transcribeSeconds, cleanSeconds),
      String(format: "text %.2f s after stop", totalSeconds),
      usedVoiceModel ? "voice model" : "no voice model",
    ]
    parts += notes
    if let live { parts.append(live) }
    return parts.joined(separator: " | ")
  }
}

/// Marks the end of each step; the pipeline reports from its own thread.
final class StepClock: @unchecked Sendable {
  enum Step: Int { case gate, transcribed, cleaned }

  private let lock = NSLock()
  private let start = DispatchTime.now().uptimeNanoseconds
  private var ends: [Step: UInt64] = [:]

  func mark(_ step: Step) {
    lock.lock()
    defer { lock.unlock() }
    if ends[step] == nil { ends[step] = DispatchTime.now().uptimeNanoseconds }
  }

  /// From the end of the step before to the end of this one; 0 when it did not run.
  func seconds(_ step: Step) -> Double {
    lock.lock()
    defer { lock.unlock() }
    guard let end = ends[step] else { return 0 }
    let before = ends.filter { $0.key.rawValue < step.rawValue }.values.max() ?? start
    return Double(end - before) / 1e9
  }
}
