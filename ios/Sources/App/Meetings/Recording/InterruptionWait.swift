import Foundation

/// When to try for the microphone in an interruption that iOS announced.
///
/// In the background, only once iOS says that it is over. A try before that turns our audio session on again, and iOS
/// then takes the interruption as settled: it never sends its end, and refuses every later start in the background.
/// iOS may never send the end, and on screen the app may start at any time, so there it also tries by itself.
struct InterruptionWait {
  /// An alarm that rings while the app is on screen: long enough to stop it and leave.
  static let onScreenAfterMs: Int64 = 10_000

  private var sinceMs: Int64?

  mutating func began(atMs: Int64) { sinceMs = atMs }

  /// iOS said that it is over, or there is sound again.
  mutating func ended() { sinceMs = nil }

  func mayTry(atMs: Int64, isOnScreen: Bool) -> Bool {
    guard let sinceMs else { return true }
    return isOnScreen && atMs - sinceMs >= Self.onScreenAfterMs
  }
}
