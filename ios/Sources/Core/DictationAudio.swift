import Foundation

/// One recorded dictation: 16 kHz mono samples between -1 and 1, what Ribbon 1 takes.
struct DictationAudio: Sendable {
  static let sampleRate = 16_000
  let samples: [Float]

  var duration: TimeInterval { Double(samples.count) / Double(Self.sampleRate) }

  /// The same as a 16-bit WAV file, for a transcription server.
  func wav() -> Data {
    var data = Data(capacity: 44 + samples.count * 2)
    func u32(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { data.append(contentsOf: $0) } }
    func u16(_ v: Int) { withUnsafeBytes(of: UInt16(v).littleEndian) { data.append(contentsOf: $0) } }
    let bytes = samples.count * 2
    data.append(contentsOf: Array("RIFF".utf8)); u32(36 + bytes)
    data.append(contentsOf: Array("WAVEfmt ".utf8)); u32(16)
    u16(1); u16(1)  // PCM, one channel
    u32(Self.sampleRate); u32(Self.sampleRate * 2)
    u16(2); u16(16)
    data.append(contentsOf: Array("data".utf8)); u32(bytes)
    for sample in samples {
      let clamped = sample.isNaN ? 0 : max(-1, min(1, sample))
      withUnsafeBytes(of: Int16(clamped * 32767).littleEndian) { data.append(contentsOf: $0) }
    }
    return data
  }
}
