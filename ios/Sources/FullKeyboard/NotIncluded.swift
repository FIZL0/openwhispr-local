import UIKit

// What Hex's keyboard has and this one leaves out. Hex's files are compiled nearly as they are (`ios/hex-files.txt`), and they name
// these types, so each has a stand-in here: the same shape, and nothing in it. None of the classes can be made, so
// what Hex keeps in a variable of such a type is always nil here, and no call to it ever runs.

// MARK: - Typing logs

@MainActor
final class TypingLogger {
  private init() {}
  func edit(_ op: String, _ fields: [TypingLogField] = []) {}
  func ui(_ action: String, _ fields: [TypingLogField] = []) {}
  func context(_ why: String, force: Bool = false) {}
  func touch(_ phase: TypingLogTouchPhase, id: Int, sample: TypingLogTouchSample, key: KeyboardKey?, under: KeyboardKey? = nil) {}
  func keyboardState(layout: KeyboardLayout, shift: ShiftStateMachine, cause: String) {}
  func suggestionsChanged(_ suggestions: [KeyboardSuggestion]) {}
  static func candidates(_ suggestions: [KeyboardSuggestion]) -> TypingLogValue { .null }
  static func keyID(_ kind: KeyKind) -> String { "" }
}

extension TypingLogTraits {
  static func name(_ type: UIReturnKeyType) -> String { "" }
}

nonisolated enum TypingLogTouchPhase { case began, moved, ended, cancelled }

nonisolated enum TypingLogValue: Sendable {
  case int(Int), number(Double, places: Int), string(String), bool(Bool), null
  case array([TypingLogValue]), object([TypingLogField])
  static func pt(_ value: CGFloat) -> TypingLogValue { .null }
  static func ms(_ value: Double) -> TypingLogValue { .null }
  static func rect(_ rect: CGRect) -> TypingLogValue { .null }
  static func text(_ value: String?) -> TypingLogValue { .null }
  static func strings(_ values: [String]) -> TypingLogValue { .null }
}

nonisolated struct TypingLogField: Sendable {
  init(_ key: String, _ value: TypingLogValue) {}
}

/// Not only for the logs: the keys take their touches as these.
nonisolated struct TypingLogTouchSample: Equatable, Sendable {
  var point: CGPoint
  var timestamp: TimeInterval
  var majorRadius: CGFloat = 0
}

extension TypingLogTouchSample {
  @MainActor
  init(_ touch: UITouch, in view: UIView) {
    self.init(point: touch.location(in: view), timestamp: touch.timestamp, majorRadius: touch.majorRadius)
  }
}

// MARK: - Learn how I type: the journal of typed words, and of where the taps land

@MainActor
final class TypingJournal {
  private init() {}
  static func allows(field: KeyboardFieldKind, target: KeyboardTextTarget) -> Bool { false }
  func record(_ kind: TypingJournalCorrection.Kind, typed: String, final: String, language: String? = nil) {}
  func recordTap(on key: KeyboardKey, at point: CGPoint) {}
  func willErase(word: String?) {}
  func didFinish(word: String?, language: String? = nil) {}
  func typingLearning(for language: KeyboardLanguage) -> TypingLearning { TypingLearning() }
}

nonisolated enum TypingJournalCorrection {
  enum Kind { case picked, keptTyped, autocorrected, undone }
}

nonisolated struct TypingJournalKeyStats {
  var count: Int { 0 }
  var meanOffset: CGVector { .zero }
}

nonisolated struct TypingJournalSettings {
  init(defaults: UserDefaults?) {}
  var isEnabled: Bool { false }
  var erasedAt: TimeInterval { 0 }
}

/// What autocorrect would have learned from the journal: nothing.
nonisolated struct TypingLearning: Equatable, Sendable {
  var typos: [String: String] { [:] }
  var rejected: Set<String> { [] }
  var dictationWords: [String] { [] }
  func apostropheLean(from: String, to: String) -> Double { 0 }

  /// The words that an apostrophe turns into another word ("its"), by their plain letters. As in Hex.
  private static let apostropheWords: Set<String> = ["id", "ill", "hell", "shell", "wed", "lets", "well", "were", "its"]
  static func apostropheKey(_ word: String) -> String? {
    let key = word.lowercased().filter { $0 != "'" && $0 != "’" }
    return apostropheWords.contains(key) ? key : nil
  }
}

@MainActor
final class AdaptiveTouch {
  private init() {}
  var onChange: (() -> Void)?
  var clock: () -> TimeInterval = { 0 }
  static func allows(field: KeyboardFieldKind, target: KeyboardTextTarget) -> Bool { false }
  func offsets(for layout: KeyboardLayout) -> [Character: CGVector] { [:] }
  func beginSession() {}
  func forget() {}
  func typed(_ character: String, down: CGPoint, slid: Bool) {}
  func willDelete(before: String?) {}
  func undone(original: String) {}
  func finish(token: String?, corrected: String? = nil, previousRevised: Bool = false, before: String?) {}
  func picked(token: String, replacement: String, overCorrection: Bool, before: String?) {}
}
