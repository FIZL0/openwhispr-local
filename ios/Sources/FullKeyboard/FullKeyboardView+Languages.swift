// After Hex (https://github.com/anomalyco/hex), ios/HEXShared/FullKeyboard/View/FullKeyboardView.swift, syncLanguage and
// switchLanguage, and FullKeyboardView+Settings.swift, syncSpatialAutocorrect (commit d4d2827), rewritten for our
// dictation languages. MIT License, Copyright (c) 2026 Christopher Langton. The full notice is in NOTICE.
// Left out: autocorrect in two languages at once, which needs the word lists of both.
import UIKit
import os

extension FullKeyboardView {
  private static let lastKey = "owl.keyboard.keysLanguage"
  private static let log = Logger(subsystem: "OpenWhisprLocal", category: "full-keyboard")

  /// The keys take the dictation language: its letters, long presses, autocorrect and suggestions.
  func syncLanguage() {
    let next = KeysLanguages(
      dictation: host?.fullKeyboardDictationLanguage ?? "", choices: host?.fullKeyboardLanguageChoices ?? [],
      iPhone: Locale.preferredLanguages + UITextInputMode.activeInputModes.compactMap(\.primaryLanguage),
      last: UserDefaults.standard.string(forKey: Self.lastKey))
    if next.followsDictation { UserDefaults.standard.set(next.current, forKey: Self.lastKey) }
    guard next != languages, let language = KeyboardLanguage(rawValue: next.current) else { return }
    let isNew = next.current != languages?.current
    languages = next
    engine.switchesLanguage = next.switches
    plane.spaceLabel = next.switches ? language.shortName : nil
    if isNew { use(language) }
    plane.setNeedsDisplay()
    setNeedsLayout()
  }

  /// A slide on the space bar: the next language, or the one before. Dictation goes along, unless it detects the
  /// language, or is set to one that these keys do not have.
  func switchLanguage(by step: Int) {
    guard let languages, languages.switches else { return }
    let next = languages.switched(by: step)
    selectionFeedback()
    UserDefaults.standard.set(next, forKey: Self.lastKey)
    if languages.followsDictation {
      host?.fullKeyboardPicked(
        language: KeysLanguages.dictation(for: next, choices: host?.fullKeyboardLanguageChoices ?? []))
    }
    syncLanguage()
  }

  private func use(_ language: KeyboardLanguage) {
    // The app one types in spells in this language too.
    inputController?.primaryLanguage = language.inputModeLanguage
    engine.performBatchUpdates {
      engine.language = language
      // Not Hex's settings.typingModel: there German waits for an experiment's switch.
      let words = TypingDecoderModel.bundled(language.rawValue)
      engine.letterOdds = words
      engine.autocorrect.decoder = FullKeyboardSettings().spatialAutocorrect ? words.map { TypingDecoder(model: $0) } : nil
      engine.autocorrect.germanCapitals = language == .german ? GermanCapitals.bundled() : nil
    }
    syncSwipeTyping()
    // The lists of the language before are given back: only the ones in use stay mapped.
    TypingDecoderModel.keepOnly(language.rawValue)
    HexWordList.keepOnly(language.rawValue)
    if language != .german { GermanCapitals.forget() }
    emoji.shown = nil
    if emoji.panel == nil { forgetEmojiLibrary() }
    Self.log.notice("the keys type \(language.rawValue, privacy: .public)")
  }
}
