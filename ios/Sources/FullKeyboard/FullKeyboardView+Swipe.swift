// After Hex (https://github.com/anomalyco/hex), ios/HEXShared/FullKeyboard/View/FullKeyboardView+Settings.swift,
// syncSwipeTyping (commit d4d2827). MIT License, Copyright (c) 2026 Christopher Langton. The full notice is in NOTICE.
import UIKit

extension FullKeyboardView {
  /// Swipe typing: a finger that slides over the letters of a word types it. Off with VoiceOver, where a finger that
  /// slides looks for a key.
  func syncSwipeTyping() {
    let settings = FullKeyboardSettings()
    let on = settings.swipeTyping && settings.swipesIn(engine.language) && !UIAccessibility.isVoiceOverRunning
    let model = on ? settings.typingModel(for: engine.language) : nil
    if plane.swipe?.model !== model {
      plane.swipe = model.map { SwipeTyping(engine: engine, model: $0) }
    } else {
      plane.swipe?.syncWords()
    }
  }
}
