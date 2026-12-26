import Foundation

// Ported, with changes, from OpenWhispr (https://github.com/OpenWhispr/openwhispr), commit 41454d8:
// openwhispr-mobile/src/lib/cleanupOutput.ts. MIT License, Copyright (c) 2026 Gizmo Labs Inc. (see NOTICE).
// The check for lost words is new here.

/// Decides whether a cleanup model's reply can stand in for what was said. When it can't, the raw text is used.
enum CleanupGuards {
  enum Failure: Error, Equatable, Sendable {
    /// The reply is the transcript twice.
    case duplicated
    /// The reply is empty though words were spoken.
    case empty
    /// The reply is far longer than the transcript.
    case runaway
    /// The reply kept far fewer words than were spoken.
    case lostWords
  }

  /// Checks the reply to one part of a transcript. `reply` has no reasoning blocks any more.
  static func checkPlausible(raw: String, reply: String) throws {
    let rawTokens = tokens(raw)
    let replyTokens = tokens(reply)
    if replyTokens.isEmpty {
      if rawTokens.filter({ !fillers.contains($0) }).count >= 4 { throw Failure.empty }
      return
    }
    if replyTokens.count > 8, Double(replyTokens.count) > Double(rawTokens.count) * 1.5 { throw Failure.runaway }

    let spoken = spokenWords(raw)
    let kept = keptWords(reply, of: rawTokens)
    if kept.isListOnly && spoken >= 2 { throw Failure.lostWords }
    if spoken >= 6, kept.count * 3 < spoken, !isEnding(reply, of: raw) { throw Failure.lostWords }
  }

  /// Checks a whole cleaned transcript for a second copy of itself, unless most of it was said twice.
  static func checkNotDuplicated(raw: String, reply: String) throws {
    let replyTokens = reply.split(whereSeparator: \.isNewline)
      .filter { !labels.contains($0.trimmingCharacters(in: .whitespaces).lowercased()) }
      .flatMap { tokens(String($0)) }
    let half = replyTokens.count / 2
    guard replyTokens.count.isMultiple(of: 2), half >= 6, replyTokens[..<half] == replyTokens[half...] else { return }

    var counts: [String: Int] = [:]
    for token in withoutRepeats(tokens(raw)) { counts[token, default: 0] += 1 }
    var saidTwice = 0
    for token in replyTokens[..<half] where counts[token, default: 0] >= 2 {
      counts[token]! -= 2
      saidTwice += 1
    }
    if saidTwice * 2 <= half { throw Failure.duplicated }
  }

  // MARK: - Reasoning blocks

