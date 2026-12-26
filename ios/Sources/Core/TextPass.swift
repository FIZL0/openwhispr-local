import Foundation

// Parts of this file are ported, with changes, from (see NOTICE):
// - Hex (https://github.com/kitlangton/Hex), HexCore/Sources/HexCore/Models/WordRemapping.swift and WordRemoval.swift,
//   commit 3e30072. MIT License, Copyright (c) 2025 Kit Langton. (WordRemapping, WordRemoval and their appliers)
// - Handy (https://github.com/cjpais/Handy), src-tauri/src/audio_toolkit/text.rs, commit cbde284. MIT License,
//   Copyright (c) 2025 CJ Pais. (Fillers and Stutters)

/// The fixed rules a transcript goes through before it is inserted (Raw) or cleaned up (Polished): spoken punctuation,
/// the person's word list, filler words, stutters. The same text always gives the same result, and nothing here fails.
struct TextPass: Sendable {
  /// A `DictationLanguage` code. "auto" counts as unknown: rules that need to know the language stay off.
  var language = DictationLanguage.auto
  /// The word list from Settings.
  var words: [String] = []
  var removals: [WordRemoval] = []
  var remappings: [WordRemapping] = []

  /// `readsMarks` false leaves "question mark" and "new line" as words, for a cleanup model that reads them itself.
  /// Gives the text back as it was when the rules would leave nothing of it (a lone "Hmm."): no dictation gets lost.
  func apply(_ raw: String, readsMarks: Bool = true) -> String {
    let code = Self.baseCode(language)
    let isEnglish = code == "en"
    let maybeEnglish = isEnglish || code == nil
    var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if maybeEnglish && readsMarks { text = SpokenPunctuation.apply(text) }
    text = WordRemovalApplier.apply(text, removals: removals)
    text = WordRemappingApplier.apply(text, remappings: remappings)
    text = CustomWords(words, exactOnly: !maybeEnglish).apply(text)
    text = Fillers.remove(text, language: code, keeping: words)
    text = Stutters.collapse(text)
    text = text.replacingMatches(of: "[ \t]{2,}", with: " ").trimmingCharacters(in: CharacterSet(charactersIn: " \t"))
    return text.isEmpty ? raw : text
  }

  /// "pt-BR" gives "pt"; nil when the language is not known.
  static func baseCode(_ language: String) -> String? {
    let code = language.lowercased().prefix { $0 != "-" && $0 != "_" }
    return code.isEmpty || code == DictationLanguage.auto ? nil : String(code)
  }
}

extension String {
  fileprivate func replacingMatches(of pattern: String, with template: String) -> String {
    replacingOccurrences(of: pattern, with: template, options: .regularExpression)
  }
}

// MARK: - Spoken punctuation

/// "how are you question mark new line" gives "how are you?" and a line break. Only names that are rarely meant as
/// words are read as marks: "period", "colon" and "dash" stay, because "the trial period" must.
enum SpokenPunctuation {
  private static let marks = [
    "comma": ",", "full stop": ".", "question mark": "?", "exclamation mark": "!", "exclamation point": "!",
    "semicolon": ";", "semi colon": ";", "new line": "\n", "newline": "\n", "new paragraph": "\n\n",
  ]

  /// After one of these the name is meant as a word: "add a new line", "the Oxford comma", "a brand new line".
  private static let literalAfter: Set<String> = [
    "a", "an", "the", "each", "every", "another", "my", "your", "his", "its", "our", "their", "of", "per", "extra",
    "missing", "trailing", "leading", "oxford", "serial", "single", "double", "brand", "whole", "entire", "entirely",
    "word", "words",
  ]
  /// So too before one of these: "comma separated", "a line of", "new line character".
  private static let literalBefore: Set<String> = [
    "of", "separated", "delimited", "splice", "splices", "character", "characters", "key", "keys", "symbol", "manager",
    "managers", "item", "items",
  ]

  private static let pattern: NSRegularExpression = {
    let names = marks.keys.sorted { $0.count > $1.count }.map { $0.replacingOccurrences(of: " ", with: "[ \\t]+") }
    // Around the name: the word before it, the comma or full stop speech to text put after it, the word that follows.
    return try! NSRegularExpression(
      pattern: "(?:(?<![\\w'’-])([\\w'’-]+)[ \\t]+)?(?<![\\w'’-])(\(names.joined(separator: "|")))(?![\\w'’-])"
        + "(?:[ \\t]+(?=([\\w'’-]+))|[,.]?[ \\t]*)",
      options: .caseInsensitive)
  }()

