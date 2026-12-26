import Foundation

/// Where a dictation's sound comes from: the microphone, or a test wav (Microphone.swift).
@MainActor
protocol Capture: AnyObject {
  /// Turns the microphone on. It stays on until `close`, which is what keeps the app alive in the background.
  func open() async throws
  /// Keeps the sound from here on.
  func begin()
  /// The sound since `begin`.
  func finish() -> DictationAudio
  func close()
  /// New loudness bars (0 to 1) of the running dictation, oldest first.
  var onLevels: (([Float]) -> Void)? { get set }
  /// iOS took the microphone away: a call, Siri, a restart of its audio service. What was recorded is still there.
  var onLost: (() -> Void)? { get set }
}

enum CaptureError: Error { case denied, busy }

/// Raised by the transcriber when Ribbon 1 has not been downloaded.
struct NoSpeechModel: Error {}

/// One dictation session: it turns the microphone on, answers the keyboard's start and stop, runs each recording
/// through the speech gate and the pipeline, and ends when nobody has dictated for a while.
///
/// It holds no iOS calls, so ios/tests/SessionControllerTests.swift runs it on Linux.
@MainActor
final class SessionController {
  struct Parts {
    let capture: Capture
    let pipeline: DictationPipeline
    let channel: IPCChannel
    let defaults: UserDefaults
    let settings: AppSettings
    let results: PendingResultStore
    /// Gets the speech model ready; called when a session opens.
    let warmUp: @Sendable () async -> Void
    /// Drops the speech model when the session ends.
    let coolDown: @Sendable () async -> Void
    /// Silero's voice scores for the speech gate, or nil without the voice model.
    let voiceScores: @Sendable (DictationAudio) async -> [Float]?
    let voiceFrame: Int
    /// Keeps the app running until the returned closure is called, when the microphone no longer does.
    let stayAwake: @MainActor () -> () -> Void
  }

  /// A longer recording is stopped, and still transcribed: a forgotten one must not run on for ever.
  static let longestTake: TimeInterval = 5 * 60
  static let maxLevels = 32

  private struct Take {
    let start: StartDictation
    let options: DictationOptions
    let began: Date
    var levels: [Float] = []
  }

  private let parts: Parts
  private(set) var phase = SessionState.Phase.off { didSet { if phase != oldValue { onChange?() } } }
  private(set) var failure: DictationError? { didSet { onChange?() } }
  var onChange: (() -> Void)?
  var onTimings: ((DictationTimings) -> Void)?
  var now: () -> Date = Date.init

  private var take: Take?
  /// The dictation to begin as soon as the microphone is on and the one before is done; `gate` drops it when it was
  /// stopped or replaced meanwhile.
  private var pendingStart: IPCChannel.Received<StartDictation>?
  private var gate = KeyboardRecordingStartupGate()
  /// The newest start message that was dealt with, so that one message starts one recording.
  private var answered: UUID?
  private var stopped: UUID?
  private var opening = false
  /// The session ends once the text of the running dictation is delivered.
  private var closesWhenDone = false
  private var lastUse = Date.distantPast

  init(_ parts: Parts) {
    self.parts = parts
    parts.capture.onLevels = { [weak self] in self?.add(levels: $0) }
    parts.capture.onLost = { [weak self] in self?.lostMicrophone() }
    parts.channel.observe(StartDictation.self) { [weak self] _ in
      MainActor.assumeIsolated { self?.look(for: StartDictation.self) }
    }
    parts.channel.observe(StopDictation.self) { [weak self] _ in
      MainActor.assumeIsolated { self?.look(for: StopDictation.self) }
    }
    // What an app that was killed in a session left behind.
    SessionHeartbeat.stop(in: parts.defaults)
    tell(.off)
  }

  // MARK: - Opening and ending

