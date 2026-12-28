/// What the home screen asks for while dictation, or its cleanup, can't work yet.
enum HomePrompt: Equatable {
  case addKeyboard
  /// It is added, but has never been opened with Full Access.
  case openKeyboard
  case allowMicrophone
  case downloadSpeech
  /// Polished is on with nothing to clean up with.
  case downloadCleanup

  /// In the order to do them. `hasSpeech` and `hasCleanup` also count a server of the person's own.
  static func missing(
    keyboardAdded: Bool, keyboardOpened: Bool, microphoneAllowed: Bool, hasSpeech: Bool, isPolished: Bool, hasCleanup: Bool
  ) -> [HomePrompt] {
    var prompts: [HomePrompt] = []
    if !keyboardAdded { prompts.append(.addKeyboard) } else if !keyboardOpened { prompts.append(.openKeyboard) }
    if !microphoneAllowed { prompts.append(.allowMicrophone) }
    // One download at a time: without speech to text there is nothing to clean up.
    if !hasSpeech { prompts.append(.downloadSpeech) } else if isPolished, !hasCleanup { prompts.append(.downloadCleanup) }
    return prompts
  }
}
