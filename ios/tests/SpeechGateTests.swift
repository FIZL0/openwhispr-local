import Foundation

@main
struct SpeechGateTests {
  static let silero = 512
  static let fluidAudio = 4096

  static func main() async {
    await smoother()
    await levels()
    await gate()
    Harness.finish("SpeechGateTests")
  }

  /// "." is a frame without voice, "v" one with. Gives how many frames each push let through.
  static func push(_ frames: String, into smoother: inout SpeechSmoother) -> [Int] {
    frames.map { smoother.push(isVoice: $0 == "v") }
  }

  static func tone(_ seconds: Double, amplitude: Float) -> [Float] {
    (0..<Int((seconds * 16_000).rounded())).map { amplitude * sin(2 * .pi * 220 * Float($0) / 16_000) }
  }

  /// Frames whose samples all hold the frame's number, counted from 1.
  static func numbered(_ count: Int, frameSamples: Int) -> [Float] {
    (1...count).flatMap { [Float](repeating: Float($0), count: frameSamples) }
  }

  static func scores(_ frames: String) -> [Float] { frames.map { $0 == "v" ? 0.3 : 0.29 } }

  /// The samples to transcribe, or nil with a failure.
  static func transcribed(_ verdict: SpeechGate.Verdict, line: Int = #line) -> [Float]? {
    if case .transcribe(let audio) = verdict { return audio.samples }
    expect(false, "transcribe, got \(verdict)", line: line)
    return nil
  }

  static func isNoSpeech(_ verdict: SpeechGate.Verdict) -> Bool {
    if case .noSpeech = verdict { return true }
    return false
  }

  static func isDiscard(_ verdict: SpeechGate.Verdict) -> Bool {
    if case .discard = verdict { return true }
    return false
  }

  static func smoother() async {
    await Harness.test("times become whole frames, rounded up") {
      let small = SpeechSmoother(frameSamples: silero)
      expectEqual([small.preRollFrames, small.onsetFrames, small.hangoverFrames], [15, 2, 15])
      let large = SpeechSmoother(frameSamples: fluidAudio)
      expectEqual([large.preRollFrames, large.onsetFrames, large.hangoverFrames], [2, 1, 2])
      expectEqual(SpeechSmoother.frames(ms: 450, frameSamples: 256), 29)
    }

    await Harness.test("speech starts after the onset, with the pre-roll before it") {
      var smoother = SpeechSmoother(preRollFrames: 3, onsetFrames: 2, hangoverFrames: 2)
      expectEqual(push(".....vvv", into: &smoother), [0, 0, 0, 0, 0, 0, 4, 1])
    }

    await Harness.test("speech at the very start has only the frames there are") {
      var smoother = SpeechSmoother(preRollFrames: 3, onsetFrames: 2, hangoverFrames: 2)
      expectEqual(push("vv", into: &smoother), [0, 2])
    }

    await Harness.test("a click shorter than the onset is not speech") {
      var smoother = SpeechSmoother(preRollFrames: 3, onsetFrames: 2, hangoverFrames: 2)
      expectEqual(push("v.v.v.", into: &smoother), [0, 0, 0, 0, 0, 0])
    }

    await Harness.test("the hangover keeps a short pause and ends after a long one") {
      var smoother = SpeechSmoother(preRollFrames: 3, onsetFrames: 2, hangoverFrames: 2)
      expectEqual(push("vv..v...", into: &smoother), [0, 2, 1, 1, 1, 1, 1, 0])
    }

    await Harness.test("no frame is let through twice when speech starts again") {
      var smoother = SpeechSmoother(preRollFrames: 3, onsetFrames: 2, hangoverFrames: 2)
      // Withheld since the hangover: one silent frame and the two of the onset.
      expectEqual(push("vv...vv", into: &smoother), [0, 2, 1, 1, 0, 0, 3])
    }
  }

  static func levels() async {
    await Harness.test("the noise floor is the 20th percentile, and the threshold is 10 dB over it") {
      // A sine's level is 3 dB under its amplitude: 0.01 is -43 dB, 0.1 is -23 dB.
      let levels = SpeechLevels(tone(1, amplitude: 0.01) + tone(1, amplitude: 0.1))
      expect(abs(levels.noiseFloorDb + 43) < 0.2, "a floor of -43, got \(levels.noiseFloorDb)")
      expect(abs(levels.thresholdDb + 33) < 0.2, "a threshold of -33, got \(levels.thresholdDb)")
      expect(abs(levels.peakDb + 23) < 0.2, "a peak of -23, got \(levels.peakDb)")
      expect(abs(levels.speechMs - 1000) < 1, "1000 ms of speech, got \(levels.speechMs)")
    }

    await Harness.test("the threshold stays between -48 and -30") {
      expectEqual(SpeechLevels(tone(1, amplitude: 0)).thresholdDb, -48)
      expectEqual(SpeechLevels(tone(1, amplitude: 0.5)).thresholdDb, -30)
    }

    await Harness.test("nearly silent is a peak under -48 dB") {
      expect(SpeechLevels(tone(1, amplitude: 0.0050)).nearlySilent)
      expect(!SpeechLevels(tone(1, amplitude: 0.0065)).nearlySilent)
      expect(SpeechLevels([]).nearlySilent)
    }

    await Harness.test("a faint knock in silence is no speech, a quiet sentence is") {
      let silence = tone(2, amplitude: 0)
      let knock = SpeechLevels(silence + tone(0.1, amplitude: 0.015) + silence)
      expect(!knock.nearlySilent)
      expect(knock.noSpeechLikely)
      expect(!SpeechLevels(silence + tone(1, amplitude: 0.015) + silence).noSpeechLikely)
      expect(!SpeechLevels(silence + tone(0.1, amplitude: 0.1) + silence).noSpeechLikely, "a loud short word is speech")
    }
  }

