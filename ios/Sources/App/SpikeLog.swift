import Foundation

/// What the spike's two tests write, shown on screen and kept in Documents/spike-log.txt (the Files app can read it,
/// UIFileSharingEnabled) so the numbers can be copied off the phone.
@MainActor
final class SpikeLog: ObservableObject {
  static let shared = SpikeLog()

  @Published private(set) var lines: [String] = []
  @Published var progress: String = ""
  @Published var busy = false

  private let file: URL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    .appendingPathComponent("spike-log.txt")

  func add(_ line: String) {
    let stamped = "\(Self.clock.string(from: Date())) \(line)"
    lines.append(stamped)
    NSLog("OpenWhisprLocal spike: %@", line)
    if let data = (stamped + "\n").data(using: .utf8) {
      if let h = try? FileHandle(forWritingTo: file) {
        h.seekToEndOfFile()
        h.write(data)
        try? h.close()
      } else {
        try? data.write(to: file)
      }
    }
  }

  var text: String { lines.joined(separator: "\n") }

  private static let clock: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "HH:mm:ss"
    return f
  }()
}

enum Spike {
  /// Where the spike keeps downloaded models: the App Group container when there is one (the real app shares models
  /// with the keyboard that way), else the app's own Application Support. Excluded from backups.
  static var modelsDir: URL {
    let base = AppGroup.resolved?.url
      ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    var dir = base.appendingPathComponent("Models", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try? dir.setResourceValues(values)
    return dir
  }

  static func mb(_ bytes: UInt64) -> String { String(format: "%.0f MB", Double(bytes) / 1_048_576) }

  static func memoryLine(_ label: String) -> String {
    "\(label): footprint \(mb(MemoryProbe.footprintBytes())), headroom \(mb(MemoryProbe.availableBytes()))"
  }

  static func seconds(since t0: CFAbsoluteTime) -> String { String(format: "%.2f s", CFAbsoluteTimeGetCurrent() - t0) }
}
