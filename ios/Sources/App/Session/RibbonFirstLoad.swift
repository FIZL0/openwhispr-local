import Foundation

/// Whether Ribbon 1 has had its slow first load. Core ML fits a model to the phone's chip then and keeps the result for
/// the loads after it: 11 s the first time on the iPhone 15 Pro, under 0.5 s later.
///
/// The note is kept in the app's Caches, where Core ML keeps that result, so that both go together.
struct RibbonFirstLoad: Sendable {
  /// Where the note is.
  let note: URL
  /// Written last when Ribbon 1 is unpacked, so its date tells one download from the next.
  let unpackedMark: URL
  /// iOS and the app's build: a new one of either may need the slow load again.
  let system: String

  var isDone: Bool {
    guard let now = key, let noted = try? String(contentsOf: note, encoding: .utf8) else { return false }
    return noted == now
  }

  /// Notes the load of the download that is there now.
  func done() {
    guard let key else { return }
    try? FileManager.default.createDirectory(at: note.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? key.write(to: note, atomically: true, encoding: .utf8)
  }

  /// nil without Ribbon 1.
  private var key: String? {
    guard let date = (try? FileManager.default.attributesOfItem(atPath: unpackedMark.path))?[.modificationDate] as? Date
    else { return nil }
    return "\(system) | \(date.timeIntervalSince1970)"
  }
}
