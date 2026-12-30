import Foundation

/// Puts back what Apple's model left out though nothing was said for it. It takes "actually" for a filler, and at times
/// drops "instead of …", the first of two stops ("…, then …") or, in a long text, a whole sentence. What a speaker takes back always has
/// its new version after it, so none of these is a correction.
enum LostWords {
  static func restored(in reply: String, raw: String) -> String {
    // Lists and paragraphs are the model's own layout; words put back into them could land in the wrong place.
    guard !reply.contains(where: \.isNewline) else { return reply }
    let said = words(raw), kept = words(reply)
    guard !said.isEmpty, !kept.isEmpty, said.count <= 400, kept.count <= 400 else { return reply }
    let pairs = matches(said.map(\.key), kept.map(\.key))
    guard !pairs.isEmpty else { return reply }

    var out = kept.map(\.text)
    let keptKeys = Set(kept.map(\.key))
    let inPlace = Set(pairs.map(\.1))
    /// Words the model moved. What holds one of them was not lost: its new version stands where the old one was.
    let moved = Set(kept.indices.filter { !inPlace.contains($0) }.map { kept[$0].key })
    let ends = [(-1, -1)] + pairs + [(said.count, kept.count)]
    // From the end, so that the places before stay right.
    for i in (1..<ends.count).reversed() {
      let (before, after) = (ends[i - 1], ends[i])
      let lost = said[(before.0 + 1)..<after.0]
      // With words of the model's own in the same place it was changed, not lost.
      guard !lost.isEmpty, after.1 == before.1 + 1 else { continue }
      let keys = lost.map(\.key)
      let isLast = after.0 == said.count
      if !moved.isDisjoint(with: keys) || isSaidAgain(keys, after: said[after.0...].map(\.key)) { continue }
      if keys.last == "then", lost.last?.text.last?.isPunctuation == true { continue }  // "Monday then."
      guard isMissed(keys, isFirst: before.0 < 0, isLast: isLast, kept: keptKeys)
        || hasWholeSentence(lost.map(\.text), startsOne: before.0 < 0 || endsSentence(said[before.0].text), keys) else { continue }
      // Said twice in a row, once is enough.
      if said[..<(before.0 + 1)].map(\.key).suffix(keys.count) == keys[...] { continue }
      if said[after.0...].map(\.key).prefix(keys.count) == keys[...] { continue }
      if !isLast { out[after.1] = joined(out[after.1], as: said[after.0].text) }
      if before.1 >= 0, let end = out[before.1].last, ".!?".contains(end), !endsSentence(said[before.0].text) {
        out[before.1] = said[before.0].text
      }
      out.insert(contentsOf: withoutSounds(lost), at: after.1)
    }
    return out.joined(separator: " ")
  }

  private static let emphasis: Set<String> = ["actually", "eigentlich"]
  /// Words that announce a correction, or take back what was said.
  private static let cues: Set<String> = [
    "no", "wait", "sorry", "scratch", "actually", "mean", "meant", "rather", "correction", "forget", "never", "nevermind",
    "instead", "oops", "delete", "ignore", "strike",
  ]
  private static let sounds: Set<String> = ["um", "uh", "er", "erm", "ah", "hmm"]
  private static let fillers = sounds.union(["like", "so", "you", "know", "okay", "ok"])

  private static func withoutSounds(_ said: ArraySlice<(text: String, key: String)>) -> [String] {
    said.reduce(into: []) { out, word in
      if !sounds.contains(word.key) {
        out.append(word.text)
      } else if out.count > 1, word.text.last == ",", let before = out.last, before.last == "," {
        out[out.count - 1] = String(before.dropLast())  // "this is, um, a note"
      }
    }
  }

  /// Whether the speaker began the same clause anew right after it ("Sorry, meet me at the bank. Meet me at the shop.").
  private static func isSaidAgain(_ lost: [String], after next: [String]) -> Bool {
    guard next.count >= 3 else { return false }
    return lost.indices.contains { lost[$0...].starts(with: next.prefix(3)) }
  }

  /// A sentence of its own that is gone, with no word of a correction near it.
  private static func hasWholeSentence(_ lost: [String], startsOne: Bool, _ keys: [String]) -> Bool {
    guard startsOne, cues.isDisjoint(with: keys), let end = lost.firstIndex(where: endsSentence) else { return false }
    return keys[...end].filter { !fillers.contains($0) }.count >= 4
  }

  private static func isMissed(_ lost: [String], isFirst: Bool, isLast: Bool, kept: Set<String>) -> Bool {
    if lost.allSatisfy(emphasis.contains) { return true }
    if lost.starts(with: ["instead", "of"]) { return lost.count > 2 }
    // Before a "no" or "sorry" at the start there is nothing to take back: it is an answer, or meant.
    if isFirst, cues.contains(lost[0]), cues.isDisjoint(with: lost.dropFirst()) { return true }
    guard cues.isDisjoint(with: lost) else { return false }
    // "…, then …" between two things that both count. A "then" said twice is a stutter.
    if lost.last == "then", lost.count > 2, !lost.dropLast().contains("then") { return true }
    // At the end nothing can have come for it. Said twice, or only fillers, it may go.
    return isLast && lost.filter { !fillers.contains($0) && !kept.contains($0) }.count >= 2
  }

  /// The word as it was said, when only its first letter differs: it no longer begins the sentence.
  private static func joined(_ word: String, as said: String) -> String {
    guard let first = word.first, let saidFirst = said.first, first != saidFirst,
      first.lowercased() == saidFirst.lowercased() else { return word }
    return String(saidFirst) + word.dropFirst()
  }

  private static func endsSentence(_ word: String) -> Bool { word.last.map(".!?".contains) ?? false }

  private static let numbers = [
    "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve",
  ]

  private static func words(_ text: String) -> [(text: String, key: String)] {
    text.split(whereSeparator: \.isWhitespace).compactMap { word in
      let key = String(word.lowercased().filter { $0.isLetter || $0.isNumber })
      return key.isEmpty ? nil : (String(word), numbers.firstIndex(of: key).map(String.init) ?? key)
    }
  }

  /// The most words that both have in the same order, as places in each, in as few pieces as can be: what lies between
  /// two pieces was left out in one go.
  private static func matches(_ a: [String], _ b: [String]) -> [(Int, Int)] {
    let row = [Int](repeating: 0, count: b.count + 1)
    var best = [[Int]](repeating: row, count: a.count + 1)
    /// The best that ends with these two words as a pair; 0 when they differ.
    var paired = best
    for i in 1...a.count {
      for j in 1...b.count {
        if a[i - 1] == b[j - 1] {
          let goesOn = paired[i - 1][j - 1]
          paired[i][j] = 1000 + max(best[i - 1][j - 1], goesOn > 0 ? goesOn + 1 : 0)
        }
        best[i][j] = max(paired[i][j], best[i - 1][j], best[i][j - 1])
      }
    }
    var (i, j) = (a.count, b.count)
    var pairs: [(Int, Int)] = []
    var isPaired = false
    while i > 0, j > 0 {
      if isPaired || paired[i][j] == best[i][j] {
        pairs.append((i - 1, j - 1))
        isPaired = paired[i - 1][j - 1] > 0 && paired[i][j] == 1001 + paired[i - 1][j - 1]
        (i, j) = (i - 1, j - 1)
      } else if best[i - 1][j] == best[i][j] {
        i -= 1
      } else {
        j -= 1
      }
    }
    return pairs.reversed()
  }
}
