import AVFoundation

/// Speech from a wav in place of the microphone, for tests on the test iPhone (docs/device-testing.md).
/// It is off unless both hold: the build is a test build (`build.sh --device` sets `OWLTestBuild` in Info.plist; a
/// build for people has no such key), and the app was launched with `-testInput NAME`, a wav in the app bundle.
/// A capture asks `TestInput.wav` first: when it is set, read `buffers(of:)` and leave the microphone alone.
enum TestInput {
  static let option = "-testInput"

  private static let isTestBuild = Bundle.main.object(forInfoDictionaryKey: "OWLTestBuild") as? Bool == true

  static let wav: URL? = {
    guard isTestBuild else { return nil }
    let args = ProcessInfo.processInfo.arguments
    guard let i = args.firstIndex(of: option), i + 1 < args.count else { return nil }
    return Bundle.main.url(forResource: args[i + 1], withExtension: nil)
  }()

  /// `-testReset` (test builds only) deletes what the app and the keyboard keep in the App Group, at launch: iOS keeps
  /// the group when the app is uninstalled, so a recording or a setting in it would outlive the test. It leaves what
  /// other apps with the same group have there.
  static func resetIfAsked() {
    guard isTestBuild, ProcessInfo.processInfo.arguments.contains("-testReset"),
          let folder = AppGroup.folder, let defaults = AppGroup.defaults else { return }
    try? FileManager.default.removeItem(at: folder)
    for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(AppGroup.keyPrefix) {
      defaults.removeObject(forKey: key)
    }
  }

  /// The wav as a microphone tap would deliver it: float buffers of `frames` samples, in the wav's own sample rate,
  /// one each time that much speech has gone by. It ends with the wav, or when the reader stops reading.
  static func buffers(of url: URL, frames: AVAudioFrameCount = 1024) throws -> AsyncStream<AVAudioPCMBuffer> {
    let file = try AVAudioFile(forReading: url)
    let format = file.processingFormat
    return AsyncStream { continuation in
      let task = Task.detached(priority: .userInitiated) {
        let start = ContinuousClock.now
        var sent = 0.0
        while !Task.isCancelled, file.framePosition < file.length,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              (try? file.read(into: buffer, frameCount: frames)) != nil, buffer.frameLength > 0 {
          sent += Double(buffer.frameLength) / format.sampleRate
          try? await Task.sleep(until: start + .seconds(sent), clock: .continuous)
          continuation.yield(buffer)
        }
        continuation.finish()
      }
      continuation.onTermination = { _ in task.cancel() }
    }
  }
}
