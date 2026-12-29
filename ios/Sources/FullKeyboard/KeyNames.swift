import Foundation

/// What VoiceOver says for a key of the full keyboard that types a character. A letter or a digit is its own name; VoiceOver
/// may say nothing for a lone punctuation mark, so those are spelled out, with the dictation keyboard's words.
nonisolated enum KeyNames {
  private static let marks: [String: String] = [
    ",": "Comma", ".": "Period", "?": "Question mark", "!": "Exclamation mark", "'": "Apostrophe", "’": "Apostrophe",
    "\u{02BC}": "Apostrophe", "\"": "Quotation mark", "@": "At sign", "#": "Number sign", "-": "Hyphen", "/": "Slash",
    ":": "Colon", ";": "Semicolon", "·": "Middle dot", "(": "Left parenthesis", ")": "Right parenthesis",
    "$": "Dollar sign", "&": "Ampersand", "[": "Left bracket", "]": "Right bracket", "{": "Left brace",
    "}": "Right brace", "%": "Percent sign", "^": "Caret", "*": "Asterisk", "+": "Plus sign", "=": "Equals sign",
    "_": "Underscore", "\\": "Backslash", "|": "Vertical bar", "~": "Tilde", "<": "Less-than sign",
    ">": "Greater-than sign", "€": "Euro sign", "£": "Pound sign", "¥": "Yen sign", "•": "Bullet",
  ]

  /// A suggestion of one letter ("I"): with that alone for a name, VoiceOver describes the button as a picture instead.
  static func suggestion(_ text: String) -> String { text.count == 1 ? "\(text), suggestion" : text }

  static func character(_ text: String) -> String {
    if let name = marks[text] { return name }
    // An accent key ("´") or another mark: its Unicode name, "Acute accent".
    guard text.unicodeScalars.count == 1, let mark = text.unicodeScalars.first,
      !mark.properties.isAlphabetic || mark.properties.generalCategory == .modifierLetter,
      mark.properties.numericType == nil, let name = mark.properties.name
    else { return text }
    return name.prefix(1) + name.dropFirst().lowercased()
  }
}
