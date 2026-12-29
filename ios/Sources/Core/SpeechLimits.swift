import Foundation

/// How long each step of turning a recording into text may take on the phone. A model can hang inside Core ML, where
/// nothing stops it: without an end the keyboard would wait for ever.
struct SpeechLimits: Sendable {
  /// The voice detector, its load included (2.6 s beside Ribbon 1's first load on the iPhone 15 Pro).
  var voice: TimeInterval = 10
  /// Ribbon 1 when it is loaded (0.4 s for 17 s of speech on the iPhone 15 Pro).
  var transcription: TimeInterval = 20
  /// On top of that when it is not: the first load after a download or an update takes 11 s on the iPhone 15 Pro.
  var load: TimeInterval = 60
  /// A loaded Ribbon 1 that was still at one stretch after this long, when it was cancelled, hangs.
  var stuck: TimeInterval = 5
  /// The same for one that was not loaded yet when it was asked.
  var stuckLoad: TimeInterval = 30
  /// The last session's models being dropped, before the next session goes on without waiting for it.
  var teardown: TimeInterval = 5
  /// All steps together, servers and cleanup too. Only for a hang that none of the limits above ends.
  var whole: TimeInterval = 240
  /// How much of the time that a longer recording adds counts. The tests set 0, to wait less.
  var lengthShare: Double = 1

  func voice(for audio: DictationAudio) -> TimeInterval { voice + audio.duration / 10 * lengthShare }
  func transcription(for audio: DictationAudio, isReady: Bool) -> TimeInterval {
    transcription + audio.duration / 2 * lengthShare + (isReady ? 0 : load)
  }
  func whole(for seconds: TimeInterval) -> TimeInterval { whole + seconds * 3 }
}
