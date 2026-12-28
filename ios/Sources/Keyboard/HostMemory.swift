import Foundation

/// Which app a process ID belonged to, kept for the next keyboards: iOS does not always say it again when the person
/// comes back to an app whose text field is still open.
///
/// iOS counts process IDs up, and starts again only after 99999 of them or when the iPhone starts. So a name counts for
/// a day at most, and only until the iPhone starts again: the ID can't belong to another app by then.
struct HostMemory {
  static let key = "owl.keyboard.apps"
  static let longest: TimeInterval = 24 * 3600
  private static let most = 20

  private struct App: Codable {
    let process: Int
    let bundle: String
    let seenAt: Date
  }

  private struct Saved: Codable {
    var startedAt: Date
    var apps: [App]
  }

  let defaults: UserDefaults
  /// When the iPhone started; nil when iOS does not say, and then nothing is kept.
  let startedAt: Date?

  func note(_ bundle: String, process: Int, now: Date = Date()) {
    guard let startedAt, process > 0, !bundle.isEmpty else { return }
    var apps = self.apps(now: now)
    // Asked at every key: write only what is new.
    if let known = apps.last(where: { $0.process == process }), known.bundle == bundle,
       now.timeIntervalSince(known.seenAt) < 600 { return }
    apps.removeAll { $0.process == process }
    apps.append(App(process: process, bundle: bundle, seenAt: now))
    let saved = Saved(startedAt: startedAt, apps: apps.suffix(Self.most))
    if let data = try? JSONEncoder().encode(saved) { defaults.set(data, forKey: Self.key) }
  }

  func bundle(of process: Int, now: Date = Date()) -> String? {
    apps(now: now).last { $0.process == process }?.bundle
  }

  private func apps(now: Date) -> [App] {
    guard let startedAt, let data = defaults.data(forKey: Self.key),
          let saved = try? JSONDecoder().decode(Saved.self, from: data),
          // Setting the clock moves this time a little.
          abs(saved.startedAt.timeIntervalSince(startedAt)) < 10
    else { return [] }
    return saved.apps.filter { (0..<Self.longest).contains(now.timeIntervalSince($0.seenAt)) }
  }
}
