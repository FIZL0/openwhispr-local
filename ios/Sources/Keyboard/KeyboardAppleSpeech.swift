// The call to Apple's speech recognition follows Hex (https://github.com/anomalyco/hex), ios/HEXKeyboard/
// KeyboardSpeech.swift, commit 8467933910fdfcb1afd032365726f7f039d72e74, with changes: it never downloads, and says how
// sure Apple is. MIT License, Copyright (c) 2026 Christopher Langton. See NOTICE.
import Foundation
#if canImport(Speech)
import AVFAudio
import Speech
#endif

/// Apple's speech recognition, for a take that ends before Ribbon 1 is loaded. Only with files that are on the iPhone
/// already: the keyboard never downloads any.
///
/// `pick` holds nothing of Apple's, so ios/tests/KeyboardAppleSpeechTests.swift runs it on Linux.
enum KeyboardAppleSpeech {
  /// Below this it was probably another language, which Apple writes down as nonsense: German heard as English was 0.39 to
  /// 0.45, English 0.84 to 0.97 (docs/research/keyboard-recording.md).
  static let sureEnough = 0.6

  /// Which of the `installed` languages ("en-US") hears `language`, a `DictationLanguage` code; nil when none does.
  /// Apple's speech recognition detects no language: Auto-detect means the iPhone's first one, and no other instead.
  static func pick(_ language: String, preferred: [String], installed: [String]) -> String? {
    func base(_ code: String) -> Substring { code.prefix { $0 != "-" && $0 != "_" } }
    let isAuto = DictationLanguage.transcriptionCode(for: language) == nil
    guard let wanted = isAuto ? preferred.first : language else { return nil }
    // The iPhone knows which English it is.
    let own = preferred.filter { base($0) == base(wanted) }
    for code in (wanted.contains("-") ? [wanted] : []) + own where installed.contains(code) { return code }
    // Chinese is written in other characters from region to region.
    return base(wanted) == "zh" ? nil : installed.filter { base($0) == base(wanted) }.min()
  }
}

#if canImport(Speech)
@available(iOS 26.0, *)
extension KeyboardAppleSpeech {
  struct Transcript: Sendable {
    let text: String
    /// How sure Apple is of the words, 0 to 1; nil when it does not say.
    let confidence: Double?
  }

  /// The language to hear `language` in, when its files are on the iPhone.
  /// Not `AssetInventory.status`: that says `supported`, not `installed`, for files another app or iOS itself downloaded,
  /// although they work (docs/research/keyboard-recording.md).
  static func locale(for language: String) async -> Locale? {
    guard SpeechTranscriber.isAvailable else { return nil }
    let installed = await SpeechTranscriber.installedLocales
    let picked = pick(language, preferred: Locale.preferredLanguages, installed: installed.map { $0.identifier(.bcp47) })
    return installed.first { $0.identifier(.bcp47) == picked }
  }

  /// The language whose files would let Apple hear `language`, there or not; nil when it cannot. For the app's download.
  static func supportedLocale(for language: String) async -> Locale? {
    guard SpeechTranscriber.isAvailable else { return nil }
    let supported = await SpeechTranscriber.supportedLocales
    let picked = pick(language, preferred: Locale.preferredLanguages, installed: supported.map { $0.identifier(.bcp47) })
    return supported.first { $0.identifier(.bcp47) == picked }
  }

  static func transcript(of audio: DictationAudio, in locale: Locale) async throws -> Transcript {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
    defer { try? FileManager.default.removeItem(at: file) }
    try audio.wav().write(to: file)
    let transcriber = SpeechTranscriber(
      locale: locale, transcriptionOptions: [], reportingOptions: [], attributeOptions: [.transcriptionConfidence])
    let analyzer = SpeechAnalyzer(
      modules: [transcriber], options: .init(priority: .userInitiated, modelRetention: .whileInUse))
    return try await withTaskCancellationHandler {
      try await analyzer.start(inputAudioFile: AVAudioFile(forReading: file), finishAfterFile: true)
      var text = "", sum = 0.0, count = 0
      for try await result in transcriber.results where result.isFinal {
        text += String(result.text.characters)
        for run in result.text.runs {
          guard let confidence = run.transcriptionConfidence else { continue }
          let length = result.text[run.range].characters.count
          sum += confidence * Double(length)
          count += length
        }
      }
      return Transcript(
        text: text.trimmingCharacters(in: .whitespacesAndNewlines), confidence: count > 0 ? sum / Double(count) : nil)
    } onCancel: {
      Task { await analyzer.cancelAndFinishNow() }
    }
  }
}
#endif
