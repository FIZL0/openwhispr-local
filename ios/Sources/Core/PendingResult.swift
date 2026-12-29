import Foundation

/// A dictation whose text the keyboard has not confirmed inserting yet.
struct PendingResult: Codable, Equatable, Sendable {
  let dictation: UUID
  /// The text to insert: the raw transcript while cleanup runs and when it failed.
  let text: String
  let raw: String
  let notes: [DictationNote]
  /// Cleanup had not ended when this was saved. It stays true only when the app was ended in the middle of it.
  let isCleaning: Bool
  let savedAt: Date

  /// How long after `savedAt` a keyboard that appears still inserts the text by itself.
  static let redeliveryWindow: TimeInterval = 30
  /// As for start requests: a clock set back a little does not count.
  private static let maxFutureSkew: TimeInterval = 1

  func isInRedeliveryWindow(now: Date) -> Bool {
    let age = now.timeIntervalSince(savedAt)
    return age >= -Self.maxFutureSkew && age <= Self.redeliveryWindow
  }
}

/// Keeps every dictation until the keyboard confirms that it inserted the text. The app writes, the keyboard confirms.
///
/// - The app calls `saveRaw` on `DictationStep.cleaning`, then `deliver` in place of sending the result itself.
/// - The keyboard inserts the text of a result message, then calls `confirm`. When it appears, it does the same for
///   each of `toRedeliver`: a message sent while it was away never reached it.
/// - What nobody confirmed in time is in `recent`, until `confirm` removes it.
///
/// Each dictation is a file of its own, so the two processes never overwrite each other's changes.
struct PendingResultStore: Sendable {
  let directory: URL

  /// The transcript is there and cleanup starts: from here on the dictation outlives the app.
  /// `text`: what to insert when nothing better comes, if that is not `raw`.
  func saveRaw(_ raw: String, text: String? = nil, dictation: UUID, now: Date = Date()) throws {
    try save(PendingResult(
      dictation: dictation, text: text ?? raw, raw: raw, notes: [.cleanupFailed], isCleaning: true, savedAt: now))
  }

  /// Saves the result, then tells the keyboard. A result that cannot be saved is sent all the same; false says so.
  @discardableResult
  func deliver(_ result: DictationResult, over channel: IPCChannel, now: Date = Date()) throws -> Bool {
    var isSafe = true
    // No speech: nothing to keep.
    if !result.raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      do { try save(PendingResult(
        dictation: result.dictation, text: result.text, raw: result.raw, notes: result.notes, isCleaning: false,
        savedAt: now)) } catch { isSafe = false }
    }
    try channel.send(result, at: now)
    return isSafe
  }

  /// A recording tried again gave its text. It goes to Recent, dated when it was said, and is never inserted by itself.
  func keep(_ outcome: DictationOutcome, dictation: UUID, saidAt: Date, now: Date = Date()) throws {
    try save(PendingResult(
      dictation: dictation, text: outcome.text, raw: outcome.raw, notes: outcome.notes, isCleaning: false,
      savedAt: min(saidAt, now.addingTimeInterval(-PendingResult.redeliveryWindow - 1))))
  }

  /// The text is in the field, or the person deleted the entry from Recent. Fine to call twice.
  func confirm(_ dictation: UUID) throws {
    do { try FileManager.default.removeItem(at: file(dictation)) } catch CocoaError.fileNoSuchFile {}
  }

  /// What a keyboard that appears inserts now, oldest first. A dictation still being cleaned up waits for its result
  /// message, unless the app is gone (`SessionHeartbeat`): then its raw transcript is inserted.
  func toRedeliver(appIsAlive: Bool, now: Date = Date()) -> [PendingResult] {
    all().filter { $0.isInRedeliveryWindow(now: now) && !($0.isCleaning && appIsAlive) }
  }

  /// The dictations that were never inserted and no longer will be by themselves, newest first. `cleaning` is the one
  /// the app is cleaning up right now: its result is still to come.
  func recent(cleaning: UUID? = nil, now: Date = Date()) -> [PendingResult] {
    all().filter { !$0.isInRedeliveryWindow(now: now) && $0.dictation != cleaning }.reversed()
  }

  // MARK: - Files

  private func file(_ dictation: UUID) -> URL { directory.appendingPathComponent(dictation.uuidString + ".json") }

  private func save(_ result: PendingResult) throws {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    // Atomic: the other process never reads half a file.
    try JSONEncoder().encode(result).write(to: file(result.dictation), options: .atomic)
  }

  /// Oldest first. A file this build cannot read is left where it is.
  private func all() -> [PendingResult] {
    let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
    return files.filter { $0.pathExtension == "json" }
      .compactMap { try? JSONDecoder().decode(PendingResult.self, from: Data(contentsOf: $0)) }
      .sorted { $0.savedAt < $1.savedAt }
  }
}

#if os(iOS)
extension PendingResultStore {
  /// The App Group's store. Without an App Group each process has its own, as with `AppSettings.shared`.
  static let shared = PendingResultStore(
    directory: (AppGroup.folder ?? URL.applicationSupportDirectory)
      .appendingPathComponent("PendingResults", isDirectory: true))
}
#endif
