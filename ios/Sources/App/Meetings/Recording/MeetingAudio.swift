import Foundation

/// Reads a meeting's recording, also while `MeetingRecordingWriter` is still adding to it. It goes by the size of the
/// file: the header is up to 5 seconds behind.
enum MeetingAudio {
  static let sampleRate = MeetingRecordingWriter.sampleRate

  static func sampleCount(of url: URL) -> Int {
    let size = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber
    return Int(WavHeader.dataBytes(
      forFileSize: size?.uint64Value ?? 0, channels: MeetingRecordingWriter.channels,
      bitsPerSample: MeetingRecordingWriter.bitsPerSample)) / 2
  }

  /// There is no file, or no sound in it. False when that can't be told: such a recording must not be deleted.
  static func isKnownEmpty(_ url: URL) -> Bool {
    guard FileManager.default.fileExists(atPath: url.path) else { return true }
    guard let size = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber else { return false }
    return size.intValue <= WavHeader.byteCount
  }

  static func seconds(of url: URL) -> TimeInterval { Double(sampleCount(of: url)) / Double(sampleRate) }

  /// At most `count` samples from `start` on, between -1 and 1.
  static func samples(of url: URL, from start: Int, count: Int) throws -> [Float] {
    let handle = try FileHandle(forReadingFrom: url)
    defer { try? handle.close() }
    try handle.seek(toOffset: UInt64(WavHeader.byteCount + start * 2))
    let data = try handle.read(upToCount: count * 2) ?? Data()
    return data.withUnsafeBytes { bytes in
      (0..<bytes.count / 2).map {
        Float(Int16(littleEndian: bytes.loadUnaligned(fromByteOffset: $0 * 2, as: Int16.self))) / 32768
      }
    }
  }
}

/// Decides where a meeting is cut for transcription: in a pause, so that no word is split.
enum MeetingChunker {
  /// What Ribbon 1 takes in one go. A longer piece FluidAudio would cut by the clock.
  static let longest = 15 * MeetingAudio.sampleRate
  /// A chunk is at least this long, so that Ribbon 1 has some context to go by.
  static let shortest = 6 * MeetingAudio.sampleRate

  private static let frame = MeetingAudio.sampleRate / 50
  /// The cut goes in the middle of the quietest stretch of this many frames (0.3 s).
  private static let pause = 15

  /// How many of `samples` to transcribe now. nil means wait for more: the recording goes on, and a better pause may
  /// still come. `samples` need not be longer than `longest`.
  static func cut(_ samples: [Float], isLast: Bool) -> Int? {
    if samples.count < longest { return isLast ? samples.count : nil }
    let energy = stride(from: 0, to: longest, by: frame).map { start in
      samples[start..<start + frame].reduce(Float(0)) { $0 + $1 * $1 }
    }
    var best = longest, quietest = Float.infinity
    for first in shortest / frame...energy.count - pause {
      let level = energy[first..<first + pause].reduce(0, +)
      // The latest of equally quiet ones, as in digital silence.
      if level <= quietest { (quietest, best) = (level, (first + pause / 2) * frame) }
    }
    return best
  }
}
