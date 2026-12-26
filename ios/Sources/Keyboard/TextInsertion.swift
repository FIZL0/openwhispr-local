import Foundation

// The spacing rule is ported from OpenWhispr (https://github.com/OpenWhispr/openwhispr), openwhispr-mobile/plugins/
// keyboard-extension/ios/KeyboardViewController.swift (insertSmartText), commit 41454d8. MIT License, Copyright (c)
// 2026 Gizmo Labs Inc. (see NOTICE).

/// How a dictation joins the text that is already in the field.
enum TextInsertion {
  /// Upstream has only the comma and the period; the text pass can start a text with the others too ("question mark").
  private static let closing: Set<Character> = [",", ".", "?", "!", ";", ":"]

  /// The text to insert, with a space in front when the text before the cursor needs one.
  static func spaced(_ text: String, after context: String?) -> String {
    guard let last = context?.last, let first = text.first else { return text }
    let isApart = last == " " || last.isNewline
    return isApart || first.isNewline || first == " " || closing.contains(first) ? text : " " + text
  }

  /// Several dictations as one text: the field's own text is not up to date between two insertions.
  static func joined(_ texts: [String], after context: String?) -> String {
    texts.reduce("") { $0 + spaced($1, after: $0.isEmpty ? context : $0) }
  }
}