  /// The reply without what a reasoning model thought aloud: closed blocks (also nested), an unclosed one at the end,
  /// stray end tags.
  static func strippingReasoning(_ reply: String) -> String {
    var text = reply
    for name in ["think", "thinking", "reasoning"] {
      let start = "<\(name)>"
      while let close = text.range(of: "</\(name)>", options: .caseInsensitive) {
        let open = text.range(
          of: start, options: [.caseInsensitive, .backwards], range: text.startIndex..<close.lowerBound)
        text.removeSubrange((open?.lowerBound ?? close.lowerBound)..<close.upperBound)
      }
      if let open = text.range(of: start, options: .caseInsensitive) { text.removeSubrange(open.lowerBound...) }
    }
    return text.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  // MARK: - Counting words

  private static let labels: Set<String> = [
    "cleaned transcript:", "**cleaned transcript:**", "**cleaned transcript**:",
  ]
  private static let fillers: Set<String> = [
    "um", "uh", "er", "erm", "ah", "hmm", "mm", "mhm", "like", "so", "yeah", "okay", "ok", "well", "right",
  ]

  /// Lowercase words without punctuation. Scripts that put no spaces between words count by the character.
  static func tokens(_ text: String) -> [String] {
    var tokens: [String] = []
    var run = String.UnicodeScalarView()
    func flush() {
      if !run.isEmpty { tokens.append(String(run)) }
      run = String.UnicodeScalarView()
    }
    for scalar in text.precomposedStringWithCompatibilityMapping.lowercased().unicodeScalars {
      if scalar == "'" || scalar == "’" { continue }
      if scalar.properties.isWhitespace || isPunctuation(scalar) {
        flush()
      } else if isUnspaced(scalar) {
        flush()
        tokens.append(String(scalar))
      } else {
        run.append(scalar)
      }
    }
    flush()
    return tokens
  }

  /// How many words a good cleanup could be expected to keep: no fillers, no stutters, no names of marks ("new line"),
  /// and letters said one by one ("G P T") as one word.
  private static func spokenWords(_ raw: String) -> Int {
    var count = 0
    var afterLetter = false
    for token in withoutRepeats(tokens(SpokenPunctuation.apply(raw))) where !fillers.contains(token) {
      let isLetter = token.count == 1 && token.first!.isLetter && !isUnspaced(token.unicodeScalars.first!)
      if !(isLetter && afterLetter) { count += 1 }
      afterLetter = isLetter
    }
    return count
  }

  /// How many words of the reply were said. A number counts by its digits, because each may have been a word ("five
  /// five five"). In a reply of several lines the "1." in front of an item is not a word anyone said; `isListOnly` is
  /// a reply with nothing else in it.
  private static func keptWords(_ reply: String, of rawTokens: [String]) -> (count: Int, isListOnly: Bool) {
    var text = reply
    if reply.trimmingCharacters(in: .whitespacesAndNewlines).contains(where: \.isNewline) {
      text = reply.replacingOccurrences(
        of: "(?m)^[ \\t]*\\d{1,3}[.)](?=\\s|$)", with: "", options: .regularExpression)
    }
    let words = tokens(text)
    var said = Dictionary(rawTokens.map { ($0, 1) }, uniquingKeysWith: +)
    var count = 0
    for word in words {
      let digits = word.filter(\.isNumber).count
      if digits > 0 {
        count += digits
      } else if said[word, default: 0] > 0 {
        said[word]! -= 1
        count += 1
      }
    }
    return (count, words.isEmpty)
  }

  /// Whether the reply is the last thing that was said: the speaker took back all before it ("order the pizza, no,
  /// forget that, just get burgers").
  private static func isEnding(_ reply: String, of raw: String) -> Bool {
    let kept = tokens(reply).filter { !fillers.contains($0) }
    return kept.count >= 2 && tokens(raw).filter { !fillers.contains($0) }.suffix(kept.count) == kept[...]
  }

  private static func withoutRepeats(_ tokens: [String]) -> [String] {
    tokens.reduce(into: []) { kept, token in if kept.last != token { kept.append(token) } }
  }

  private static func isPunctuation(_ c: Unicode.Scalar) -> Bool {
    switch c.properties.generalCategory {
    case .connectorPunctuation, .dashPunctuation, .openPunctuation, .closePunctuation, .initialPunctuation,
      .finalPunctuation, .otherPunctuation:
      return true
    default: return false
    }
  }

  /// Chinese, Japanese, Korean and Thai.
  private static func isUnspaced(_ c: Unicode.Scalar) -> Bool {
    switch c.value {
    case 0x3040...0x30FF, 0x31F0...0x31FF, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xAC00...0xD7AF, 0xF900...0xFAFF,
      0x0E00...0x0E7F:
      return true
    default: return false
    }
  }
}

extension CleanupPrompt {
  /// The cleaned text from the replies to each part. Throws `CleanupGuards.Failure` when it can't be trusted. The
  /// person's own prompt may ask for a summary or a translation, so its reply only must not be empty.
  func accepted(_ replies: [String]) throws -> String {
    let text = joined(replies)
    if text.isEmpty { throw CleanupGuards.Failure.empty }
    if keepsWords {
      for (part, reply) in zip(parts, replies) {
        try CleanupGuards.checkPlausible(raw: part.raw, reply: CleanupGuards.strippingReasoning(reply))
      }
      try CleanupGuards.checkNotDuplicated(raw: parts.map(\.raw).joined(separator: "\n"), reply: text)
    }
    return text
  }
}
