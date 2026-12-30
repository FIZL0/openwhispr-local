import Foundation

/// A recording that could not be turned into text, kept so that it can be tried again.
struct KeptRecording: Codable, Equatable, Sendable {
  let dictation: UUID
  let language: String
  let mode: DictationMode
  /// When it was said.
  let recordedAt: Date
  var seconds: TimeInterval
  /// The dictation keyboard has not turned it into text yet. When that one is gone, the next one does.
  var waitsForKeyboard: Bool?
  /// In the dictation keyboard: the person ended it, not the keyboard closing.
  var isWhole: Bool?
  /// In the dictation keyboard: the words as heard, once they are, until the text is in the field.
  var heard: String?
  /// The dictation keyboard is cleaning them up. Still set when a later one reads it: that ended the keyboard.
  var isCleaning: Bool?
}

/// The kept recordings, each a wav and a small file about it, until one gives its text or the person deletes it.
struct KeptRecordings: Sendable {
  let directory: URL

  func keep(_ audio: DictationAudio, as recording: KeptRecording) throws {
    try makeFolder()
    try audio.wav().write(to: wav(of: recording.dictation), options: .atomic)
    // Last: a recording is there once this is.
    try note(recording)
  }

  func makeFolder() throws {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    #if os(iOS)
    // As with meetings, a voice does not go into iCloud backups.
    var folder = directory, values = URLResourceValues()
    values.isExcludedFromBackup = true
    try? folder.setResourceValues(values)
    #endif
  }

  func wav(of dictation: UUID) -> URL { file(dictation, "wav") }

  /// Writes the small file about it.
  func note(_ recording: KeptRecording) throws {
    try JSONEncoder().encode(recording).write(to: file(recording.dictation, "json"), options: .atomic)
  }

  /// Newest first.
  func list() -> [KeptRecording] {
    let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
    return files.filter { $0.pathExtension == "json" }
      .compactMap { try? JSONDecoder().decode(KeptRecording.self, from: Data(contentsOf: $0)) }
      .sorted { $0.recordedAt > $1.recordedAt }
  }

  func audio(of dictation: UUID) throws -> DictationAudio {
    let samples = try Data(contentsOf: file(dictation, "wav")).dropFirst(44)  // as `DictationAudio.wav` writes it
    return DictationAudio(samples: samples.withUnsafeBytes { bytes in
      (0..<bytes.count / 2).map {
        Float(Int16(littleEndian: bytes.loadUnaligned(fromByteOffset: $0 * 2, as: Int16.self))) / 32767
      }
    })
  }

  /// Fine to call twice.
  func delete(_ dictation: UUID) throws {
    for kind in ["json", "wav"] {
      do { try FileManager.default.removeItem(at: file(dictation, kind)) } catch CocoaError.fileNoSuchFile {}
    }
  }

  private func file(_ dictation: UUID, _ kind: String) -> URL {
    directory.appendingPathComponent(dictation.uuidString + "." + kind)
  }
}

#if os(iOS)
extension KeptRecordings {
  /// Beside `PendingResultStore.shared`.
  static let shared = KeptRecordings(
    directory: (AppGroup.folder ?? URL.applicationSupportDirectory)
      .appendingPathComponent("Recordings", isDirectory: true))
}
#endif
