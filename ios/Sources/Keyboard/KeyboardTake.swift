import Foundation

/// The wav of a running recording. It is whole after every `append`, so nothing is lost when iOS ends the keyboard.
/// It is a kept recording from the start, as `KeptRecordings.audio(of:)` reads them.
final class KeyboardTake {
  private let recordings: KeptRecordings
  private(set) var recording: KeptRecording
  private let file: FileHandle
  private var bytes = 0
  private var isOpen = true

  var seconds: TimeInterval { Double(bytes / 2) / Double(DictationAudio.sampleRate) }

  init(_ recording: KeptRecording, in recordings: KeptRecordings) throws {
    self.recordings = recordings
    self.recording = recording
    try recordings.makeFolder()
    let url = recordings.wav(of: recording.dictation)
    do {
      try DictationAudio(samples: []).wav().write(to: url)
      file = try FileHandle(forUpdating: url)
      try recordings.note(recording)
    } catch {
      try? recordings.delete(recording.dictation)  // a wav without its note would never show in Recent
      throw error
    }
  }

  func append(_ samples: Data) throws {
    guard isOpen, !samples.isEmpty else { return }
    let before = Int(seconds)
    try file.seekToEnd()
    try file.write(contentsOf: samples)
    bytes += samples.count
    try put(36 + bytes, at: 4)
    try put(bytes, at: 40)
    // Recent shows the length.
    if Int(seconds) != before {
      recording.seconds = seconds
      try recordings.note(recording)
    }
  }

  /// False when it was too short to be more than an accidental tap: then nothing is kept. It goes on waiting for a
  /// keyboard, until its text is there. `isWhole`: the person ended it.
  func finish(isWhole: Bool) -> Bool {
    guard seconds >= SpeechGate.shortestTake else {
      delete()
      return false
    }
    close()
    recording.seconds = seconds
    recording.isWhole = isWhole ? true : nil
    // When this fails, the note from the last second stays.
    try? recordings.note(recording)
    return true
  }

  func delete() {
    close()
    try? recordings.delete(recording.dictation)
  }

  private func close() {
    isOpen = false
    try? file.close()
  }

  private func put(_ size: Int, at offset: UInt64) throws {
    try file.seek(toOffset: offset)
    try file.write(contentsOf: withUnsafeBytes(of: UInt32(size).littleEndian) { Data($0) })
  }

  /// The average power of 16-bit samples in decibels, 0 at the loudest and -100 for silence.
  static func level(of samples: Data) -> Float {
    let count = samples.count / 2
    guard count > 0 else { return -100 }
    let power = samples.withUnsafeBytes { bytes in
      (0..<count).reduce(Float(0)) {
        let sample = Float(Int16(littleEndian: bytes.loadUnaligned(fromByteOffset: $1 * 2, as: Int16.self))) / 32768
        return $0 + sample * sample
      }
    }
    return 10 * log10(max(power / Float(count), 1e-10))
  }
}
