import Foundation

/// Transcribes a meeting's recording chunk by chunk, while it is recorded or after. It goes on where the transcript
/// ends, so it can be stopped and started again at any time, also in another run of the app.
///
/// It holds no iOS calls, so ios/tests/MeetingTests.swift runs it on Linux.
struct MeetingTranscriber: Sendable {
  struct Heard: Sendable {
    let text: String
    /// Timed from the start of the sound it was given.
    var words: [MeetingWord] = []
  }

  let store: MeetingStore
  /// Ribbon 1. Throws `NoSpeechModel` when it is not on the phone.
  let onPhone: @Sendable (DictationAudio, _ language: String) async throws -> Heard
  /// Silero's voice scores, or nil without the voice model.
  let voiceScores: @Sendable (DictationAudio) async -> [Float]?
  let voiceFrame: Int
  let language: String
  /// The person's transcription server, if they set one up.
  let server: RemoteServer?
  var client = RemoteClient()
  /// How often to look for more sound while the meeting is recorded.
  var pollSeconds: TimeInterval = 1
  /// A server that did not answer is left alone for this long: each try costs seconds.
  var serverRest: TimeInterval = 120
  /// Whether Ribbon 1 is loaded; its first load gets more time.
  var isReady: @Sendable () -> Bool = { true }
  /// Let go of a Ribbon 1 or a voice detector that hangs, so that the next chunk loads it afresh.
  var giveUp: @Sendable () async -> Void = {}
  var giveUpVoiceDetector: @Sendable () async -> Void = {}
  var limits = SpeechLimits()

  /// Each hang keeps its memory, and maybe a thread. So many in a row end the run, also when it skips failures.
  static let mostHangs = 3
  /// After so many the rest of the run goes without the voice detector.
  static let mostVoiceHangs = 2

  /// What went wrong so far in one run.
  private struct Trouble {
    var serverFailedAt: Date?
    /// Of Ribbon 1, with nothing heard in between.
    var hangs = 0
    var voiceHangs = 0
  }

  /// Returns once the whole recording is transcribed and `isRecording` says it has ended. Throws when nothing can
  /// transcribe (`NoSpeechModel`), or when it fails twice with nothing heard in between; those chunks are then left for
  /// the next try. With `skipsFailures` it goes on past them, and throws only when nothing could be heard at all, or
  /// when Ribbon 1 hangs `mostHangs` times in a row. A chunk that hangs has failed like any other.
  func run(
    _ id: UUID, skipsFailures: Bool = false, isRecording: @Sendable () async -> Bool, onChunk: @Sendable (MeetingChunk) async -> Void = { _ in }
  ) async throws {
    let audio = store.audio(id), rate = Double(MeetingAudio.sampleRate)
    let before = store.chunks(id)
    var position = Int(((before.last?.end ?? 0) * rate).rounded())
    /// A chunk that could not be transcribed, and what follows it. It counts as lost only once a later one is heard.
    var held: [MeetingChunk] = []
    var hasWorked = false
    var trouble = Trouble()
    var failure: Error?

    func keep(_ chunk: MeetingChunk) async throws {
      try store.append(chunk, to: id)
      store.update(id) { $0.resumes = 0 }
      await onChunk(chunk)
    }

    while true {
      try Task.checkCancellation()
      // Asked before the size is read: what is written after the answer is found the next time round.
      let isLast = !(await isRecording())
      let available = MeetingAudio.sampleCount(of: audio) - position
      if isLast, available <= 0 { break }
      guard isLast || available >= MeetingChunker.longest else {
        try await Task.sleep(nanoseconds: UInt64(pollSeconds * 1_000_000_000))
        continue
      }
      let samples = try MeetingAudio.samples(of: audio, from: position, count: MeetingChunker.longest)
      guard !samples.isEmpty, let count = MeetingChunker.cut(samples, isLast: isLast) else {
        throw CocoaError(.fileReadCorruptFile)
      }
      let start = Double(position) / rate, end = Double(position + count) / rate
      do {
        let heard = try await hear(Array(samples[..<count]), &trouble)
        held.append(MeetingChunk(
          start: start, end: end, text: heard.text,
          words: heard.words.map { MeetingWord(text: $0.text, start: $0.start + start, end: $0.end + start) }))
        if !heard.text.isEmpty { (hasWorked, trouble.hangs) = (true, 0) }
        // Silence says nothing about the model, so a failed chunk before it still waits.
        if !heard.text.isEmpty || !held.contains(where: \.failed) {
          for chunk in held { try await keep(chunk) }
          held = []
        }
      } catch let error where error is NoSpeechModel || error is CancellationError {
        throw error
      } catch {
        if error is DeadlineExceeded { trouble.hangs += 1 }
        if trouble.hangs >= Self.mostHangs { throw error }
        if !skipsFailures, held.contains(where: \.failed) { throw error }
        held.append(MeetingChunk(start: start, end: end, text: "", failed: true))
        failure = error
      }
      position += count
    }
    // At the end there is no later chunk to tell whether it is the sound or the model.
    // After a transcript that worked, a bad chunk or two are the sound; more are the model, and wait for another try.
    let isTheSound = skipsFailures && before.contains { !$0.text.isEmpty } && held.filter(\.failed).count <= 2
    if let failure, !held.isEmpty, !hasWorked, !isTheSound { throw failure }
    for chunk in held { try await keep(chunk) }
  }

