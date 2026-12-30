import Foundation

/// Where the text of a take is cleaned up when the dictation keyboard recorded it with the app closed, in Polished.
enum PolishedCleanup: String, CaseIterable, Sendable {
  /// In the keyboard: by Text Edit 0.8B where it is there and fits (`TextEditInKeyboard`), else by Apple's model.
  case inKeyboard
  /// By Text Edit: the keyboard opens the app for it.
  case inApp

  /// What holds until the person picks. With no model of its own the keyboard could only insert the raw text.
  static func standard(hasAppleModel: Bool, hasTextEdit: Bool, hasTextEditInKeyboard: Bool) -> PolishedCleanup {
    !hasAppleModel && hasTextEdit && !hasTextEditInKeyboard ? .inApp : .inKeyboard
  }
}

/// The Text Edit model that fits in the dictation keyboard, and the room it takes there
/// (docs/research/text-edit-in-keyboard.md).
enum TextEditInKeyboard {
  static let model = CleanupModel.textEdit08B
  static let megabyte = 1_048_576
  static let contextSize = 1024
  static let batchSize = 16
  /// What the keyboard's memory rises by, from the load to the end of the cleanup: 96 MB on the iPhone 15 Pro.
  static let rise = 98 * megabyte
  /// Left free above that. iOS ends a keyboard that reaches its limit.
  static let margin = 16 * megabyte
  /// The keyboard itself, with Ribbon 1 and Metal let go of.
  static let keyboard = 34 * megabyte

  /// `available`: what iOS still lets the keyboard use; 0 when it sets no limit.
  static func hasRoom(available: Int) -> Bool { available == 0 || available >= rise + margin }

  /// The last part of the rise: the context, once the model is loaded.
  static let contextRise = 40 * megabyte
  /// How long that waits for memory that is on its way back. After it the margin has to do.
  static let longestWait: TimeInterval = 3

  static func hasRoomForContext(available: Int, waited: TimeInterval) -> Bool {
    available == 0 || available >= contextRise + (waited < longestWait ? 35 * megabyte : margin)
  }

  /// Whether a memory warning ends the cleanup.
  static func mustStop(available: Int) -> Bool { available != 0 && available < margin }

  /// Whether a keyboard with this limit can ever have the room. 0: it is not known yet.
  static func fits(limit: Int) -> Bool { limit >= keyboard + rise + margin }

  /// The limit iOS set the dictation keyboard when it was last open: only the keyboard can ask, and Settings shows
  /// what comes of it.
  static func limit(in defaults: UserDefaults) -> Int { defaults.integer(forKey: limitKey) }
  static func note(limit: Int, in defaults: UserDefaults) { defaults.set(limit, forKey: limitKey) }
  private static let limitKey = "owl.keyboard.memoryLimit"
}
