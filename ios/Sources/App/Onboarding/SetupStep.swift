import Foundation

/// The steps of the setup, one full screen each, in this order.
enum SetupStep: Equatable, CaseIterable {
  /// What the app is, and the one button that downloads both models.
  case welcome
  case microphone
  case keyboard
  /// A dictation in a field of the app itself.
  case tryIt

  /// What is done already. The step comes from this alone, so a restart goes on where the person was.
  struct Facts: Equatable {
    /// Every model is here, or its download was started.
    var hasAskedForModels = false
    var isMicrophoneAllowed = false
    var isKeyboardAdded = false
    /// A dictation has landed in the try-it field.
    var hasDictated = false
  }

  /// The first step that is not done; nil when all are.
  static func next(_ facts: Facts) -> SetupStep? {
    if !facts.hasAskedForModels { return .welcome }
    if !facts.isMicrophoneAllowed { return .microphone }
    if !facts.isKeyboardAdded { return .keyboard }
    return facts.hasDictated ? nil : .tryIt
  }
}

/// Where the person is in the try-it step.
enum TryItStage: Int, Equatable {
  case pickKeyboard, tapDictate, speak, writing, landed

  static func now(keyboardOpened: Bool, isRecording: Bool, isWriting: Bool, hasLanded: Bool) -> TryItStage {
    if hasLanded { return .landed }
    if isRecording { return .speak }
    if isWriting { return .writing }
    return keyboardOpened ? .tapDictate : .pickKeyboard
  }

  /// Whether this change of the field is a dictation's text, and not a key of the keyboard: the app has sent a
  /// dictation since the step began, and more than one character came in.
  static func isDictation(from old: String, to new: String, hasSentDictation: Bool) -> Bool {
    hasSentDictation && new.count - old.count > 1
  }

  /// Whether a dictation was meant to be polished and came as it was heard. The setup is not done then.
  static func cameUnpolished(mode: DictationMode, notes: [String]) -> Bool {
    let failures: [DictationNote] = [.noCleanupModel, .cleanupTimedOut, .cleanupFailed, .appleModelNotReady]
    return mode == .polished && failures.contains { notes.contains($0.message) }
  }

  /// The same for one that the keyboard cleaned up itself. An iPhone without Apple Intelligence is not kept in the setup:
  /// trying again would not help there.
  static func cameUnpolished(_ take: KeptRecording, _ outcome: KeyboardOutcomeNote?) -> Bool {
    guard let outcome else { return take.mode == .polished }  // nothing says that it was cleaned up
    return cameUnpolished(mode: outcome.mode, notes: outcome.notes.map(\.message))
  }

  /// The dictation that the keyboard itself records or turns into text, since the step began. The app hears nothing of
  /// it: what it sees is the recording, which the keyboard keeps until its text is in the field.
  static func keyboardTake(in recordings: [KeptRecording], since began: Date) -> KeptRecording? {
    recordings.first { $0.waitsForKeyboard == true && $0.recordedAt >= began }
  }
}
