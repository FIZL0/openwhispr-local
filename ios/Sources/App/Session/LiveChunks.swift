// The idea and the first numbers (work on a take while it records, cut in a pause, no stretch under 8 seconds) follow
// ThumbFree (https://github.com/kabrapratik28/ThumbFree), ios/App/Session/LiveFeed.swift and ios/ThumbFreeKit/Sources/
// TFCore/Audio/ChunkPlanner.swift (commit ae0468c), rewritten. Apache License 2.0, ThumbFree, Copyright 2026 Pratik
// Kabara. See NOTICE.
import Foundation

/// "Clean up while I talk": each stretch of speech that ends in a pause goes through the speech gate and the pipeline
/// during the recording, so that after the stop only the last one is left. The texts are joined in order, once.
///
/// It only ever saves time. The session keeps the whole recording, and when `finish` gives nothing (no pause was
/// found, a stretch failed, or it is late) it runs the whole recording as it does without this.
@MainActor
final class LiveChunks {
  struct Joined: Equatable, Sendable {
    let outcome: DictationOutcome
    /// What the speech gate left of all stretches.
    let speechSeconds: Double
    let usedVoiceModel: Bool
  }

  private struct Piece: Sendable {
    let outcome: DictationOutcome
    let speechSeconds: Double
    let usedVoiceModel: Bool
    let workSeconds: Double
  }

  /// A stretch with speech in it gave no words, or its cleanup failed.
  private struct PieceFailed: Error {}

  /// After the stop it may take as long as the whole recording would, going by the stretches that are done, but never
  /// less or more than this.
  nonisolated static let waits: ClosedRange<TimeInterval> = 5...15

  private let pipeline: DictationPipeline
  private let options: DictationOptions
  private let voiceScores: @Sendable (DictationAudio) async -> [Float]?
  private let voiceFrame: Int
  private let waits: ClosedRange<TimeInterval>

  private var planner = StretchPlanner()
  /// Samples heard so far, and where the open stretch starts.
  private(set) var heard = 0
  private var start = 0
  /// One for each stretch, in order. Each waits for the one before and gives all pieces up to its own, so one that
  /// fails fails all that follow, at once.
  private var work: [Task<[Piece], Error>] = []
  private(set) var isCancelled = false
  private var doneSeconds = (work: 0.0, sound: 0.0)

  /// How it went, for the log; nil when there was no stretch to work on during the recording.
  private(set) var note: String?

  /// On the phone only: not when this dictation would go to one of the person's servers.
  static func applies(to options: DictationOptions) -> Bool {
    options.remoteTranscription == nil && (options.mode == .raw || options.remoteCleanup == nil)
  }

  init(
    pipeline: DictationPipeline, options: DictationOptions,
    voiceScores: @escaping @Sendable (DictationAudio) async -> [Float]?, voiceFrame: Int,
    waits: ClosedRange<TimeInterval> = LiveChunks.waits
  ) {
    self.pipeline = pipeline
    self.options = options
    self.voiceScores = voiceScores
    self.voiceFrame = voiceFrame
    self.waits = waits
  }

  /// How many stretches were cut off during the recording.
  var count: Int { work.count }

  /// The next samples of the recording.
  func hear(_ samples: [Float]) {
    guard !isCancelled else { return }
    heard += samples.count
    guard let stretch = planner.add(samples) else { return }
    start += stretch.count
    add(stretch)
  }

  /// Stops all work: the recording was discarded, or memory is short. `finish` then gives nothing.
  func cancel() {
    isCancelled = true
    work.forEach { $0.cancel() }
    if !work.isEmpty { note = "clean up while talking: stopped" }
  }

  /// The text of the whole recording, or nil when it has to be run as a whole. `onRaw` gets the whole transcript when
  /// it is there and its last stretch is being cleaned up.
  func finish(
    _ audio: DictationAudio, clock: StepClock, onRaw: @escaping @Sendable (String) -> Void
  ) async -> Joined? {
    guard !isCancelled, !work.isEmpty, audio.samples.count >= heard else { return nil }
    let count = work.count
    add(Array(audio.samples[start...]), clock: clock, onRaw: onRaw)
    let last = work[work.count - 1]
    let pace = doneSeconds.sound > 0 ? doneSeconds.work / doneSeconds.sound : 0.5
    let wait = min(waits.upperBound, max(waits.lowerBound, pace * audio.duration))
    do {
      let pieces = try await withDeadline(wait) { try await last.value }
      guard !isCancelled, let joined = Self.join(pieces) else {
        note = "clean up while talking: no words, ran the whole"
        return nil
      }
      note = "clean up while talking: \(count) stretches before stop"
      return joined
    } catch {
      cancel()  // what still runs would be in the way of the whole
      note = "clean up while talking: \(error is DeadlineExceeded ? "late" : "failed"), ran the whole"
      return nil
    }
  }

  // MARK: - One stretch