  /// The keyboard opened the app, or the person started a session in it. A start message that came with it begins its
  /// recording at once.
  func open() async {
    guard phase == .off else { return look(for: StartDictation.self) }
    // A message that came with no session, and no link after it, must not start a recording minutes later.
    if let start = pendingStart, !isFresh(start) { pendingStart = nil }
    _ = takeStart()  // before the wait: its stamp is only good for some seconds
    guard !opening else { return }
    opening = true
    failure = nil
    do {
      try await parts.capture.open()
    } catch {
      opening = false
      let pending = pendingStart?.message.dictation
      pendingStart = nil
      gate.reset()
      let isDenied = (error as? CaptureError) == .denied
      report(
        isDenied ? .microphoneDenied : .microphoneBusy, for: pending,
        isDenied ? "Allow the microphone for OpenWhispr Local in Settings." : "Another app is using the microphone.")
      return
    }
    opening = false
    closesWhenDone = false
    lastUse = now()
    SessionHeartbeat.beat(in: parts.defaults, now: now())
    phase = .ready
    tell(.ready)
    let warmUp = parts.warmUp
    Task.detached { await warmUp() }
    startPending()
  }

  /// Ends the session. A recording that is running is transcribed first.
  func end() {
    switch phase {
    case .off: return
    case .ready: close()
    case .recording:
      closesWhenDone = true
      finishTake()
    case .transcribing, .cleaning: closesWhenDone = true
    }
  }

  private func close() {
    take = nil
    gate.reset()
    parts.capture.close()
    SessionHeartbeat.stop(in: parts.defaults)
    phase = .off
    tell(.off)
    let pipeline = parts.pipeline, coolDown = parts.coolDown
    Task {
      await pipeline.sessionEnded()
      await coolDown()
    }
  }

  private func lostMicrophone() {
    if phase == .ready { close() } else { end() }
  }

  /// Once a second while a session runs (`SessionHeartbeat.interval`).
  func tick() {
    guard phase != .off else { return }
    SessionHeartbeat.beat(in: parts.defaults, now: now())
    switch phase {
    case .recording:
      // A Darwin notification can get lost.
      look(for: StopDictation.self, retry: false)
      if let take, phase == .recording, now().timeIntervalSince(take.began) >= Self.longestTake { finishTake() }
    case .ready:
      if now().timeIntervalSince(lastUse) >= parts.settings.idleTimeout { close() }
    default: break
    }
  }

  func memoryWarning() {
    let pipeline = parts.pipeline
    Task { await pipeline.memoryWarning() }
  }

  // MARK: - The keyboard's messages

  /// Deals with the newest message. The notification can arrive before its data: then look again for a second.
  private func look<M: IPCMessage>(for type: M.Type, retry: Bool = true) {
    func isDone() -> Bool {
      if type == StartDictation.self {
        guard takeStart() else { return false }
        startPending()
        return true
      }
      return takeStop()
    }
    if isDone() || !retry { return }
    Task {
      for _ in 0..<DarwinStartRequest.maxRechecks {
        try? await Task.sleep(nanoseconds: UInt64(DarwinStartRequest.recheckIntervalMs) * 1_000_000)
        if isDone() { return }
      }
    }
  }

  /// Notes a new, fresh start message as the one to begin next.
  private func takeStart() -> Bool {
    guard let start = parts.channel.latest(StartDictation.self), start.message.dictation != answered, isFresh(start)
    else { return false }
    let id = start.message.dictation
    answered = id
    pendingStart = start
    _ = gate.requestStart(jobId: id.uuidString, isReady: false, stopRequested: isStopped(id))
    return true
  }

  private func isFresh(_ start: IPCChannel.Received<StartDictation>) -> Bool {
    DarwinStartRequest.isFresh(stampMs: start.sentAt.epochMs, nowMs: now().millisecondsSince1970)
  }

  /// Whether the keyboard has already asked to stop this dictation.
  private func isStopped(_ id: UUID) -> Bool {
    parts.channel.latest(StopDictation.self)?.message.dictation == id
  }

  private func startPending() {
    guard phase == .ready, let start = pendingStart?.message else { return }
    pendingStart = nil
    guard gate.release(
      currentJobId: start.dictation.uuidString, stopRequested: isStopped(start.dictation), cancelled: false)
    else { return }
    var options = parts.settings.dictationOptions
    options.language = start.language
    options.mode = start.mode
    take = Take(start: start, options: options, began: now())
    parts.capture.begin()
    phase = .recording
    tell(.recording)
    let pipeline = parts.pipeline
    Task { [options] in await pipeline.prepare(options) }
  }

