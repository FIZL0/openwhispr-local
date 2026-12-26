import Foundation

/// A stretch in which one person speaks.
struct SpeakerTurn: Codable, Equatable, Sendable {
  /// Seconds from the start of the recording.
  let start: TimeInterval
  let end: TimeInterval
  /// 1 for the first person heard, 2 for the next, and so on.
  let speaker: Int
}

/// Who spoke when in a meeting, and what the person calls them.
struct MeetingSpeakers: Codable, Equatable, Sendable {
  var turns: [SpeakerTurn]
  /// Only for the ones that were given a name.
  var names: [Int: String] = [:]

  init(turns: [SpeakerTurn], names: [Int: String] = [:]) {
    self.turns = turns
    self.names = names
  }

  /// Numbers the voices that were told apart in the order they are first heard.
  init(voices: [(id: String, start: TimeInterval, end: TimeInterval)]) {
    var numbers: [String: Int] = [:]
    turns = voices.filter { $0.end > $0.start }.sorted { $0.start < $1.start }.map { voice in
      let number = numbers[voice.id] ?? numbers.count + 1
      numbers[voice.id] = number
      return SpeakerTurn(start: voice.start, end: voice.end, speaker: number)
    }
  }

  /// What a speaker is called until the person gives them a name, and always in what a summary model reads and writes.
  static func label(_ speaker: Int) -> String { "Speaker \(speaker)" }

  func name(_ speaker: Int) -> String { names[speaker] ?? Self.label(speaker) }

  mutating func rename(_ speaker: Int, to name: String) {
    let name = name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    names[speaker] = name.isEmpty || name == Self.label(speaker) ? nil : name
  }

  /// Puts the names in a text that says "Speaker 1", such as a summary.
  func naming(_ text: String) -> String {
    guard !names.isEmpty else { return text }
    var result = "", rest = text[...]
    while let found = rest.range(of: #"\bSpeaker [0-9]+\b"#, options: .regularExpression) {
      result += rest[..<found.lowerBound]
      let label = rest[found]
      result += Int(label.dropFirst("Speaker ".count)).map(name) ?? String(label)
      rest = rest[found.upperBound...]
    }
    return result + rest
  }
}
