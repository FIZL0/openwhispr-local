import Foundation

// Derived from OpenWhispr (https://github.com/OpenWhispr/openwhispr), openwhispr-mobile/src/lib/splitAtSentenceEnds.ts,
// commit 41454d8. MIT License, Copyright (c) 2026 Gizmo Labs Inc. (see NOTICE).

/// Cuts a long transcript into parts a cleanup model can take, and joins the cleaned parts again.
/// Lengths are UTF-16 units, as in upstream's JavaScript, so both cut at the same places.
enum TextChunks {
  /// Parts of at most `maxWords` words and `maxChars` characters, cut at sentence ends. Text within the limits comes
  /// back whole and untouched. A run with no sentence end is cut between words, or characters for unspaced scripts.
  static func split(_ text: String, maxWords: Int, maxChars: Int) -> [String] {
    if maxWords <= 0 || maxChars <= 0 { return [text] }
    if wordUnits(text) <= maxWords && text.utf16.count <= maxChars { return [text] }

    var parts: [String] = []
    var bucket: [String] = []
    var units = 0
    var chars = 0
    func flush() {
      if !bucket.isEmpty { parts.append(join(bucket)) }
      bucket = []
      units = 0
      chars = 0
    }
    for sentence in sentences(text) {
      let sentenceUnits = wordUnits(sentence)
      let length = sentence.utf16.count
      if sentenceUnits > maxWords || length > maxChars {
        flush()
        parts += splitSentence(sentence, maxWords: maxWords, maxChars: maxChars)
        continue
      }
      let added = bucket.isEmpty ? length : length + 1
      if units + sentenceUnits > maxWords || chars + added > maxChars { flush() }
      chars += bucket.isEmpty ? length : length + 1
      units += sentenceUnits
      bucket.append(sentence)
    }
    flush()
    return parts
  }

  /// Joins parts with a space, but none between Chinese, Japanese or Thai text.
  static func join(_ parts: [String]) -> String {
    var result = ""
    for part in parts where !part.isEmpty {
      if let last = result.unicodeScalars.last, let first = part.unicodeScalars.first {
        let tight = isTightCJK(last) || isTightCJK(first) || (isThai(last) && isThai(first))
        if !tight { result += " " }
      }
      result += part
    }
    return result
  }

  static func words(_ text: String) -> [String] {
    text.unicodeScalars.split { $0.properties.isWhitespace || $0 == "\u{FEFF}" }.map { String($0) }
  }

  // MARK: - Pieces

  /// Fullwidth sentence ends need no space after them; Western and Arabic ones do.
  private static let sentenceEnd = try! NSRegularExpression(
    pattern: #"(?:[。！？][」』）】》〉"'”’)\]]*\s*|[.!?…؟]["'”’)\]}»›]*\s+)"#)

  private static func sentences(_ text: String) -> [String] {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    let ns = trimmed as NSString
    var out: [String] = []
    var start = 0
    func add(upTo end: Int) {
      let slice = ns.substring(with: NSRange(location: start, length: end - start))
        .trimmingCharacters(in: .whitespacesAndNewlines)
      if !slice.isEmpty { out.append(slice) }
      start = end
    }
    for match in sentenceEnd.matches(in: trimmed, range: NSRange(location: 0, length: ns.length)) {
      add(upTo: match.range.location + match.range.length)
    }
    if start < ns.length { add(upTo: ns.length) }
    return out
  }

  /// Words, where two characters of an unspaced script count as one.
  private static func wordUnits(_ text: String) -> Int {
    var units = 0
    for word in words(text) {
      let unspaced = word.unicodeScalars.filter(isUnspaced).count
      if unspaced == 0 {
        units += 1
        continue
      }
      let hasOther = word.unicodeScalars.contains { !isUnspaced($0) && !isPunctuationOrSymbol($0) }
      units += (unspaced + 1) / 2 + (hasOther ? 1 : 0)
    }
    return units
  }

  private static func splitSentence(_ sentence: String, maxWords: Int, maxChars: Int) -> [String] {
    var parts: [String] = []
    var bucket: [String] = []
    var units = 0
    var chars = 0
    func flush() {
      if !bucket.isEmpty { parts.append(bucket.joined(separator: " ")) }
      bucket = []
      units = 0
      chars = 0
    }
    for word in words(sentence) {
      let unitCount = wordUnits(word)
      let length = word.utf16.count
      if unitCount > maxWords || length > maxChars {
        flush()
        parts += splitWord(word, maxWords: maxWords, maxChars: maxChars)
        continue
      }
      let added = bucket.isEmpty ? length : length + 1
      if units + unitCount > maxWords || chars + added > maxChars { flush() }
      chars += bucket.isEmpty ? length : length + 1
      units += unitCount
      bucket.append(word)
    }
    flush()
    return parts
  }

  private static func splitWord(_ word: String, maxWords: Int, maxChars: Int) -> [String] {
    let scalars = Array(word.unicodeScalars)
    let step = max(1, scalars.contains(where: isUnspaced) ? min(maxChars, maxWords * 2) : maxChars)
    return stride(from: 0, to: scalars.count, by: step).map { start in
      var slice = String.UnicodeScalarView()
      slice.append(contentsOf: scalars[start..<min(start + step, scalars.count)])
      return String(slice)
    }
  }

  // MARK: - Scripts

  private static func isCJK(_ c: Unicode.Scalar) -> Bool {
    switch c.value {
    case 0x3040...0x30FF, 0x31F0...0x31FF, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF: return true
    default: return false
    }
  }
  private static func isThai(_ c: Unicode.Scalar) -> Bool { (0x0E00...0x0E7F).contains(c.value) }
  private static func isUnspaced(_ c: Unicode.Scalar) -> Bool { isCJK(c) || isThai(c) }
  /// CJK text and its fullwidth punctuation.
  private static func isTightCJK(_ c: Unicode.Scalar) -> Bool {
    isCJK(c) || (0x3000...0x303F).contains(c.value) || (0xFF01...0xFF60).contains(c.value)
  }
  private static func isPunctuationOrSymbol(_ c: Unicode.Scalar) -> Bool {
    switch c.properties.generalCategory {
    case .connectorPunctuation, .dashPunctuation, .openPunctuation, .closePunctuation, .initialPunctuation,
      .finalPunctuation, .otherPunctuation, .mathSymbol, .currencySymbol, .modifierSymbol, .otherSymbol:
      return true
    default: return false
    }
  }
}
