import Foundation

/// `-testHome NAME`, in a test build only: the home screen in one of its states, without what would bring it there. The
/// simulator can't add the keyboard or run a dictation, and the pictures of every state are taken there.
enum HomeFixture {
  static let state: HomeState? = {
    guard TestInput.isTestBuild, let name = UserDefaults.standard.string(forKey: "testHome") else { return nil }
    return states[name]
  }()

  private static let states: [String: HomeState] = [
    "nothing": HomeState(prompts: [.addKeyboard, .allowMicrophone, .downloadSpeech], canContinueSetup: true),
    "downloading": HomeState(
      prompts: [.downloadSpeech], canContinueSetup: true,
      progress: .init(text: "Downloading: 212 MB of 481 MB", fraction: 0.44)),
    "ready": HomeState(),
    "failed": HomeState(failure: "The microphone is in use by another app. Try again when it is free."),
    "microphone-on": HomeState(phase: .ready),
    "recording": HomeState(phase: .recording),
    "writing": HomeState(phase: .cleaning),
    "meeting": HomeState(recorded: .init(seconds: 754)),
    "meeting-paused": HomeState(recorded: .init(seconds: 754, isPaused: true)),
  ]
}