  private func hear(_ samples: [Float], _ trouble: inout Trouble) async throws -> Heard {
    let audio = DictationAudio(samples: samples)
    let scores = audio.duration >= SpeechGate.shortestTake ? await timedVoiceScores(audio, &trouble) : nil
    // Only its verdict counts. Its sound has the pauses cut out, and the times would no longer be right.
    guard case .transcribe = SpeechGate.check(audio, scores: scores, frameSamples: voiceFrame) else { return Heard(text: "") }
    let missing = Int(SpeechGate.shortestClip * Double(DictationAudio.sampleRate)) - samples.count
    let clip = missing > 0 ? DictationAudio(samples: samples + [Float](repeating: 0, count: missing)) : audio

    if let server, trouble.serverFailedAt.map({ -$0.timeIntervalSinceNow >= serverRest }) ?? true {
      do {
        let text = try await client.transcribe(
          wav: clip.wav(), language: language, on: server, timeout: 15 + clip.duration)
        trouble.serverFailedAt = nil
        if !text.isEmpty { return Heard(text: text) }
        // The server heard nothing where there was a voice: let the phone listen too.
        do { return try await timedOnPhone(clip) } catch where !(error is DeadlineExceeded || error is CancellationError) {
          return Heard(text: "")
        }
      } catch let error as DeadlineExceeded {
        throw error  // Ribbon 1's: the client's own is a RemoteError
      } catch {
        try Task.checkCancellation()
        trouble.serverFailedAt = Date()
      }
    }
    return try await timedOnPhone(clip)
  }

  /// `voiceScores` for a limited time. Without them the speech gate goes by loudness.
  private func timedVoiceScores(_ audio: DictationAudio, _ trouble: inout Trouble) async -> [Float]? {
    guard trouble.voiceHangs < Self.mostVoiceHangs else { return nil }
    let voiceScores = self.voiceScores
    do { return try await withDeadline(limits.voice(for: audio), step: 1) { await voiceScores(audio) } } catch {
      if error is DeadlineExceeded {
        trouble.voiceHangs += 1
        await giveUpVoiceDetector()
      }
      return nil
    }
  }

  /// Ribbon 1 for a limited time. Throws `DeadlineExceeded` when it hangs.
  private func timedOnPhone(_ clip: DictationAudio) async throws -> Heard {
    let onPhone = self.onPhone, language = self.language
    do {
      return try await withDeadline(limits.transcription(for: clip, isReady: isReady()), step: 1) {
        try await onPhone(clip, language)
      }
    } catch let error as DeadlineExceeded {
      await giveUp()
      throw error
    }
  }
}
