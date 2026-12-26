import Foundation

/// The app's log, on the Debug screen and in Documents/app-log.txt, which the Files app can read. It says what the app
/// did and how long that took, never what was dictated.
@MainActor
final class AppLog: ObservableObject {
  static let shared = AppLog()

  /// The newest last.
  @Published private(set) var lines: [String] = []

  private static let longest = 500
  private let file = URL.documentsDirectory.appendingPathComponent("app-log.txt")
  private let clock: DateFormatter = {
    let clock = DateFormatter()
    clock.locale = Locale(identifier: "en_US_POSIX")
    clock.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
    return clock
  }()

  private init() {
    let old = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
    lines = old.split(separator: "\n").suffix(Self.longest).map(String.init)
    // Once per launch, so the file never grows past a session's worth.
    try? Data((lines.map { $0 + "\n" }.joined()).utf8).write(to: file)
  }

  func add(_ line: String) {
    let stamped = clock.string(from: Date()) + " " + line
    lines = (lines + [stamped]).suffix(Self.longest)
    NSLog("%@", line)
    guard let handle = try? FileHandle(forWritingTo: file) else { return }
    defer { try? handle.close() }
    _ = try? handle.seekToEnd()
    try? handle.write(contentsOf: Data((stamped + "\n").utf8))
  }
}
