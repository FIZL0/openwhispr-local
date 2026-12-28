import Foundation

/// Where a dictation's sound comes from: the microphone, or a test wav (Microphone.swift).
@MainActor
protocol Capture: AnyObject {
  /// Turns the microphone on. It stays on until `close`, which is what keeps the app alive in the background.
  func open() async throws
  /// Keeps the sound from here on.
  func begin()
  /// The sound since `begin`, up to this moment: it waits for the piece the microphone is still filling.
  func finish() async -> DictationAudio
  /// The sound since `begin` from this sample on, as far as it is there. The recording goes on.
  func sound(from start: Int) -> [Float]
  func close()
  /// Lets go of the microphone iOS took, and still listens for `onBack`.
  func pause()
  /// New levels (`AudioLevels`) of the running dictation, oldest first.
  var onLevels: (([Float]) -> Void)? { get set }
  /// iOS took the microphone away: a call, Siri, a restart of its audio service. What was recorded is still there.
  var onLost: (() -> Void)? { get set }
  /// After `onLost`: the microphone can be had again.
  var onBack: (() -> Void)? { get set }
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
    /// False when nothing here can transcribe: no Ribbon 1 and no server.
    let canTranscribe: @Sendable () -> Bool
    /// Gets the speech model ready; called when a session opens.
    let warmUp: @Sendable () async -> Void
    /// Drops the speech model when the session ends.
    let coolDown: @Sendable () async -> Void
    /// Silero's voice scores for the speech gate, or nil without the voice model.
    let voiceScores: @Sendable (DictationAudio) async -> [Float]?
    let voiceFrame: Int
    /// Keeps the app running until the returned closure is called, when the microphone no longer does.
    let stayAwake: @MainActor () -> () -> Void
    /// When the cleanup model is dropped and may load again.
    var residency = CleanupResidency()
  }

  /// A longer recording is stopped, and still transcribed: a forgotten one must not run on for ever.
  static let longestTake: TimeInterval = 5 * 60
  static let maxLevels = 32
  private static let noModelMessage = "Download the speech model in OpenWhispr Local first."

  private struct Take {
    let start: StartDictation
    let options: DictationOptions
    let began: Date
    var levels: [Float] = []
    /// With "Clean up while I talk" on.
    var live: LiveChunks?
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
  /// The last session's models being dropped. The next session waits for it, or it would lose its own.
  private var teardown: Task<Void, Never>?
  private var lastUse = Date.distantPast
  private let warm = WarmMic()
  private var resuming = false
  /// Between two tries to get the microphone back.
  var retryDelay: TimeInterval = 1

  init(_ parts: Parts) {
    self.parts = parts
    parts.capture.onLevels = { [weak self] in self?.add(levels: $0) }
    parts.capture.onLost = { [weak self] in self?.lostMicrophone() }
    parts.capture.onBack = { [weak self] in self?.microphoneIsBack() }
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
    await openMicrophone()
  }

  /// `byItself`: after an interruption, with nobody waiting for it.
  private func openMicrophone(byItself: Bool = false) async {
    guard !opening else { return }
    opening = true
    if !byItself { failure = nil }
    await teardown?.value
    do {
      try await parts.capture.open()
    } catch {
      opening = false
      let pending = pendingStart?.message.dictation
      pendingStart = nil
      gate.reset()
      if warm.isAway { parts.capture.pause() }
      // A start can have come meanwhile, and its keyboard waits for an answer.
      if byItself, pending == nil { return }
      let isDenied = (error as? CaptureError) == .denied
      report(
        isDenied ? .microphoneDenied : .microphoneBusy, for: pending,
        isDenied ? "Allow the microphone for OpenWhispr Local in Settings." : "Another app is using the microphone.")
      return
    }
    opening = false
    closesWhenDone = false
    // After an interruption the rest of the idle time counts on.
    if !byItself { lastUse = now() }
    warm.settled()
    SessionHeartbeat.beat(in: parts.defaults, now: now())
    phase = .ready
    tell(.ready)
    let warmUp = parts.warmUp
    Task.detached { await warmUp() }
    startPending()
  }

  /// Ends the session. A recording that is running is transcribed first.
  func end() {
    if warm.isAway { stopWaiting() }
    finishSession()
  }

  private func finishSession() {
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
    if warm.isAway { parts.capture.pause() } else { parts.capture.close() }
    SessionHeartbeat.stop(in: parts.defaults)
    phase = .off
    tell(.off)
    let pipeline = parts.pipeline, coolDown = parts.coolDown
    teardown = Task {
      await pipeline.sessionEnded()
      await coolDown()
    }
    resume()
  }

  // MARK: - Interruptions

  /// What was said is transcribed and delivered, then the session is off until the microphone is back.
  private func lostMicrophone() {
    guard phase != .off else { return }
    // Not when the person has already ended the session, and only its last text is still on the way.
    if warm.isAway || !closesWhenDone { warm.lost(stayAwake: parts.stayAwake) }
    finishSession()
  }

  private func microphoneIsBack() {
    warm.cameBack()
    resume()
  }

  /// Starts the session again when the microphone is back and the idle time has not run out.
  private func resume() {
    guard warm.isBack, phase == .off, !resuming else { return }
    guard now().timeIntervalSince(lastUse) < parts.settings.idleTimeout else { return stopWaiting() }
    resuming = true
    let release = parts.stayAwake()
    Task {
      for attempt in 0..<WarmMic.tries {
        if attempt > 0 { try? await Task.sleep(nanoseconds: UInt64(retryDelay * 1_000_000_000)) }
        // The keyboard may have started it, or the person ended it.
        guard warm.isBack, phase == .off else { break }
        await openMicrophone(byItself: true)
        if phase != .off { break }
      }
      resuming = false
      if phase == .off { warm.refused() }
      release()
    }
  }

  private func stopWaiting() {
    warm.settled()
    if phase == .off { parts.capture.close() }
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
      if now().timeIntervalSince(lastUse) >= parts.settings.idleTimeout {
        close()
      } else if parts.residency.isIdleUnloadDue(
        lastUse: lastUse, now: now(), limit: parts.settings.cleanupIdleTimeout)
      {
        let pipeline = parts.pipeline
        Task { await pipeline.unloadIdleModel() }
      }
    default: break
    }
  }

  /// The cleanup model goes now, or once the text of the running dictation is delivered.
  func memoryWarning() {
    // The whole recording is run after the stop instead.
    if phase == .recording { take?.live?.cancel() }
    guard parts.residency.memoryWarning(now: now()) else { return }
    Task { await dropCleanupModel() }
  }

  private func dropCleanupModel() async {
    if let model = await parts.pipeline.memoryWarning() { parts.residency.didDrop(model) }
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
    // Said before the person speaks, not after.
    guard parts.canTranscribe() else { return report(.noSpeechModel, for: start.dictation, Self.noModelMessage) }
    var options = parts.settings.dictationOptions
    options.language = start.language
    options.mode = start.mode
    take = Take(start: start, options: options, began: now())
    if parts.settings.cleansWhileTalking, LiveChunks.applies(to: options) {
      take?.live = LiveChunks(
        pipeline: parts.pipeline, options: options, voiceScores: parts.voiceScores, voiceFrame: parts.voiceFrame)
    }
    parts.capture.begin()
    phase = .recording
    tell(.recording)
    let pipeline = parts.pipeline
    Task { [options] in await pipeline.prepare(options) }
  }

  /// The stop names its dictation, so one for another dictation, or from another app, stops nothing.
  private func takeStop() -> Bool {
    guard let stop = parts.channel.latest(StopDictation.self)?.message, stop.dictation != stopped else { return false }
    guard phase == .recording, take?.start.dictation == stop.dictation else { return false }
    stopped = stop.dictation
    finishTake(isDiscarded: stop.isDiscarded)
    return true
  }

  private func add(levels: [Float]) {
    guard phase == .recording, var take else { return }
    take.levels = Array((take.levels + levels).suffix(Self.maxLevels))
    self.take = take
    if let live = take.live { live.hear(parts.capture.sound(from: live.heard)) }
    try? parts.channel.send(AudioLevels(dictation: take.start.dictation, levels: take.levels), at: now())
  }

  // MARK: - One recording

  private func finishTake(isDiscarded: Bool = false) {
    guard phase == .recording, let take else { return }
    let length = now().timeIntervalSince(take.began)
    let clock = StepClock(), liveClock = StepClock()
    if isDiscarded { take.live?.cancel() }
    phase = .transcribing
    tell(.transcribing)
    let release = parts.stayAwake()
    parts.residency.useBegan()
    Task {
      let audio = await parts.capture.finish()
      if isStalled(audio, length: length) {
        take.live?.cancel()
        // The next session starts the microphone afresh.
        closesWhenDone = true
        if !isDiscarded {
          report(.microphoneBusy, for: take.start.dictation, "The microphone gave no sound. Try again.")
        }
      } else if !isDiscarded {
        if await !processLive(audio, take, liveClock) { await process(audio, take, clock) }
      }
      if parts.residency.useEnded() { await dropCleanupModel() }
      self.take = nil
      lastUse = now()
      if closesWhenDone {
        let waiting = pendingStart?.message.dictation
        pendingStart = nil
        close()
        // It came too late for this session, and the keyboard waits for an answer.
        if let waiting { report(.microphoneBusy, for: waiting, "The session has just ended. Tap again.") }
      } else {
        phase = .ready
        tell(.ready)
        // A start that came while this one was worked on.
        startPending()
      }
      release()
    }
  }

  private func isStalled(_ audio: DictationAudio, length: TimeInterval) -> Bool {
    let outcome = RecordingStopPolicy.evaluate(
      isAudioInterruption: false, cancelRequested: false, writtenFrames: Int64(audio.samples.count),
      capturedAudioMs: audio.duration * 1000, durationMs: Int64(length * 1000),
      minSpeechDurationMs: SpeechGate.shortestTake * 1000)
    if case .stalledZeroFrames = outcome { return true }
    return false
  }

  /// Delivers what was worked on during the recording. False when the whole recording has to be run.
  private func processLive(_ audio: DictationAudio, _ take: Take, _ clock: StepClock) async -> Bool {
    guard let live = take.live else { return false }
    let id = take.start.dictation, results = parts.results
    let joined = await live.finish(audio, clock: clock) { [weak self] raw in
      try? results.saveRaw(raw, dictation: id)
      Task { @MainActor in if !live.isCancelled { self?.startedCleaning(id) } }
    }
    guard let joined else {
      if live.count > 0 { await parts.pipeline.tellStepAgain() }
      // The last stretch may have got as far as its cleanup.
      if phase == .cleaning {
        phase = .transcribing
        tell(.transcribing)
      }
      return false
    }
    do {
      try deliver(
        joined.outcome, of: take, audio: audio, speechSeconds: joined.speechSeconds,
        usedVoiceModel: joined.usedVoiceModel, clock)
      return true
    } catch { return false }
  }

  private func process(_ audio: DictationAudio, _ take: Take, _ clock: StepClock) async {
    let id = take.start.dictation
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
      // The text pass and cleanup never empty a transcript that has words, so nothing was heard.
      guard !outcome.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        return report(.noSpeech, for: id, "No speech was heard.")
      }
      try deliver(
        outcome, of: take, audio: audio, speechSeconds: speech.duration, usedVoiceModel: scores != nil, clock)
    } catch is NoSpeechModel {
      report(.noSpeechModel, for: id, Self.noModelMessage)
    } catch {
      report(.transcriptionFailed, for: id, "Transcription failed: \(error.localizedDescription)")
    }
  }

  private func deliver(
    _ outcome: DictationOutcome, of take: Take, audio: DictationAudio, speechSeconds: Double, usedVoiceModel: Bool,
    _ clock: StepClock
  ) throws {
    let id = take.start.dictation, results = parts.results
    // The person discarded it just after the recording had stopped by itself.
    if let stop = parts.channel.latest(StopDictation.self)?.message, stop.dictation == id, stop.isDiscarded {
      return try results.confirm(id)
    }
    _ = try results.deliver(DictationResult(dictation: id, outcome: outcome), over: parts.channel, now: now())
    onTimings?(DictationTimings(
      date: now(), mode: take.options.mode, audioSeconds: audio.duration, speechSeconds: speechSeconds,
      words: outcome.text.split(whereSeparator: \.isWhitespace).count, usedVoiceModel: usedVoiceModel,
      gateSeconds: clock.seconds(.gate), transcribeSeconds: clock.seconds(.transcribed),
      cleanSeconds: clock.seconds(.cleaned), notes: outcome.notes.map(\.message), live: take.live?.note))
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
