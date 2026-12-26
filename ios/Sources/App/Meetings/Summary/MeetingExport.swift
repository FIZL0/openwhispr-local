import Foundation

/// Seconds as "4:05", or "1:04:05" from an hour on.
func meetingClock(_ seconds: TimeInterval) -> String {
  let all = Int(max(0, seconds)), two = { (n: Int) in n < 10 ? "0\(n)" : "\(n)" }
  return all < 3600 ? "\(all / 60):\(two(all % 60))" : "\(all / 3600):\(two(all / 60 % 60)):\(two(all % 60))"
}

/// A meeting as a file to share.
struct MeetingExport: Sendable {
  enum Format: String, CaseIterable, Sendable {
    case markdown, plainText
    var fileExtension: String { self == .markdown ? "md" : "txt" }
  }

  let meeting: Meeting
  let paragraphs: [MeetingParagraph]
  let speakers: MeetingSpeakers?
  let summary: MeetingSummary?

  func text(_ format: Format) -> String {
    let isMarkdown = format == .markdown
    func plain(_ text: String) -> String { isMarkdown ? Self.escaped(text) : text }
    func heading(_ level: Int, _ text: String) -> String {
      isMarkdown ? String(repeating: "#", count: level) + " " + plain(text) : level == 1 ? text : text.uppercased()
    }
    let facts = [
      // The title says when it was, until the person gives it another.
      meeting.title == Meeting.title(for: meeting.startedAt) ? nil : Meeting.title(for: meeting.startedAt),
      "Length " + meetingClock(meeting.duration),
    ]
    var blocks = [heading(1, oneLine(meeting.title)), facts.compactMap { $0 }.joined(separator: isMarkdown ? "  \n" : "\n")]

    if let summary, !summary.isEmpty {
      blocks.append(heading(2, "Summary"))
      for (title, items) in summary.sections {
        let bullet = isMarkdown && title == "Action items" ? "- [ ] " : "- "
        let list = items.map { bullet + plain(oneLine(speakers?.naming($0) ?? $0)) }.joined(separator: "\n")
        blocks.append(isMarkdown ? heading(3, title) + "\n\n" + list : title + ":\n" + list)
      }
    }
    blocks.append(heading(2, "Transcript"))
    if paragraphs.isEmpty { blocks.append("No speech was heard.") }
    for paragraph in paragraphs {
      let time = meetingClock(paragraph.start)
      let name = paragraph.speaker.map { plain(speakers?.name($0) ?? MeetingSpeakers.label($0)) }
      let who = isMarkdown ? name.map { "**\($0)** (\(time))" } ?? "**\(time)**" : name.map { "\($0) (\(time))" } ?? time
      let said = paragraph.failed ? "[This part could not be transcribed.]" : paragraph.text
      blocks.append(who + (isMarkdown ? "  \n" : "\n") + plain(said))
    }
    return blocks.joined(separator: "\n\n") + "\n"
  }

  /// The title as a file name that every system takes.
  func fileName(_ format: Format) -> String {
    let bad = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters)
    let name = oneLine(meeting.title).components(separatedBy: bad).joined(separator: "-")
      .trimmingCharacters(in: CharacterSet(charactersIn: " .-"))
    return (name.isEmpty ? "Meeting" : String(name.prefix(80))) + "." + format.fileExtension
  }

  private func oneLine(_ text: String) -> String { text.split(whereSeparator: \.isNewline).joined(separator: " ") }

  /// What Markdown would read as its own marks, made plain. An underscore inside a word is none.
  static func escaped(_ text: String) -> String {
    text.replacingOccurrences(of: #"([\\*`<\[\]]|\b_|_\b)"#, with: #"\\$1"#, options: .regularExpression)
      .replacingOccurrences(of: #"^([-+>#])"#, with: #"\\$1"#, options: .regularExpression)
      .replacingOccurrences(of: #"^([0-9]+)([.)])(?=\s|$)"#, with: #"$1\\$2"#, options: .regularExpression)
  }
}
