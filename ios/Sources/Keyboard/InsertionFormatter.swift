import Foundation

// Put together from three sources (see NOTICE):
// - OpenWhispr (https://github.com/OpenWhispr/openwhispr), openwhispr-mobile/plugins/keyboard-extension/ios/
//   KeyboardCapitalization.swift (AutoCapitalization) and KeyboardViewController.swift (insertSmartText), commit
//   41454d8. MIT License, Copyright (c) 2026 Gizmo Labs Inc.
// - ThumbFree (https://github.com/kabrapratik28/ThumbFree), ios/ThumbFreeKit/Sources/TFCore/Text/
//   CursorFormatter.swift, commit ae0468c: the marks, the insertion inside a word and the URL and email fields,
//   rewritten. Apache License 2.0, Copyright 2026 Pratik Kabara.
// - VivaDicta (https://github.com/n0an/VivaDicta), VivaDictaKeyboard/TextInsertionFormatter.swift, commit e729685: the
//   space before text that follows. MIT License, Copyright (c) 2026 Anton Novoselov.

/// The field's own wish for capitals (UITextAutocapitalizationType, without UIKit).
enum AutoCapitalization {
  case none, words, sentences, allCharacters

  /// Whether the next word starts with a capital after `context`, the text before the cursor.
  func capitalizesNext(after context: String?) -> Bool {
    // An opening mark changes nothing: the word after it starts as it would without it.
    if let context, let last = context.last, InsertionFormatter.isOpening(last, after: context.dropLast().last) {
      return capitalizesNext(after: String(context.dropLast()))
    }
    switch self {
    case .none: return false
    case .allCharacters: return true
    case .words: return context?.last?.isWhitespace ?? true
    case .sentences:
      guard let context, let last = context.last, !last.isNewline else { return true }
      // A full stop needs a space after it, as on Apple's keyboard: "e.g." and "github." stay lower-case.
      guard last.isWhitespace else { return false }
      var line = context[...]
      while let end = line.last, end.isWhitespace, !end.isNewline { line.removeLast() }
      // The sentence can end inside quotation marks or brackets.
      while let end = line.last, "\"'”’»)]".contains(end) { line.removeLast() }
      guard let end = line.last else { return true }
      return end.isNewline || ".!?…".contains(end)
    }
  }
}

/// How a dictation joins the text that is already in the field: its spaces and its capitals. It never makes a capital
/// small, since the word may be a name.
enum InsertionFormatter {
  /// The place the text goes in.
  struct Field {
    enum Kind { case text, url, email }
    var kind = Kind.text
    var capitalization = AutoCapitalization.sentences
    /// The text on both sides of the cursor; nil when iOS gives none.
    var before: String?
    var after: String?
  }

  private static let openingMarks: Set<Character> = ["(", "[", "{", "“", "‘", "«", "¿", "¡"]
  private static let closingMarks: Set<Character> = [
    ",", ".", "?", "!", ";", ":", "…", ")", "]", "}", "”", "’", "»",
  ]
  /// What comes right after these belongs to them: "@name", "and/or".
  private static let joiningMarks: Set<Character> = ["@", "#", "/"]

  /// The texts to insert, as one: the field's own text is not up to date between two insertions.
  static func format(_ texts: [String], in field: Field) -> String {
    guard field.kind == .text else {
      return texts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        .joined()
    }
    var result = ""
    for text in texts where !text.isEmpty {
      let before = result.isEmpty ? field.before : result
      // Inside a word no space is added.
      let isInWord = result.isEmpty && isWordPart(field.before?.last) && isWordPart(field.after?.first)
      let space = !isInWord && needsSpace(between: before, and: text) ? " " : ""
      result += space + capitalized(text, after: (before ?? "") + space, field.capitalization)
    }
    if let last = result.last, !last.isWhitespace, !isOpening(last, after: result.dropLast().last),
       !(isWordPart(field.before?.last) && isWordPart(field.after?.first)), startsWord(field.after) {
      result += " "
    }
    return result
  }

  private static func needsSpace(between before: String?, and text: String) -> Bool {
    guard let before, let last = before.last, let first = text.first else { return false }
    return !(last.isWhitespace || first.isWhitespace || closingMarks.contains(first)
      || joins(last, after: before.dropLast().last, to: first) || isOpening(last, after: before.dropLast().last))
  }

  /// Whether `mark` belongs to what comes after it: "@name", "well-known", "$5".
  private static func joins(_ mark: Character, after previous: Character?, to next: Character) -> Bool {
    if mark == "-" { return isWordPart(previous) }
    if mark.isCurrencySymbol { return next.isNumber && !isWordPart(previous) }
    return joiningMarks.contains(mark)
  }

  /// A straight quotation mark opens when nothing, a space or another opening mark is in front of it.
  static func isOpening(_ mark: Character, after previous: Character?) -> Bool {
    if openingMarks.contains(mark) { return true }
    guard mark == "\"" || mark == "'" else { return false }
    return previous.map { $0.isWhitespace || openingMarks.contains($0) } ?? true
  }

  /// Whether a word begins at the start of `text`, with its opening mark if it has one.
  private static func startsWord(_ text: String?) -> Bool {
    guard let text, let first = text.first else { return false }
    if isWordPart(first) || openingMarks.contains(first) { return true }
    // A straight quotation mark with a word behind it opens; with nothing or a space behind it, it closes.
    return "\"'@#".contains(first) && isWordPart(text.dropFirst().first)
  }

  private static func isWordPart(_ character: Character?) -> Bool {
    character.map { $0.isLetter || $0.isNumber } ?? false
  }

  private static func capitalized(_ text: String, after before: String, _ capitalization: AutoCapitalization) -> String {
    switch capitalization {
    case .none: return text
    case .allCharacters: return text.uppercased()
    case .sentences:
      // A text can start with a mark or a new line of its own.
      let start = text.firstIndex { isWordPart($0) } ?? text.endIndex
      guard capitalization.capitalizesNext(after: before + text[..<start]) else { return text }
      return text[..<start] + capitalizedWord(text[start...])
    case .words:
      var result = "", rest = text[...]
      while let start = rest.firstIndex(where: isWordPart) {
        result += rest[..<start]
        let end = rest[start...].firstIndex { $0.isWhitespace } ?? rest.endIndex
        let word = rest[start..<end]
        result += capitalization.capitalizesNext(after: before + result) ? capitalizedWord(word) : String(word)
        rest = rest[end...]
      }
      return result + rest
    }
  }

  /// A word with a capital in it, such as "iPhone", keeps its own spelling.
  private static func capitalizedWord(_ text: Substring) -> String {
    let word = text.prefix { !$0.isWhitespace }
    guard let first = word.first, !word.contains(where: \.isUppercase) else { return String(text) }
    let capital = first.uppercased()
    return (capital.count == 1 ? capital : String(first)) + text.dropFirst()
  }
}
