import Foundation

/// The languages of the full keyboard's keys: which there are, which one types now, and which dictation language each
/// is. The keys follow the dictation language. While that is Auto-detect, or one they have no words for, they stay on
/// the language they had last. It holds no UIKit, so ios/tests/KeysLanguagesTests.swift runs it on Linux.
struct KeysLanguages: Equatable {
  /// The languages with word lists in the framework (`hex_words` in build.sh), in the order a slide goes through them.
  static let withWords = ["en", "nb", "es", "de", "it", "fr", "pt", "pl"]

  /// The ones a slide on the space bar goes through.
  let codes: [String]
  let current: String
  /// The dictation language is the keys' language, so a slide changes it too.
  let followsDictation: Bool

  /// `dictation` and `choices` are `DictationLanguage` codes: the one set now, and the ones offered beside it. `iPhone`
  /// has the iPhone's own languages, best first. `last` is what the keys typed last.
  init(dictation: String, choices: [String], iPhone: [String], last: String?) {
    let followed = Self.code(for: dictation)
    let own = iPhone.compactMap(Self.code)
    var known = Set(choices.compactMap(Self.code) + own)
    let current = followed ?? last.flatMap { known.contains($0) ? $0 : nil } ?? own.first ?? "en"
    known.insert(current)
    self.current = current
    codes = Self.withWords.filter(known.contains)
    followsDictation = followed != nil
  }

  /// Two or more: the space bar names the language, and a slide on it switches.
  var switches: Bool { codes.count > 1 }

  /// `step` 1 is the next language, -1 the one before, round the list.
  func switched(by step: Int) -> String {
    guard let index = codes.firstIndex(of: current) else { return current }
    return codes[((index + step) % codes.count + codes.count) % codes.count]
  }

  /// The keys' language for "de-CH", "no" or "en-GB"; nil when there are no words for it.
  static func code(for identifier: String) -> String? {
    let language = identifier.lowercased().prefix { $0 != "-" && $0 != "_" }
    let code = ["no", "nn"].contains(language) ? "nb" : String(language)
    return withWords.contains(code) ? code : nil
  }

  /// The dictation language for the keys' `code`: the person's own English where they have one.
  static func dictation(for code: String, choices: [String]) -> String {
    choices.first { self.code(for: $0) == code } ?? ["en": "en-US", "nb": "no"][code] ?? code
  }
}
