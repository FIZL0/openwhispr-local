// Ported to Swift, with changes, from:
// - Handy (https://github.com/cjpais/Handy), src-tauri/src/audio_toolkit/vad/smoothed.rs and mod.rs. MIT License,
//   Copyright (c) 2025 CJ Pais: `SpeechSmoother` and its times.
// - OpenWhispr, openwhispr-mobile/modules/app-group-storage/ios/AppGroupStorageModule.swift, analyzeSpeechActivity.
//   MIT License, Copyright (c) 2026 Gizmo Labs Inc.: `SpeechLevels`.
// - Hex (https://github.com/kitlangton/Hex), Hex/Clients/ParakeetClipPreparer.swift. MIT License, Copyright (c) 2025
//   Kit Langton: the shortest clip Ribbon 1 gets.
// The licence text is in NOTICE.
import Foundation

/// Decides what happens to a recording before it is transcribed: whether it is worth it, and which parts of it.
enum SpeechGate {
  enum Verdict: Sendable {
    /// Too short to be meant: drop it and say nothing.
    case discard
    /// Long enough, but nobody spoke.
    case noSpeech
    /// The speech, without the long pauses, and long enough for Ribbon 1.
    case transcribe(DictationAudio)
  }

  /// A shorter recording is an accidental tap.
  static let shortestTake: TimeInterval = 0.3
  /// FluidAudio's decoder can fail on less than one 1.5 s window, so a shorter clip gets silence at its end.
  static let shortestClip: TimeInterval = 1.5
  /// Silero's score from which a frame counts as voice.
  static let voiceThreshold: Float = 0.3

  /// `scores` has one voice score for each `frameSamples` of the audio, the last frame possibly a short one:
  /// what FluidAudio's `VadManager.process` gives, with its `chunkSize` (4096, not Silero's own 512).
  ///
  /// The scores decide when there are any, so a whisper they hear is kept however quiet it is. Without usable scores
  /// the sound level decides, and nothing is cut out.
  static func check(_ audio: DictationAudio, scores: [Float]?, frameSamples: Int) -> Verdict {
    guard audio.duration >= shortestTake else { return .discard }
    let samples = audio.samples
    guard let scores, frameSamples > 0, scores.count == (samples.count + frameSamples - 1) / frameSamples,
      scores.allSatisfy(\.isFinite)
    else {
      return SpeechLevels(samples).noSpeechLikely ? .noSpeech : .transcribe(padded(samples))
    }

    var smoother = SpeechSmoother(frameSamples: frameSamples)
    var speech: [Float] = []
    for (index, score) in scores.enumerated() {
      let frames = smoother.push(isVoice: score >= voiceThreshold)
      guard frames > 0 else { continue }
      let end = min((index + 1) * frameSamples, samples.count)
      speech += samples[(index + 1 - frames) * frameSamples..<end]
    }
    return speech.isEmpty ? .noSpeech : .transcribe(padded(speech))
  }

  private static func padded(_ samples: [Float]) -> DictationAudio {
    let missing = Int(shortestClip * Double(DictationAudio.sampleRate)) - samples.count
    return DictationAudio(samples: missing > 0 ? samples + [Float](repeating: 0, count: missing) : samples)
  }
}

/// Turns voice or no voice per frame into stretches of speech: a stretch starts a little before the first voice, so
/// no first word is cut off, and goes on a little after the last, so short pauses stay in.
struct SpeechSmoother {
  static let preRollMs = 450
  /// This much voice in a row starts a stretch; less is a click. FluidAudio's frames are longer than this, so there one
  /// frame with voice is enough.
  static let onsetMs = 60
  static let hangoverMs = 450

  let preRollFrames: Int
  let onsetFrames: Int
  let hangoverFrames: Int

  private var inSpeech = false
  private var onset = 0
  private var hangover = 0
  /// Frames since the last one that was let through, as far back as the pre-roll reaches.
  private var withheld = 0

  init(preRollFrames: Int, onsetFrames: Int, hangoverFrames: Int) {
    self.preRollFrames = preRollFrames
    self.onsetFrames = onsetFrames
    self.hangoverFrames = hangoverFrames
  }

  init(frameSamples: Int) {
    self.init(
      preRollFrames: Self.frames(ms: Self.preRollMs, frameSamples: frameSamples),
      onsetFrames: Self.frames(ms: Self.onsetMs, frameSamples: frameSamples),
      hangoverFrames: Self.frames(ms: Self.hangoverMs, frameSamples: frameSamples))
  }

  /// Whole frames, rounded up so that no time gets shorter.
  static func frames(ms: Int, frameSamples: Int) -> Int {
    let samples = ms * DictationAudio.sampleRate
    return (samples + frameSamples * 1000 - 1) / (frameSamples * 1000)
  }

  /// Takes the next frame and says how many frames to let through now, counted back from and including this one.
  mutating func push(isVoice: Bool) -> Int {
    withheld = min(withheld + 1, preRollFrames + 1)
    if isVoice {
      if !inSpeech {
        onset += 1
        guard onset >= onsetFrames else { return 0 }
        inSpeech = true
        onset = 0
      }
      hangover = hangoverFrames
    } else {
      onset = 0
      guard inSpeech else { return 0 }
      guard hangover > 0 else {
        inSpeech = false
        return 0
      }
      hangover -= 1
    }
    defer { withheld = 0 }
    return withheld
  }
}

/// How loud a recording is, in dB below full scale, over frames of 20 ms.
struct SpeechLevels {
  let peakDb: Double
  let averageDb: Double
  /// The level that a fifth of the frames stay under.
  let noiseFloorDb: Double
  /// A frame from this level up counts as speech.
  let thresholdDb: Double
  let speechMs: Double
  let speechRatio: Double

  init(_ samples: [Float]) {
    let frameLength = DictationAudio.sampleRate / 50
    let levels = stride(from: 0, to: samples.count, by: frameLength).map { start in
      let frame = samples[start..<min(start + frameLength, samples.count)]
      let meanSquare = frame.reduce(0.0) { $0 + Double($1) * Double($1) } / Double(frame.count)
      return 20 * log10(max(meanSquare.squareRoot(), 0.000_001))
    }
    let sorted = levels.sorted()
    peakDb = sorted.last ?? -120
    averageDb = levels.isEmpty ? -120 : levels.reduce(0, +) / Double(levels.count)
    noiseFloorDb = sorted.isEmpty ? -120 : sorted[Int((Double(sorted.count - 1) * 0.2).rounded())]
    let threshold = max(-48, min(-30, noiseFloorDb + 10))
    thresholdDb = threshold
    speechRatio = levels.isEmpty ? 0 : Double(levels.filter { $0 >= threshold }.count) / Double(levels.count)
    speechMs = speechRatio * Double(samples.count) * 1000 / Double(DictationAudio.sampleRate)
  }

  var nearlySilent: Bool { peakDb < -48 }

  var noSpeechLikely: Bool {
    nearlySilent || (speechMs < 160 && speechRatio < 0.08 && peakDb < -34 && averageDb < -45)
  }
}
