import Foundation

/// What the Recent screen lists: the dictations never confirmed as inserted.
struct RecentDictations {
  let results: PendingResultStore
  let channel: IPCChannel

  /// Newest first, without the one being cleaned up right now: its text is still to come.
  func list(now: Date = Date()) -> [PendingResult] { results.recent(cleaning: cleaning, now: now) }

  /// The person deleted it.
  func delete(_ dictation: UUID) throws { try results.confirm(dictation) }

  /// The session says so itself. An app killed during cleanup says "off" when it starts again, so this is never stale.
  private var cleaning: UUID? {
    guard let state = channel.latest(SessionState.self)?.message, state.phase == .cleaning else { return nil }
    return state.dictation
  }
}

extension PendingResult {
  /// The text to show and copy: what was heard when the text pass removed all of it.
  var recentText: String { text.isBlank ? raw : text }

  /// The raw transcript, when it says something else than `recentText`.
  var recentRaw: String? { raw.isBlank || raw == recentText ? nil : raw }
}

private extension String {
  var isBlank: Bool { allSatisfy(\.isWhitespace) }
}
