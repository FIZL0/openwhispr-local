import Foundation

/// How often something was tried for a meeting without coming to an end: it may be what ends the app.
struct MeetingTries: Codable, Equatable, Sendable {
  /// After this many it is only done when the person asks.
  static let most = 3
  var speakers = 0
  var summary = 0
}

/// What comes after the transcript, each in a file of its own in the meeting's folder. A meeting that was deleted
/// has no folder, so nothing of it can be written again.
extension MeetingStore {
  func speakers(_ id: UUID) -> MeetingSpeakers? { read("speakers.json", id) }
  func summary(_ id: UUID) -> MeetingSummary? { read("summary.json", id) }
  func tries(_ id: UUID) -> MeetingTries { read("tries.json", id) ?? MeetingTries() }

  func save(_ speakers: MeetingSpeakers, for id: UUID) throws { try write(speakers, "speakers.json", id) }
  func save(_ summary: MeetingSummary, for id: UUID) throws { try write(summary, "summary.json", id) }
  func save(_ tries: MeetingTries, for id: UUID) throws { try write(tries, "tries.json", id) }

  /// What was said, by whom, as far as it is known.
  func paragraphs(_ id: UUID) -> [MeetingParagraph] {
    MeetingTranscript.paragraphs(chunks(id), turns: speakers(id)?.turns ?? [])
  }

  private func read<T: Decodable>(_ name: String, _ id: UUID) -> T? {
    (try? Data(contentsOf: folder(id).appendingPathComponent(name))).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
  }

  private func write(_ value: some Encodable, _ name: String, _ id: UUID) throws {
    try JSONEncoder().encode(value).write(to: folder(id).appendingPathComponent(name), options: .atomic)
  }
}