  static func apply(_ text: String) -> String {
    var kept = ""
    var owesCapital = false
    var from = text.startIndex
    func keep(_ part: Substring) {
      guard owesCapital, let first = part.firstIndex(where: { $0.isLetter || $0.isNumber }) else { kept += part; return }
      owesCapital = false
      kept += part[..<first] + part[first].uppercased() + part[part.index(after: first)...]
    }
    while let match = pattern.firstMatch(in: text, range: NSRange(from..<text.endIndex, in: text)) {
      func group(_ i: Int) -> Substring? { Range(match.range(at: i), in: text).map { text[$0] } }
      guard let whole = Range(match.range, in: text), let name = group(2),
        let mark = marks[name.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")]
      else { break }
      if let before = group(1)?.lowercased(),
        literalAfter.contains(before) || before.hasSuffix("'s") || before.hasSuffix("’s")
          || ["this", "that"].contains(before) && mark != "?"
      {
        keep(text[from..<name.endIndex])
        from = name.endIndex
        continue
      }
      if let after = group(3), literalBefore.contains(after.lowercased()) {
        keep(text[from..<name.endIndex])
        from = name.endIndex
        continue
      }
      keep(text[from..<name.startIndex])
      while kept.last == " " || kept.last == "\t" { kept.removeLast() }
      if mark.first == "\n" {
        kept += mark
      } else {
        // Speech to text may have heard the pause as well: "How are you, question mark."
        if kept.last == "," || (kept.last == "." && !kept.hasSuffix("..")) { kept.removeLast() }
        if !kept.hasSuffix(mark) { kept += mark }
        if whole.upperBound < text.endIndex { kept += " " }
      }
      owesCapital = mark != "," && mark != ";"
      from = whole.upperBound
    }
    keep(text[from...])
    // A mark right before a line break leaves its space behind.
    return kept.replacingMatches(of: "[ \t]+\n", with: "\n")
  }
}

// MARK: - Words the person replaces or removes (Hex)

struct WordRemapping: Codable, Equatable, Identifiable, Sendable {
  var id = UUID()
  var isEnabled = true
  var match: String
  /// `\n`, `\t`, `\r` and `\\` in it become a line break, a tab, a return and a backslash.
  var replacement: String
}

enum WordRemappingApplier {
  static func apply(_ text: String, remappings: [WordRemapping]) -> String {
    var output = text
    for remapping in remappings where remapping.isEnabled {
      let trimmed = remapping.match.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !trimmed.isEmpty else { continue }
      output = output.replacingOccurrences(
        of: "(?<!\\w)\(NSRegularExpression.escapedPattern(for: trimmed))(?!\\w)",
        with: NSRegularExpression.escapedTemplate(for: processEscapeSequences(remapping.replacement)),
        options: [.regularExpression, .caseInsensitive])
    }
    return output
  }

  private static func processEscapeSequences(_ string: String) -> String {
    let placeholder = "\u{0000}"
    return string
      .replacingOccurrences(of: "\\\\", with: placeholder)
      .replacingOccurrences(of: "\\n", with: "\n")
      .replacingOccurrences(of: "\\t", with: "\t")
      .replacingOccurrences(of: "\\r", with: "\r")
      .replacingOccurrences(of: placeholder, with: "\\")
  }
}

struct WordRemoval: Codable, Equatable, Identifiable, Sendable {
  var id = UUID()
  var isEnabled = true
  /// A regular expression that has to match whole words. One that is not valid is skipped.
  var pattern: String
}

enum WordRemovalApplier {
  static func apply(_ text: String, removals: [WordRemoval]) -> String {
    var output = text
    for removal in removals where removal.isEnabled {
      let trimmed = removal.pattern.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !trimmed.isEmpty,
        let regex = try? NSRegularExpression(pattern: "(?<!\\w)(?:\(trimmed))(?!\\w)", options: .caseInsensitive)
      else { continue }
      output = regex.stringByReplacingMatches(
        in: output, range: NSRange(output.startIndex..., in: output), withTemplate: "")
    }
    return output == text ? text : cleanup(output)
  }

