// After Hex (https://github.com/anomalyco/hex), ios/HEXKeyboard/KeyboardInputView.swift, and loadView in its
// KeyboardViewController.swift (commit d4d2827). MIT License, Copyright (c) 2026 Christopher Langton. The full notice is
// in NOTICE.
import UIKit

/// The keyboard's root view, which lets keys click: `UIDevice.playInputClick()` is silent unless the root view, not one
/// inside it, adopts `UIInputViewAudioFeedback`. iOS plays the click or not, as Keyboard Feedback in its Settings says.
/// Only the full keyboard's keys ask for one.
final class KeyboardInputView: UIInputView, UIInputViewAudioFeedback {
  var enableInputClicksWhenVisible: Bool { true }

  /// In place of the root view that iOS made, and set up as that one was.
  convenience init(replacing system: UIInputView?) {
    self.init(frame: system?.frame ?? .zero, inputViewStyle: system?.inputViewStyle ?? .keyboard)
    allowsSelfSizing = system?.allowsSelfSizing ?? false
    autoresizingMask = system?.autoresizingMask ?? []
    translatesAutoresizingMaskIntoConstraints = system?.translatesAutoresizingMaskIntoConstraints ?? true
  }
}
