import Foundation

/// What a meeting came to. A speaker is always "Speaker 1" in it: `MeetingSpeakers.naming` puts the names in.
struct MeetingSummary: Codable, Equatable, Sendable {
  var keyPoints: [String] = []
  var decisions: [String] = []
  var actionItems: [String] = []
  /// The model that wrote it, as the person knows it.
  var writtenBy = ""

  var isEmpty: Bool { keyPoints.isEmpty && decisions.isEmpty && actionItems.isEmpty }

  /// The three lists under the headings the app shows, without the empty ones.
  var sections: [(title: String, items: [String])] {
    [("Key points", keyPoints), ("Decisions", decisions), ("Action items", actionItems)].filter { !$0.1.isEmpty }
  }

  /// The notes of the parts of a meeting, one after the other, with what they share only once.
  static func joined(_ notes: [MeetingSummary]) -> MeetingSummary {
    func all(_ list: KeyPath<MeetingSummary, [String]>) -> [String] {
      var seen = Set<String>()
      return notes.flatMap { $0[keyPath: list] }.filter { seen.insert($0.lowercased()).inserted }
    }
    return MeetingSummary(
      keyPoints: all(\.keyPoints), decisions: all(\.decisions), actionItems: all(\.actionItems))
  }

  // MARK: - Reading a model's reply

  /// nil when the reply holds no summary. Models do not always keep to the form they were asked for, so headings and
  /// lists count in whatever way they are marked.
  init?(reply: String) {
    var lists: [[String]] = [[], [], []]
    var list = 0
    var foundHeading = false
    for line in CleanupGuards.strippingReasoning(reply).components(separatedBy: .newlines) {
      let plain = Self.unmarked(line)
      if plain.isEmpty || plain.allSatisfy({ "-=_`".contains($0) }) { continue }
      if let (heading, rest) = Self.heading(plain) {
        (list, foundHeading) = (heading, true)
        if !rest.isEmpty, !Self.saysNone(rest) { lists[list].append(rest) }
        continue
      }
      if Self.saysNone(plain) { continue }
      let isItem = plain != Self.withoutBold(line.trimmingCharacters(in: .whitespaces))
      // A sentence before the lists, such as "Here is the summary:", is not part of it.
      if !isItem, !foundHeading, plain.hasSuffix(":") { continue }
      if !lists[list].contains(plain) { lists[list].append(plain) }
    }
    guard foundHeading || lists.contains(where: { !$0.isEmpty }) else { return nil }
    (keyPoints, decisions, actionItems) = (lists[0], lists[1], lists[2])
  }

  init(keyPoints: [String] = [], decisions: [String] = [], actionItems: [String] = [], writtenBy: String = "") {
    (self.keyPoints, self.decisions, self.actionItems) = (keyPoints, decisions, actionItems)
    self.writtenBy = writtenBy
  }

  private static func withoutBold(_ text: String) -> String {
    text.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "__", with: "")
      .trimmingCharacters(in: .whitespaces)
  }

  /// The line without its bullet, number, checkbox, heading marks and bold.
  private static func unmarked(_ line: String) -> String {
    let text = withoutBold(line)
    let mark = #"^(?:#+\s*|[-*•–]\s+|[0-9]{1,2}[.)]\s+)*(?:\[[ xX]?\]\s*)?"#
    return text.replacingOccurrences(of: mark, with: "", options: .regularExpression)
      .trimmingCharacters(in: .whitespaces)
  }

  /// A line that only opens one of the lists.
  static func isHeading(_ line: String) -> Bool { heading(unmarked(line))?.rest.isEmpty == true }

  /// Which list a line opens, and what follows the heading on the same line.
  private static func heading(_ text: String) -> (list: Int, rest: String)? {
    let names = [["key points", "key point"], ["decisions made", "decisions", "decision"], ["action items", "action item"]]
    let lower = text.lowercased()
    for (list, names) in names.enumerated() {
      guard let name = names.first(where: { lower.hasPrefix($0) }) else { continue }
      let rest = text.dropFirst(name.count).trimmingCharacters(in: .whitespaces)
      if rest.isEmpty { return (list, "") }
      if rest.hasPrefix(":") { return (list, unmarked(String(rest.dropFirst()).trimmingCharacters(in: .whitespaces))) }
    }
    return nil
  }

  private static func saysNone(_ text: String) -> Bool {
    let words = text.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: " .()-"))
    return ["none", "n/a", "nothing", "no decisions", "no action items", "no key points", "none mentioned"].contains(words)
      || words.hasPrefix("no decisions were") || words.hasPrefix("no action items were")
  }
}
