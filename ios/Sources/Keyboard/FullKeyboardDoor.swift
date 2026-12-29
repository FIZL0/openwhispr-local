import UIKit

// The dictation keyboard and the full keyboard (FullKeyboard.framework) meet here. build.sh compiles this file into both:
// the keyboard opens the framework by name, and only when the setting is on, so it never links it.

/// The full keyboard, as the dictation keyboard sees it.
@MainActor @objc(OWLFullKeyboardPart) protocol FullKeyboardPart {
  /// Once, before anything else.
  func open(in controller: UIInputViewController, host: FullKeyboardHost) -> UIView
  var preferredHeight: CGFloat { get }
  func appear(words: [String])
  func didAppear()
  func disappear()
  func textDidChange()
  /// A dictation went into the field, or came out of it: not something the keys typed.
  func dictationChangedText()
  /// The dictation strip takes the place of the suggestions and the Dictate key, or gives it back.
  func setStripHidden(_ hidden: Bool)
  /// The dictation language, or the ones offered beside it.
  func languagesChanged()
  func memoryWarning()
}

/// What the full keyboard asks of the dictation keyboard.
@MainActor @objc(OWLFullKeyboardHost) protocol FullKeyboardHost: AnyObject {
  /// Dictate was tapped, or held.
  func fullKeyboardDictates()
  /// The finger that held Dictate lifted.
  func fullKeyboardStopsDictating()
  /// A finger slid off Dictate: the language and the mode.
  func fullKeyboardShowsPickers()
  func fullKeyboardTyped()
  func fullKeyboardHeightChanged()
  /// `DictationLanguage` codes: the one set now, "auto" to detect it, and the ones offered beside it.
  var fullKeyboardDictationLanguage: String { get }
  var fullKeyboardLanguageChoices: [String] { get }
  /// A slide on the space bar went to this language.
  func fullKeyboardPicked(language: String)
}

enum FullKeyboardDoor {
  static let framework = "FullKeyboard"
  static let principalClass = "OWLFullKeyboard"
}