  static func gate() async {
    await Harness.test("a take under 0.3 s is discarded, whatever it holds") {
      let short = DictationAudio(samples: [Float](repeating: 0.5, count: 4799))
      expect(isDiscard(SpeechGate.check(short, scores: [1, 1], frameSamples: fluidAudio)))
      expect(isDiscard(SpeechGate.check(short, scores: nil, frameSamples: fluidAudio)))
      expect(isDiscard(SpeechGate.check(DictationAudio(samples: []), scores: [], frameSamples: fluidAudio)))
      let long = DictationAudio(samples: [Float](repeating: 0.5, count: 4800))
      expect(transcribed(SpeechGate.check(long, scores: [1, 1], frameSamples: fluidAudio)) != nil)
    }

    await Harness.test("a short clip gets silence at its end up to 1.5 s") {
      let word = tone(0.5, amplitude: 0.3)
      let got = transcribed(SpeechGate.check(DictationAudio(samples: word), scores: [1, 1], frameSamples: fluidAudio))
      expectEqual(got, word + [Float](repeating: 0, count: 24_000 - word.count))
    }

    await Harness.test("long pauses are cut out, with room left around the speech") {
      let samples = numbered(18, frameSamples: fluidAudio)
      let verdict = SpeechGate.check(
        DictationAudio(samples: samples), scores: scores("....vv........vv.."), frameSamples: fluidAudio)
      let kept = [3, 4, 5, 6, 7, 8, 13, 14, 15, 16, 17, 18]
      expectEqual(transcribed(verdict), kept.flatMap { [Float](repeating: Float($0), count: fluidAudio) })
    }

    await Harness.test("Silero's own 512-sample frames work too") {
      let samples = numbered(100, frameSamples: silero)
      let frames = String(repeating: ".", count: 40) + String(repeating: "v", count: 30) + String(repeating: ".", count: 30)
      let got = transcribed(SpeechGate.check(DictationAudio(samples: samples), scores: scores(frames), frameSamples: silero))
      // The onset ends on frame 42: 15 frames of pre-roll before it, then 15 of hangover after frame 70.
      expectEqual(got, (27...85).flatMap { [Float](repeating: Float($0), count: silero) })
    }

    await Harness.test("a last frame that is cut short is kept to its end") {
      let samples = [Float](numbered(8, frameSamples: fluidAudio).dropLast(4000))
      let got = transcribed(
        SpeechGate.check(DictationAudio(samples: samples), scores: scores("vvvvvvvv"), frameSamples: fluidAudio))
      expectEqual(got, samples)
    }

    await Harness.test("no voice in the scores is no speech, even when it is loud") {
      let noise = DictationAudio(samples: tone(2.048, amplitude: 0.5))
      expect(isNoSpeech(SpeechGate.check(noise, scores: scores("........"), frameSamples: fluidAudio)))
    }

    await Harness.test("a whisper that the scores hear is kept, though it is nearly silent") {
      let whisper = tone(2.048, amplitude: 0.003)
      expect(SpeechLevels(whisper).nearlySilent)
      let got = transcribed(
        SpeechGate.check(DictationAudio(samples: whisper), scores: scores("vvvvvvvv"), frameSamples: fluidAudio))
      expectEqual(got, whisper)
    }

    await Harness.test("without usable scores the level decides and nothing is cut") {
      let quiet = tone(2, amplitude: 0)
      let take = quiet + tone(1, amplitude: 0.1) + quiet
      let unusable: [[Float]?] = [nil, [], [0, 0, 0], [Float](repeating: .nan, count: 20)]
      for scores in unusable {
        expectEqual(transcribed(SpeechGate.check(DictationAudio(samples: take), scores: scores, frameSamples: fluidAudio)), take)
        expect(isNoSpeech(SpeechGate.check(DictationAudio(samples: quiet + quiet + tone(1, amplitude: 0)), scores: scores, frameSamples: fluidAudio)))
      }
      expectEqual(transcribed(SpeechGate.check(DictationAudio(samples: take), scores: [0], frameSamples: 0)), take)
    }
  }
}
