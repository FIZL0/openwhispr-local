import Foundation

/// Until when the app stays ready to clean up what the dictation keyboard heard, without a session (`StayReady`). The
/// app writes it; the keyboard then hands a transcript over without opening the app.
///
/// It is no sign of life, unlike `SessionHeartbeat`: iOS may pause the app while the keyboard records, and lets it go on
/// just after. An app that is gone gives no answer, and the keyboard opens it then.
enum ReadyUntil {
  static let key = "owl.ready_until_ms"
  /// Later than this from now, the phone's clock was set back.
  private static let longest = TimeInterval(AppSettings.readyTimes.last ?? 0)

  static func set(_ date: Date, in defaults: UserDefaults) {
    defaults.set(date.epochMs, forKey: key)
    defaults.synchronize()
  }

  static func clear(in defaults: UserDefaults) {
    defaults.removeObject(forKey: key)
    defaults.synchronize()
  }

  static func isReady(in defaults: UserDefaults, now: Date) -> Bool {
    defaults.synchronize()
    guard let stamp = defaults.string(forKey: key).flatMap(Double.init) else { return false }
    let left = stamp / 1000 - now.timeIntervalSince1970
    return left > 0 && left <= longest + 1
  }
}
