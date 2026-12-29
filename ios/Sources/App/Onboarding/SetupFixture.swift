import Foundation

/// `-testSetup NAME`, in a test build only: one step of the setup in one state, without what would bring it there. The
/// simulator can't add the keyboard, download or dictate, and the pictures of every step are taken there.
struct SetupFixture {
  enum TryIt { case asked, unpolished, landed }

  let step: SetupStep
  /// How much of both downloads is here, from 0 to 1.
  var downloaded = 0.44
  var problem: String?
  var isMicrophoneDenied = false
  var keyboard = KeyboardSetup.notAdded
  var tryIt = TryIt.asked

  static let current: SetupFixture? = {
    guard TestInput.isTestBuild, let name = UserDefaults.standard.string(forKey: "testSetup") else { return nil }
    return states[name]
  }()

  private static let stopped = "The download stopped. Check the internet connection and try again."
  private static let states: [String: SetupFixture] = [
    "welcome": .init(step: .welcome, downloaded: 0),
    "microphone": .init(step: .microphone),
    "microphone-off": .init(step: .microphone, problem: stopped, isMicrophoneDenied: true),
    "keyboard": .init(step: .keyboard),
    "keyboard-on": .init(step: .keyboard, keyboard: .added),
    "waiting": .init(step: .tryIt, keyboard: .added),
    "stopped": .init(step: .tryIt, problem: stopped, keyboard: .added),
    "try-it": .init(step: .tryIt, downloaded: 1, keyboard: .added),
    "unpolished": .init(step: .tryIt, downloaded: 1, keyboard: .working, tryIt: .unpolished),
    "landed": .init(step: .tryIt, downloaded: 1, keyboard: .working, tryIt: .landed),
  ]

  var download: SetupDownload {
    let items = SetupDownload.items(
      hasSpeechServer: false, hasCleanupServer: false, memoryBytes: ProcessInfo.processInfo.physicalMemory,
      state: { _ in .absent })
    return SetupDownload(parts: items.map { item in
      let here = Int64(Double(item.bytes) * downloaded)
      let state: SetupDownload.State = downloaded == 0 ? .absent : downloaded == 1 ? .installed : problem == nil ? .running : .stopped(problem)
      return .init(item: item, state: state, here: here)
    })
  }
}
