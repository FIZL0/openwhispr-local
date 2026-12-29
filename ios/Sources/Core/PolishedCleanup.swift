/// Where the text of a take is cleaned up when the dictation keyboard recorded it with the app closed, in Polished.
enum PolishedCleanup: String, CaseIterable, Sendable {
  /// By Apple's model, in the keyboard.
  case inKeyboard
  /// By Text Edit: the keyboard opens the app for it.
  case inApp

  /// What holds until the person picks. Without Apple Intelligence the keyboard could only insert the raw text.
  static func standard(hasAppleModel: Bool, hasTextEdit: Bool) -> PolishedCleanup {
    !hasAppleModel && hasTextEdit ? .inApp : .inKeyboard
  }
}
