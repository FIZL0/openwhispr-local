import UIKit

extension Bundle {
  /// The framework's own bundle, which has the word lists.
  nonisolated static let fullKeyboard = Bundle(for: FullKeyboardPrincipal.self)
}

/// What the dictation keyboard finds in this framework (FullKeyboardDoor.swift).
@objc(OWLFullKeyboard) final class FullKeyboardPrincipal: NSObject, FullKeyboardPart {
  private var keys: FullKeyboardView?

  func open(in controller: UIInputViewController, host: FullKeyboardHost) -> UIView {
    let view = FullKeyboardView(controller: controller, host: host)
    keys = view
    return view
  }

  var preferredHeight: CGFloat { keys?.preferredHeight ?? 0 }
  func appear(words: [String]) { keys?.appear(words: words) }
  func didAppear() { keys?.didAppear() }
  func disappear() { keys?.disappear() }
  func textDidChange() { keys?.textDidChange() }
  func dictationChangedText() { keys?.dictationChangedText() }
  func setStripHidden(_ hidden: Bool) { keys?.setStripHidden(hidden) }
  func languagesChanged() { keys?.syncLanguage() }
  func memoryWarning() { keys?.memoryWarning() }
}
