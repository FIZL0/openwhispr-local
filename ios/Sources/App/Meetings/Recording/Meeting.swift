import Foundation

/// One recorded meeting, as the index lists it.
struct Meeting: Codable, Equatable, Identifiable, Sendable {
  enum Status: String, Codable, Sendable {
    case recording
    /// The recording has ended and some of it is not transcribed yet.
    case transcribing
    /// The same, but nothing here can transcribe: no speech model, and no server that answers.
    case waiting
    case done
    /// Transcribing failed again and again. The recording is kept, and the person can try again.
    case failed
  }

  let id: UUID
  var title: String
  let startedAt: Date
  /// Seconds of sound recorded; the time an interruption took is not in it.
  var duration: TimeInterval = 0
  var status = Status.recording
  /// The app was closed in the middle of it: the last seconds may be missing.
  var wasCutOff = false
  /// How many launches in a row have picked its transcription up without getting one chunk further.
  var resumes = 0

  init(id: UUID = UUID(), startedAt: Date) {
    self.id = id
    self.startedAt = startedAt
    title = Self.title(for: startedAt)
  }

  /// The title until the person gives it one.
  static func title(for date: Date) -> String {
    DateFormatter.localizedString(from: date, dateStyle: .medium, timeStyle: .short)
  }
}

struct MeetingWord: Codable, Equatable, Sendable {
  let text: String
  /// Seconds from the start of the recording.
  let start: TimeInterval
  let end: TimeInterval
}

/// One stretch of a meeting and what was said in it. Together a meeting's chunks cover its recording without gaps.
struct MeetingChunk: Codable, Equatable, Sendable {
  /// Seconds from the start of the recording.
  let start: TimeInterval
  let end: TimeInterval
  /// As it was heard. Empty when nobody spoke.
  let text: String
  /// When each word was said. Empty when a server transcribed it: that gives only the text.
  var words: [MeetingWord] = []
  /// The sound could not be transcribed, though the chunks around it could.
  var failed = false
}
