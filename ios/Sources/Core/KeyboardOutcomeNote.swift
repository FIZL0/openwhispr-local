import Foundation

/// What became of the newest dictation that the keyboard recorded itself in Polished, cleaned up there or by the app. The setup's try-it step reads it:
/// the text it sees come in does not say whether it was cleaned up. It never holds the text.
struct KeyboardOutcomeNote: Codable, Equatable, Sendable {
  let dictation: UUID
  let mode: DictationMode
  let notes: [DictationNote]

  private static let key = "owl.keyboard.outcome"

  /// Before the text goes in the field: the app looks as soon as it sees the text.
  func save(in defaults: UserDefaults) {
    defaults.set(try? JSONEncoder().encode(self), forKey: Self.key)
    defaults.synchronize()
  }

  static func about(_ dictation: UUID, in defaults: UserDefaults) -> KeyboardOutcomeNote? {
    guard let data = defaults.data(forKey: key), let note = try? JSONDecoder().decode(Self.self, from: data),
      note.dictation == dictation
    else { return nil }
    return note
  }
}
