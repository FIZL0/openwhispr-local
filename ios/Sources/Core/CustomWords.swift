import Foundation

// Ported, with changes, from Handy (https://github.com/cjpais/Handy), src-tauri/src/audio_toolkit/text.rs
// (apply_custom_words and its helpers), commit cbde284. MIT License, Copyright (c) 2025 CJ Pais.
// The guards against changing ordinary words follow ThumbFree (https://github.com/kabrapratik28/ThumbFree),
// ios/ThumbFreeKit/Sources/TFCore/Text/CustomWords*.swift, commit ae0468c. Apache License 2.0, Copyright 2026 Pratik
// Kabara. Changed: rewritten for this app. (See NOTICE.)

/// Writes the names and terms of the person's word list as they spelled them, also when speech to text split or
/// misheard them: "chat gpt" gives ChatGPT, "kubernetis" gives Kubernetes. Everything else stays as it was.
struct CustomWords {
  /// A near miss needs a score (edits over the longer length, times 0.3 when both sound alike) under this.
  static let threshold = 0.18
  private static let soundsAlike = 0.3
  private static let maxEdits = 2
  /// Words in a row that may be one entry. Letters said one by one count as one word: "chat G P T" is two.
  private static let maxWindow = 3
  private static let maxSpelledWindow = 7

  /// An entry of these alone ("IT", "US") would change every "it" and "us", so only the cleanup prompt gets it. Common
  /// words with one of these among them are not joined into a name either: "can I phone you" is not iPhone.
  private static let functionWords = Set(
    """
    i you he she it we they me him her us them my your his its our their this that these those who which what a an the \
    about after against around at before between by down during for from in into of off on onto out over through to \
    under until up with within without and or but nor so yet if because though while as than am is are was were be been \
    being have has had do does did can could will would shall should may might must zero one two three four five six \
    seven eight nine ten
    """.split(separator: " ").map(String.init))

  private struct Entry {
    let text: String
    /// Marks at the ends that belong to the spelling: the "." of ".NET", the "#" of "C#".
    let lead: String
    let core: String
    let trail: String
    let wordKeys: [String]
    let hasCapitals: Bool

    init(_ text: String) {
      self.text = text
      (lead, core, trail) = CustomWords.parts(Substring(text))
      wordKeys = core.split(whereSeparator: \.isWhitespace).map { CustomWords.key(String($0)) }.filter { !$0.isEmpty }
      hasCapitals = core.contains(where: \.isUppercase)
    }
  }

  /// A key a near miss may match.
  private struct Sound {
    let key: [UInt8]
    let code: String?
    let digits: [UInt8]
    init(_ key: String) {
      self.key = Array(key.utf8)
      code = CustomWords.soundex(self.key)
      digits = self.key.filter { $0 < 0x3A }
    }
  }

  private struct Word {
    let range: Range<String.Index>
    let prefix: String
    let core: String
    let suffix: String
    /// "'s" at the end of the core, which a match keeps.
    let possessive: String
    let key: String
    let isCommon: Bool
    /// Whether it is letters and digits with at most hyphens or apostrophes between them, not a web address or a path.
    let isPlain: Bool
    let startsLine: Bool
  }

  private var entries: [Entry] = []
  private var exact: [String: [Int]] = [:]
  private var near: [(sound: Sound, entry: Int)] = []

  /// `exactOnly` leaves out near misses. The guards against those know only English, so other languages need it.
  init(_ words: [String], exactOnly: Bool = false) {
    for word in words {
      let entry = Entry(word.trimmingCharacters(in: .whitespacesAndNewlines))
      let key = Self.key(entry.text)
      // One letter ("C#") says too little to go by.
      if key.count < 2 || Self.functionWords.contains(key) { continue }
      var keys = [key]
      let spoken = Self.key(entry.text.replacingOccurrences(of: "&", with: " and "))
      if spoken != key { keys.append(spoken) }
      for k in keys { exact[k, default: []].append(entries.count) }
      let isASCII = key.utf8.allSatisfy { $0 < 0x80 }
      if !exactOnly, isASCII, key.count >= 4 { near += keys.map { (Sound($0), entries.count) } }
      entries.append(entry)
    }
  }

  func apply(_ text: String) -> String {
    if entries.isEmpty { return text }
    let words = Self.split(text)
    var output = ""
    var copied = text.startIndex
    var i = 0
    while i < words.count {
      guard let (count, replacement) = best(words[i...].prefix(Self.maxSpelledWindow)) else { i += 1; continue }
      output += text[copied..<words[i].range.lowerBound] + replacement
      copied = words[i + count - 1].range.upperBound
      i += count
    }
    return output + text[copied...]
  }