  /// Closes the gaps removed words leave. Unlike Hex's, it touches only marks that stand alone, so ".NET" and "..."
  /// stay, and it keeps line breaks at the ends (a spoken "new line").
  static func cleanup(_ text: String) -> String {
    text
      .replacingMatches(of: "[ \t]{2,}", with: " ")
      .replacingMatches(of: "([,.!?;:])(?:[ \t]+\\1)+(?=\\s|$)", with: "$1")
      .replacingMatches(of: "[ \t]+([,.])(?=\\s|$)", with: "$1")
      .replacingMatches(of: "(?m)^[ \t]*[,.!?;:]+(?=\\s|$)[ \t]*", with: "")
      .replacingMatches(of: "[ \t]+\n", with: "\n")
      .replacingMatches(of: "\n[ \t]+", with: "\n")
      .trimmingCharacters(in: CharacterSet(charactersIn: " \t"))
  }
}

// MARK: - Filler words and stutters (Handy)

enum Fillers {
  /// No word in any language, so they go whatever the language is.
  private static let universal = [
    "uh", "uhm", "umm", "uhh", "uhhh", "ehh", "ehm", "ahm", "hmm", "hm", "mmm", "хм", "ммм",
  ]
  /// Words elsewhere (Portuguese and German "um"), so they go only when the language is known.
  private static let gated = ["en": ["um", "ah", "eh"], "de": ["äh", "ähm"], "fr": ["euh"]]

  /// `language`: a two-letter code, or nil when it is not known. A filler that is in the person's word list stays.
  static func remove(_ text: String, language: String?, keeping words: [String] = []) -> String {
    let kept = Set(words.map(CustomWords.key))
    let fillers = (universal + (language.flatMap { gated[$0] } ?? [])).filter { !kept.contains($0) }
    // Not inside "uh-huh", and "ah", "hm" and "um" not as a unit after a number ("5 Ah").
    let regex = try! NSRegularExpression(
      pattern: "(?<![\\w'’-])(?!(?<=\\d[ \\t])(?:ah|hm|um)\\b)(?:\(fillers.joined(separator: "|")))(?![\\w'’-])(?:\\.{2,}|[,.…])?",
      options: .caseInsensitive)
    let matches = regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
    if matches.isEmpty { return text }

    var output = ""
    var from = text.startIndex
    var owesCapital = false
    // A capitalised filler that opened a sentence hands its capital on: "Um, so I think" gives "So I think".
    func keep(_ part: Substring) {
      guard owesCapital, let first = part.firstIndex(where: { $0.isLetter || $0.isNumber }) else { output += part; return }
      owesCapital = false
      output += part[..<first] + part[first].uppercased() + part[part.index(after: first)...]
    }
    for match in matches {
      guard let range = Range(match.range, in: text) else { continue }
      keep(text[from..<range.lowerBound])
      if text[range].first?.isUppercase == true, opensSentence(output) { owesCapital = true }
      from = range.upperBound
      // The full stop after a filler still ends the sentence: "Let's go, um." gives "Let's go."
      let next = text[from...].first { $0 != " " && $0 != "\t" }
      if text[range].last == ".", !opensSentence(output), next.map({ $0.isNewline || $0.isUppercase }) ?? true {
        while let last = output.last, last == " " || last == "\t" || last == "," { output.removeLast() }
        output += "."
      } else if let next = text[from...].first, "?!;:".contains(next) {
        while let last = output.last, last == " " || last == "," { output.removeLast() }
      }
    }
    keep(text[from...])
    return WordRemovalApplier.cleanup(output)
  }

  private static func opensSentence(_ kept: String) -> Bool {
    guard let last = kept.last(where: { $0 != " " && $0 != "\t" }) else { return true }
    return last.isNewline || ".!?…".contains(last)
  }
}

enum Stutters {
  /// Said three times in a row these are a number ("nine nine nine"), not a stutter.
  private static let digits = "zero|oh|one|two|three|four|five|six|seven|eight|nine"
  private static let pattern =
    "(?<![^\\s])(?!(?:\(digits))\\b)([\\p{L}\\p{M}]+)(?:[ \\t]+\\1){2,}(?![\\w'’-])"

  /// A word said three or more times in a row is kept once: "I I I think" gives "I think". Twice may be meant.
  static func collapse(_ text: String) -> String {
    text.replacingOccurrences(of: pattern, with: "$1", options: [.regularExpression, .caseInsensitive])
  }
}