  /// The stop names its dictation, so one for another dictation, or from another app, stops nothing.
  private func takeStop() -> Bool {
    guard let id = parts.channel.latest(StopDictation.self)?.message.dictation, id != stopped else { return false }
    guard phase == .recording, take?.start.dictation == id else { return false }
    stopped = id
    finishTake()
    return true
  }

  private func add(levels: [Float]) {
    guard phase == .recording, var take else { return }
    take.levels = Array((take.levels + levels).suffix(Self.maxLevels))
    self.take = take
    try? parts.channel.send(AudioLevels(dictation: take.start.dictation, levels: take.levels), at: now())
  }

  // MARK: - One recording

  private func finishTake() {
    guard phase == .recording, let take else { return }
    let audio = parts.capture.finish()
    phase = .transcribing
    tell(.transcribing)
    let release = parts.stayAwake()
    Task {
      await process(audio, take)
      self.take = nil
      lastUse = now()
      if closesWhenDone {
        close()
      } else {
        phase = .ready
        tell(.ready)
        // A start that came while this one was worked on.
        startPending()
      }
      release()
    }
  }

  private func process(_ audio: DictationAudio, _ take: Take) async {
    let id = take.start.dictation
    let clock = StepClock()
    let scores = audio.duration >= SpeechGate.shortestTake ? await parts.voiceScores(audio) : nil
    let verdict = SpeechGate.check(audio, scores: scores, frameSamples: parts.voiceFrame)
    clock.mark(.gate)
    let speech: DictationAudio
    switch verdict {
    case .discard: return
    case .noSpeech: return report(.noSpeech, for: id, "No speech was heard.")
    case .transcribe(let audio): speech = audio
    }
    let results = parts.results
    do {
      let outcome = try await parts.pipeline.run(speech, options: take.options) { step in
        guard case .cleaning(let raw) = step else { return }
        clock.mark(.transcribed)
        // Before anything else: from here on the words outlive the app.
        try? results.saveRaw(raw, dictation: id)
        Task { @MainActor [weak self] in self?.startedCleaning(id) }
      }
      clock.mark(outcome.raw.isEmpty || take.options.mode == .raw ? .transcribed : .cleaned)
      guard !outcome.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        // Nothing to insert, so nothing to keep either: only filler words were said.
        try? results.confirm(id)
        return report(.noSpeech, for: id, "No speech was heard.")
      }
      _ = try results.deliver(DictationResult(dictation: id, outcome: outcome), over: parts.channel, now: now())
      onTimings?(DictationTimings(
        date: now(), mode: take.options.mode, audioSeconds: audio.duration, speechSeconds: speech.duration,
        words: outcome.text.split(whereSeparator: \.isWhitespace).count, usedVoiceModel: scores != nil,
        gateSeconds: clock.seconds(.gate), transcribeSeconds: clock.seconds(.transcribed),
        cleanSeconds: clock.seconds(.cleaned), notes: outcome.notes.map(\.message)))
    } catch is NoSpeechModel {
      report(.noSpeechModel, for: id, "Download the speech model in OpenWhispr Local first.")
    } catch {
      report(.transcriptionFailed, for: id, "Transcription failed: \(error.localizedDescription)")
    }
  }

  private func startedCleaning(_ id: UUID) {
    guard phase == .transcribing, take?.start.dictation == id else { return }
    phase = .cleaning
    tell(.cleaning)
  }

  // MARK: - Telling the keyboard

  private func tell(_ phase: SessionState.Phase) {
    let id = phase == .off || phase == .ready ? nil : take?.start.dictation
    try? parts.channel.send(SessionState(phase: phase, dictation: id), at: now())
  }

  private func report(_ code: DictationError.Code, for id: UUID?, _ message: String) {
    let error = DictationError(dictation: id, code: code, message: message)
    failure = error
    try? parts.channel.send(error, at: now())
  }
}