  private func add(_ samples: [Float], clock: StepClock? = nil, onRaw: (@Sendable (String) -> Void)? = nil) {
    let audio = DictationAudio(samples: samples)
    let before = work.last
    let pipeline = self.pipeline, options = self.options, voiceScores = self.voiceScores, voiceFrame = self.voiceFrame
    let task = Task.detached(priority: .userInitiated) { () -> [Piece] in
      let done = try await before?.value ?? []
      try Task.checkCancellation()
      let began = DispatchTime.now().uptimeNanoseconds
      let scores = audio.duration >= SpeechGate.shortestTake ? await voiceScores(audio) : nil
      let verdict = SpeechGate.check(audio, scores: scores, frameSamples: voiceFrame)
      clock?.mark(.gate)
      guard case .transcribe(let speech) = verdict else {
        return done + [Piece(
          outcome: DictationOutcome(text: "", raw: "", notes: []), speechSeconds: 0, usedVoiceModel: scores != nil,
          workSeconds: 0)]
      }
      let outcome = try await pipeline.run(speech, options: options) { step in
        guard case .cleaning(let raw) = step, !Task.isCancelled else { return }
        clock?.mark(.transcribed)
        onRaw?(Self.join(done.map(\.outcome.raw) + [raw]))
      }
      try Task.checkCancellation()
      clock?.mark(options.mode == .raw ? .transcribed : .cleaned)
      let seconds = Double(DispatchTime.now().uptimeNanoseconds - began) / 1e9
      return done + [Piece(
        outcome: try Self.checked(outcome, options: options), speechSeconds: speech.duration,
        usedVoiceModel: scores != nil, workSeconds: seconds)]
    }
    work.append(task)
    Task { [weak self] in
      guard let piece = try? await task.value.last else { return }
      self?.doneSeconds.work += piece.workSeconds
      self?.doneSeconds.sound += audio.duration
    }
  }

  /// Throws when this stretch can't be trusted, so that the whole is run instead.
  private nonisolated static func checked(_ outcome: DictationOutcome, options: DictationOptions) throws -> DictationOutcome {
    func isBlank(_ text: String) -> Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    if isBlank(outcome.raw) { throw PieceFailed() }
    // "Um" on its own: the rules leave it when it is all there is, but here it is not.
    if isBlank(Fillers.remove(outcome.raw, language: TextPass.baseCode(options.language), keeping: options.words)) {
      return DictationOutcome(text: "", raw: outcome.raw, notes: [])
    }
    let failures: [DictationNote] = [.noCleanupModel, .cleanupTimedOut, .cleanupFailed]
    if isBlank(outcome.text) || outcome.notes.contains(where: failures.contains) { throw PieceFailed() }
    return outcome
  }

  // MARK: - Joining

  /// nil when there is no text in any of them.
  private nonisolated static func join(_ pieces: [Piece]) -> Joined? {
    let text = join(pieces.map(\.outcome.text))
    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
    var notes: [DictationNote] = []
    for note in pieces.flatMap(\.outcome.notes) where !notes.contains(note) { notes.append(note) }
    return Joined(
      outcome: DictationOutcome(text: text, raw: join(pieces.map(\.outcome.raw)), notes: notes),
      speechSeconds: pieces.reduce(0) { $0 + $1.speechSeconds }, usedVoiceModel: pieces.contains(where: \.usedVoiceModel))
  }

  /// As `TextChunks.join`, and no space after a line break or before a mark: "new line" and "question mark" may have
  /// been said right at a cut.
  nonisolated static func join(_ texts: [String]) -> String {
    texts.reduce("") { result, text in
      guard let last = result.last, let first = text.first else { return result + text }
      if last.isNewline || first.isNewline || ",.;:!?".contains(first) { return result + text }
      return TextChunks.join([result, text])
    }
  }
}

/// Finds where a recording can be cut while it goes on: in a pause, by how loud it is, once the stretch is long enough
/// for Ribbon 1 and cleanup to have some context. With no clear pause (a loud room) it never cuts.
struct StretchPlanner {
  private static let frame = DictationAudio.sampleRate / 50
  /// From `after` seconds on, this many seconds of quiet are a pause. A longer stretch takes a shorter one.
  private static let pauses: [(after: Double, quiet: Double)] = [(12, 0.3), (8, 0.5)]

  private var samples: [Float] = []
  /// The level of each frame of the open stretch, in dB below full scale.
  private var levels: [Float] = []

  /// Adds the next samples. Gives the stretch they end, cut in the middle of the pause, or nil.
  mutating func add(_ new: [Float]) -> [Float]? {
    samples += new
    while (levels.count + 1) * Self.frame <= samples.count {
      let start = levels.count * Self.frame
      let power = samples[start..<start + Self.frame].reduce(Float(0)) { $0 + $1 * $1 } / Float(Self.frame)
      levels.append(10 * log10(max(power, 1e-12)))
    }
    guard let cut = cut() else { return nil }
    let stretch = Array(samples[..<(cut * Self.frame)])
    samples.removeFirst(stretch.count)
    levels.removeFirst(cut)
    return stretch
  }

  /// The frame to cut at, when the stretch ends in a pause now.
  private func cut() -> Int? {
    let length = Double(samples.count) / Double(DictationAudio.sampleRate)
    guard let pause = Self.pauses.first(where: { length >= $0.after }) else { return nil }
    let sorted = levels.sorted()
    let floor = sorted[sorted.count / 5], loud = sorted[sorted.count * 9 / 10]
    // Near the room's own noise, and far below the voice: soft speech is no pause.
    let quiet = min(max(floor + 10, -48), loud - 15)
    let run = levels.reversed().prefix { $0 < quiet }.count
    guard run < levels.count, Double(run * Self.frame) >= pause.quiet * Double(DictationAudio.sampleRate) else { return nil }
    return levels.count - run / 2
  }
}