  // MARK: - Matching

  /// The closest match of the next 1 to `maxWindow` words; a tie goes to the longer run.
  private func best(_ next: ArraySlice<Word>) -> (count: Int, replacement: String)? {
    var best: (count: Int, score: Double, replacement: String)?
    for count in stride(from: next.count, through: 1, by: -1) {
      let window = Array(next.prefix(count))
      let spelled = zip(window, window.dropFirst()).filter { $0.key.count == 1 && $1.key.count == 1 }.count
      if count - spelled > Self.maxWindow { continue }
      // Never across punctuation or a line break: in "chat, gpt" the comma ends the run.
      let isWhole = zip(window, window.dropFirst()).allSatisfy {
        $0.suffix.isEmpty && $0.possessive.isEmpty && $1.prefix.isEmpty && !$1.startsLine
      }
      guard isWhole, let match = match(window), match.score < best?.score ?? 1 else { continue }
      best = (count, match.score, match.replacement)
    }
    return best.map { ($0.count, $0.replacement) }
  }

  private func match(_ window: [Word]) -> (score: Double, replacement: String)? {
    let keys = window.map(\.key)
    let key = keys.joined()
    if key.isEmpty { return nil }
    if let entry = exactEntry(key, window, keys) { return (0, render(entry, window)) }
    // A plural keeps its s: "gpus" gives GPUs.
    let last = window[window.count - 1]
    if !last.isCommon, last.possessive.isEmpty, key.count > 2, key.hasSuffix("s"),
      let entry = exactEntry(String(key.dropLast()), window, keys.dropLast() + [String(keys[keys.count - 1].dropLast())])
    {
      return (0, render(entry, window, plural: String(last.core.suffix(1))))
    }
    guard let (entry, score) = nearEntry(window, key) else { return nil }
    return (score, render(entry, window))
  }

  private func exactEntry(_ key: String, _ window: [Word], _ keys: [String]) -> Entry? {
    let allCommon = window.allSatisfy(\.isCommon)
    let isPhrase = window.count > 1 && allCommon && keys.contains(where: Self.functionWords.contains)
    return exact[key]?.lazy.map { entries[$0] }.first { entry in
      if isPhrase && entry.wordKeys.count == 1 { return false }
      // "a safety net" is not .NET, unless the text has the marks too.
      if allCommon && !(window[0].prefix.hasSuffix(entry.lead) && window[window.count - 1].suffix.hasPrefix(entry.trail)) {
        return false
      }
      return fits(entry, keys)
    }
  }

  /// Joining words never makes as many or more of them, unless only their spelling changes.
  private func fits(_ entry: Entry, _ keys: [String]) -> Bool {
    keys.count == 1 || entry.wordKeys.count < keys.count || entry.wordKeys == keys
  }

  private func nearEntry(_ window: [Word], _ key: String) -> (Entry, Double)? {
    // A run of common words is what the person said, not a misheard name.
    if key.utf8.count > 50 || !key.utf8.allSatisfy({ $0 < 0x80 }) { return nil }
    if window.allSatisfy(\.isCommon) || !window.allSatisfy(\.isPlain) { return nil }
    let sound = Sound(key)
    let shorter = window.count == 1 ? [] : [window.dropFirst(), window.dropLast()].map { Sound($0.map(\.key).joined()) }
    var best: (Entry, Double)?
    for (target, index) in near {
      guard let score = Self.score(sound, target), score < best?.1 ?? Self.threshold else { continue }
      let entry = entries[index]
      if window.count > 1 && entry.wordKeys.count >= window.count { continue }
      // "b zendesk" must not lose its "b": Zendesk matches at least as well without it.
      if shorter.contains(where: { (Self.score($0, target) ?? 1) <= score }) { continue }
      best = (entry, score)
    }
    return best
  }

  private static func score(_ a: Sound, _ b: Sound) -> Double? {
    let longest = max(a.key.count, b.key.count)
    // "iPhone 14" is not a misheard "iPhone 15".
    if abs(a.key.count - b.key.count) > maxEdits || a.digits != b.digits { return nil }
    let alike = a.code != nil && a.code == b.code
    let edits = levenshtein(a.key, b.key)
    // Soundex keeps so little of a word that alone it would let "hawks" be Haiku.
    if edits > (longest <= 5 ? 1 : maxEdits) { return nil }
    return Double(edits) / Double(longest) * (alike ? soundsAlike : 1)
  }

  // MARK: - Writing

