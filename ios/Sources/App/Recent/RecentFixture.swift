import Foundation

/// `-testRecent NAME`, in a test build only: the Recent screen in one of its states, for pictures. The simulator can't
/// run a dictation.
enum RecentFixture {
  static let entries: [PendingResult]? = name.map { $0 == "empty" ? [] : samples }
  static let recordings: [KeptRecording]? = name.map { ["recordings", "working"].contains($0) ? kept : [] }
  /// The recording that is being turned into text.
  static let trying: UUID? = name == "working" ? kept[0].dictation : nil

  private static let name: String? =
    TestInput.isTestBuild ? UserDefaults.standard.string(forKey: "testRecent") : nil
  private static let day = Date(timeIntervalSince1970: 1_798_534_800)

  private static let samples = [
    PendingResult(
      dictation: UUID(), text: "Can we move the call to Thursday at three? I have the new drawings by then.",
      raw: "um can we move the call to thursday at three i have the uh new drawings by then", notes: [],
      isCleaning: false, savedAt: day),
    PendingResult(
      dictation: UUID(), text: "Milk, bread and two lemons.", raw: "Milk, bread and two lemons.", notes: [],
      isCleaning: false, savedAt: day - 7_300),
  ]

  private static let kept = [
    KeptRecording(dictation: UUID(), language: "en", mode: .polished, recordedAt: day - 600, seconds: 42),
    KeptRecording(dictation: UUID(), language: "en", mode: .raw, recordedAt: day - 90_000, seconds: 128),
  ]
}