  /// The entry between the marks around the words it replaces. An entry with capitals of its own is written exactly as
  /// the person spelled it; one without takes the shape of the words: Capitalised or ALL CAPS.
  private func render(_ entry: Entry, _ window: [Word], plural: String = "") -> String {
    let first = window[0]
    let last = window[window.count - 1]
    var core = entry.core
    if !entry.hasCapitals {
      let letters = window.map(\.core).joined().filter(\.isLetter)
      if letters.count > 1, letters.allSatisfy(\.isUppercase) {
        core = core.uppercased()
      } else if letters.first?.isUppercase == true {
        core = core.prefix(1).uppercased() + core.dropFirst()
      }
    }
    // Marks the text already has are not written twice: "C#." stays "C#.", "the U.S." keeps one full stop.
    let before = first.prefix.dropLast(Self.sharedEnd(entry.lead, first.prefix))
    let after = last.suffix.dropFirst(Self.sharedStart(entry.trail, last.suffix))
    return "\(before)\(entry.lead)\(core)\(plural)\(entry.trail)\(last.possessive)\(after)"
  }

  private static func sharedEnd(_ a: String, _ b: String) -> Int {
    (0...min(a.count, b.count)).last { a.suffix($0) == b.suffix($0) } ?? 0
  }

  private static func sharedStart(_ a: String, _ b: String) -> Int {
    (0...min(a.count, b.count)).last { a.prefix($0) == b.prefix($0) } ?? 0
  }

  // MARK: - Words and keys

  /// What is compared: the letters and digits, lowercased.
  static func key(_ word: String) -> String { String(word.lowercased().filter(isAlphanumeric)) }

  private static func isAlphanumeric(_ c: Character) -> Bool { c.isLetter || c.isNumber }

  private static func parts(_ word: Substring) -> (String, String, String) {
    guard let first = word.firstIndex(where: isAlphanumeric), let last = word.lastIndex(where: isAlphanumeric) else {
      return (String(word), "", "")
    }
    return (String(word[..<first]), String(word[first...last]), String(word[word.index(after: last)...]))
  }

  private static func split(_ text: String) -> [Word] {
    var words: [Word] = []
    var end = text.startIndex
    var startsLine = true
    while let start = text[end...].firstIndex(where: { !$0.isWhitespace }) {
      if text[end..<start].contains(where: \.isNewline) { startsLine = true }
      end = text[start...].firstIndex(where: \.isWhitespace) ?? text.endIndex
      let (prefix, core, suffix) = parts(text[start..<end])
      let owned = core.count > 2 && ["'s", "’s"].contains(core.suffix(2).lowercased())
      let stem = owned ? String(core.dropLast(2)) : core
      let key = key(stem)
      words.append(
        Word(
          range: start..<end, prefix: prefix, core: stem, suffix: suffix, possessive: owned ? String(core.suffix(2)) : "",
          key: key, isCommon: CommonWords.contains(key) || CommonWords.contains(Self.key(core)),
          isPlain: stem.allSatisfy { isAlphanumeric($0) || "-'’".contains($0) }, startsLine: startsLine))
      startsLine = false
    }
    return words
  }

  // MARK: - Distance and sound

  static func levenshtein(_ a: [UInt8], _ b: [UInt8]) -> Int {
    var row = Array(0...b.count)
    for (i, x) in a.enumerated() {
      var diagonal = row[0]
      row[0] = i + 1
      for (j, y) in b.enumerated() {
        let cost = min(diagonal + (x == y ? 0 : 1), row[j] + 1, row[j + 1] + 1)
        diagonal = row[j + 1]
        row[j + 1] = cost
      }
    }
    return row[b.count]
  }

  /// The Soundex code of a lowercase key; nil unless it is five or more letters, as shorter words sound alike too often.
  static func soundex(_ key: [UInt8]) -> String? {
    guard key.count >= 5, key.allSatisfy({ (0x61...0x7A).contains($0) }) else { return nil }
    //                           abcdefghijklmnopqrstuvwxyz   0: a vowel, 9: h and w, which don't part equal sounds
    let codes = Array("01230129022455012623010202".utf8)
    func code(_ letter: UInt8) -> UInt8 { letter == 0x68 || letter == 0x77 ? 0x39 : codes[Int(letter - 0x61)] }
    var out = [key[0]]
    var previous = code(key[0])
    for letter in key.dropFirst() where out.count < 4 {
      let next = code(letter)
      if next == 0x39 { continue }
      if next != 0x30, next != previous { out.append(next) }
      previous = next
    }
    while out.count < 4 { out.append(0x30) }
    return String(decoding: out, as: UTF8.self)
  }
}
