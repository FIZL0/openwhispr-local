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
    /// Where a recording that gave no text goes; nil keeps none.
    var recordings: KeptRecordings?
    /// Lets go of a voice detector that hangs, so that the next dictation loads it afresh.
    var giveUpVoiceDetector: @Sendable () async -> Void = {}
    var limits = SpeechLimits()
    /// Keeps the app running after a cleanup for the keyboard; nil: it does not stay ready.
    var silence: Silence?

    /// `voiceScores` for a limited time. Without them the speech gate goes by loudness.
    func timedVoiceScores(_ audio: DictationAudio) async -> [Float]? {
      let voiceScores = self.voiceScores
      do { return try await withDeadline(limits.voice(for: audio)) { await voiceScores(audio) } } catch {
        if error is DeadlineExceeded { await giveUpVoiceDetector() }
        return nil
      }
    }
  }

  /// A longer recording is stopped, and still transcribed: a forgotten one must not run on for ever.
  static let longestTake: TimeInterval = 5 * 60
  /// Ribbon 1 takes this long only when it loads slowly or hangs: the recording then goes to disk, so that it is still
  /// there when the app is closed meanwhile.
  static let saveAfter: TimeInterval = 4
  private static let noModelMessage = "Download the speech model in OpenWhispr Local first."

  private struct Take {
    let start: StartDictation
    let options: DictationOptions
    let began: Date
    /// With "Clean up while I talk" on.
    var live: LiveChunks?
    /// The whole recording, once it has ended.
    var audio: DictationAudio?
    /// The whole transcript, once it is there.
    var raw: String?
    /// The recording is on disk, and whether it stays there when this is over.
    var isSaved = false, isKept = false
  }

  /// The recording that is being turned into text. Whoever takes it out of `work` ends it, so it ends once.
  private struct Work {
    let dictation: UUID
    let began: Date
    /// Lets the app sleep again.
    let release: () -> Void
    var task: Task<Void, Never>?
    /// The person no longer waits for its text.
    var isCancelled = false
  }

  private let parts: Parts
  private(set) var phase = SessionState.Phase.off { didSet { if phase != oldValue { onChange?() } } }
  private(set) var failure: DictationError? { didSet { onChange?() } }
  var onChange: (() -> Void)?
  var onTimings: ((DictationTimings) -> Void)?
  var now: () -> Date = Date.init

  private var take: Take?
  private var work: Work?
  /// The last one that was ended without a transcript while it was still worked on.
  private var abandoned: UUID?
  /// Kept recordings that are being tried again.
  private var retrying: Set<UUID> = []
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
  private var ready: StayReady?
  private var resuming = false
  /// Between two tries to get the microphone back.
  var retryDelay: TimeInterval = 1

  init(_ parts: Parts) {
    self.parts = parts
    if let silence = parts.silence {
      let settings = parts.settings
      ready = StayReady(
        sound: silence, defaults: parts.defaults,
        duration: { settings.pickedPolishedCleanup == .inKeyboard ? 0 : settings.staysReadyFor },
        stayAwake: parts.stayAwake)
    }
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

  /// The app keeps running for the keyboard's next cleanup, with no session.
  var isStayingReady: Bool { ready?.isOn ?? false }
  var onLog: ((String) -> Void)? {
    get { ready?.onLog }
    set { ready?.onLog = newValue }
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

  /// The keyboard has a transcript to clean up, for which the microphone stays off. It opened the app for that, unless the
  /// app stayed ready. False when there is none: any app or page can open the link.
  func openForCleanup() async -> Bool {
    // The last session's end would take the cleanup model away again.
    if let teardown { try? await withDeadline(parts.limits.teardown) { await teardown.value } }
    for check in 0...DarwinStartRequest.maxRechecks {
      // The link can come before the message.
      if check > 0 { try? await Task.sleep(nanoseconds: UInt64(DarwinStartRequest.recheckIntervalMs) * 1_000_000) }
      _ = takeStart()
      if phase == .ready {
        startPending()
      } else if phase == .off, !opening, let start = pendingStart, isFresh(start), let heard = start.message.heard {
        pendingStart = nil
        guard gate.release(
          currentJobId: start.message.dictation.uuidString, stopRequested: isStopped(start.message.dictation),
          cancelled: false)
        else { return false }
        closesWhenDone = true
        ready?.use(at: now())
        SessionHeartbeat.beat(in: parts.defaults, now: now())
        cleanUp(start.message, heard: heard)
      }
      if take?.start.heard != nil { return true }
    }
    return false
  }

  /// `byItself`: after an interruption, with nobody waiting for it.
  private func openMicrophone(byItself: Bool = false) async {
    guard !opening else { return }
    opening = true
    // The microphone keeps the app running from here on.
    ready?.end()
    if !byItself { failure = nil }
    // Not for ever: what hangs in the last session was let go of at its end, and does not touch this one.
    if let teardown { try? await withDeadline(parts.limits.teardown) { await teardown.value } }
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
    ready?.end()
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
    // Closing it would end the silence too, and after a cleanup alone it was never open.
    if warm.isAway { parts.capture.pause() } else if !isStayingReady { parts.capture.close() }
    SessionHeartbeat.stop(in: parts.defaults)
    phase = .off
    tell(.off)
    let pipeline = parts.pipeline, coolDown = parts.coolDown
    teardown = Task {
      // Side by side: one that hangs must not make the other come late, into the next session.
      async let cleaner: Void = pipeline.sessionEnded()
      await coolDown()
      await cleaner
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

  /// Once a second while a session runs or the app stays ready (`SessionHeartbeat.interval`).
  func tick() {
    ready?.tick(now: now())
    guard phase != .off else {
      // A Darwin notification can get lost.
      if isStayingReady { look(for: StartDictation.self, retry: false) }
      return
    }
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
    case .transcribing, .cleaning:
      look(for: StopDictation.self, retry: false)
      saveRecording()
      endWorkThatHangs()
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
    if phase == .off, isStayingReady, pendingStart?.message.heard != nil {
      Task { await openForCleanup() }
      return
    }
    guard phase == .ready, let start = pendingStart?.message else { return }
    pendingStart = nil
    guard gate.release(
      currentJobId: start.dictation.uuidString, stopRequested: isStopped(start.dictation), cancelled: false)
    else { return }
    if let heard = start.heard { return cleanUp(start, heard: heard) }
    // Said before the person speaks, not after.
    guard parts.canTranscribe() else { return report(.noSpeechModel, for: start.dictation, Self.noModelMessage) }
    var options = parts.settings.dictationOptions
    options.language = start.language
    options.mode = start.mode
    take = Take(start: start, options: options, began: now())
    if parts.settings.cleansWhileTalking, LiveChunks.applies(to: options) {
      take?.live = LiveChunks(
        pipeline: parts.pipeline, options: options, voiceScores: { [parts] in await parts.timedVoiceScores($0) },
        voiceFrame: parts.voiceFrame)
    }
    parts.capture.begin()
    phase = .recording
    tell(.recording)
    let pipeline = parts.pipeline
    Task { [options] in await pipeline.prepare(options) }
  }

  /// The stop names its dictation, so one for another dictation, or from another app, stops nothing.
  private func takeStop() -> Bool {
    guard let stop = parts.channel.latest(StopDictation.self)?.message else { return false }
    if stop.isCancelled { return takeCancel(stop.dictation) }
    guard stop.dictation != stopped else { return false }
    guard phase == .recording, take?.start.dictation == stop.dictation else { return false }
    stopped = stop.dictation
    finishTake(isDiscarded: stop.isDiscarded)
    return true
  }

  private func takeCancel(_ id: UUID) -> Bool {
    if phase == .recording, take?.start.dictation == id {
      // It took the place of the stop just before it.
      stopped = id
      finishTake()
    }
    guard isWorking(on: id) else { return false }
    work?.isCancelled = true
    endCancelledWork()
    return true
  }

  private func add(levels: [Float]) {
    guard phase == .recording, let take else { return }
    if let live = take.live { live.hear(parts.capture.sound(from: live.heard)) }
    try? parts.channel.send(AudioLevels(dictation: take.start.dictation, levels: levels), at: now())
  }

  // MARK: - What the keyboard heard itself

  private func cleanUp(_ start: StartDictation, heard: String) {
    var options = parts.settings.dictationOptions
    options.language = start.language
    options.mode = start.mode
    let take = Take(start: start, options: options, began: now(), audio: DictationAudio(samples: []), raw: heard)
    self.take = take
    let id = start.dictation, clock = StepClock()
    work = Work(dictation: id, began: now(), release: parts.stayAwake())
    parts.residency.useBegan()
    phase = .cleaning
    tell(.cleaning)
    let task = Task { [options] in
      let outcome = await parts.pipeline.cleanUp(heard: heard, options: options)
      clock.mark(.cleaned)
      guard isWorking(on: id), let work = self.work else { return }
      // For the setup's try-it step, before the text is in the field.
      KeyboardOutcomeNote(dictation: id, mode: start.mode, notes: outcome.notes).save(in: parts.defaults)
      // When this fails, the raw text the keyboard saved is inserted.
      try? deliver(
        outcome, of: take, audio: DictationAudio(samples: []), speechSeconds: 0, usedVoiceModel: false, clock)
      self.work = nil
      if parts.residency.useEnded() {
        try? await withDeadline(parts.limits.teardown) { await self.dropCleanupModel() }
      }
      endTake(work)
    }
    work?.task = task
  }

  // MARK: - One recording

  private func finishTake(isDiscarded: Bool = false) {
    guard phase == .recording, let take else { return }
    let length = now().timeIntervalSince(take.began)
    let clock = StepClock(), liveClock = StepClock()
    if isDiscarded { take.live?.cancel() }
    phase = .transcribing
    tell(.transcribing)
    let id = take.start.dictation
    work = Work(dictation: id, began: now(), release: parts.stayAwake())
    parts.residency.useBegan()
    let task = Task {
      let audio = await parts.capture.finish()
      guard isWorking(on: id) else { return }
      self.take?.audio = audio
      if isStalled(audio, length: length) {
        take.live?.cancel()
        // The next session starts the microphone afresh.
        closesWhenDone = true
        if !isDiscarded {
          report(.microphoneBusy, for: take.start.dictation, "The microphone gave no sound. Try again.")
        }
      } else if work?.isCancelled == true {
        return endCancelledWork()
      } else if !isDiscarded {
        if await !processLive(audio, take, liveClock) { await process(audio, take, clock) }
      }
      guard isWorking(on: id), let work = self.work else { return }
      self.work = nil
      if parts.residency.useEnded() {
        try? await withDeadline(parts.limits.teardown) { await self.dropCleanupModel() }
      }
      endTake(work)
    }
    work?.task = task
  }

  /// Stops the work the person cancelled, without waiting for what hangs in it, and leaves what was said in Recent: the
  /// words when they are there, else the recording.
  private func endCancelledWork() {
    // The recording's sound is still to come: `finishTake` calls this again then.
    guard let work, work.isCancelled, let take, take.audio != nil else { return }
    self.work = nil
    work.task?.cancel()
    take.live?.cancel()
    if parts.residency.useEnded() { Task { await dropCleanupModel() } }
    if take.raw == nil {
      // It may be what hangs. It is small and loads fast.
      let giveUpVoiceDetector = parts.giveUpVoiceDetector
      Task { await giveUpVoiceDetector() }
    }
    if !keepRaw(of: take) {
      keepRecording()
      if self.take?.isKept == true { abandoned = work.dictation }
    }
    endTake(work)
  }

  private func isWorking(on id: UUID) -> Bool { work?.dictation == id }

  /// The recording has been dealt with: on to the next one, or the session ends.
  private func endTake(_ work: Work) {
    if let take, take.isSaved, !take.isKept { try? parts.recordings?.delete(work.dictation) }
    take = nil
    lastUse = now()
    if isStayingReady { ready?.use(at: lastUse) }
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
    work.release()
  }

  /// Each step has a limit of its own. This is for a hang that none of them ends: it runs on the main thread, so it
  /// needs none of the threads that hung models hold. What the work still gives after this counts no more.
  private func endWorkThatHangs() {
    guard let work, let take, now().timeIntervalSince(work.began) >= parts.limits.whole(for: take.audio?.duration ?? 0)
    else { return }
    self.work = nil
    take.live?.cancel()
    if parts.residency.useEnded() { Task { await dropCleanupModel() } }
    if !isDiscarded(work.dictation) {
      if !deliverRaw(of: take) {
        abandoned = work.dictation
        keepRecording()
        reportNoText(DeadlineExceeded(), for: work.dictation)
      }
    }
    endTake(work)
  }

  /// The person discarded it just after the recording had stopped by itself.
  private func isDiscarded(_ id: UUID) -> Bool {
    guard let stop = parts.channel.latest(StopDictation.self)?.message else { return false }
    return stop.dictation == id && stop.isDiscarded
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
      Task { @MainActor in if !live.isCancelled { self?.startedCleaning(id, raw: raw) } }
    }
    guard let joined else {
      if live.count > 0 { await parts.pipeline.tellStepAgain() }
      // The last stretch may have got as far as its cleanup.
      if phase == .cleaning, isWorking(on: id) {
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
    let scores = audio.duration >= SpeechGate.shortestTake ? await parts.timedVoiceScores(audio) : nil
    guard isWorking(on: id) else { return }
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
        Task { @MainActor [weak self] in self?.startedCleaning(id, raw: raw) }
      }
      guard isWorking(on: id) else { return }
      clock.mark(outcome.raw.isEmpty || take.options.mode == .raw ? .transcribed : .cleaned)
      // The text pass and cleanup never empty a transcript that has words, so nothing was heard.
      guard !outcome.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        return report(.noSpeech, for: id, "No speech was heard.")
      }
      try deliver(
        outcome, of: take, audio: audio, speechSeconds: speech.duration, usedVoiceModel: scores != nil, clock)
    } catch {
      guard isWorking(on: id), !isDiscarded(id) else { return }
      // "Clean up while I talk" may have heard it all before the whole recording was run.
      if let take = self.take, deliverRaw(of: take) { return }
      keepRecording()
      reportNoText(error, for: id)
    }
  }

  /// Inserts the transcript as it was heard, when there is one.
  private func deliverRaw(of take: Take) -> Bool {
    guard let outcome = asHeard(take, notes: [.cleanupTimedOut]) else { return false }
    let result = DictationResult(dictation: take.start.dictation, outcome: outcome)
    return (try? parts.results.deliver(result, over: parts.channel, now: now())) != nil
  }

  /// Puts the transcript in Recent, where no keyboard inserts it, when there is one.
  private func keepRaw(of take: Take) -> Bool {
    guard let outcome = asHeard(take, notes: []) else { return false }
    return (try? parts.results.keep(
      outcome, dictation: take.start.dictation, saidAt: take.began, now: now())) != nil
  }

  private func asHeard(_ take: Take, notes: [DictationNote]) -> DictationOutcome? {
    take.raw.map {
      let text = TextPass(language: take.options.language, words: take.options.words).apply($0)
      return DictationOutcome(text: text, raw: $0, notes: notes)
    }
  }

  // MARK: - A recording that gave no text

  private func saveRecording() {
    guard phase == .transcribing, let work, now().timeIntervalSince(work.began) >= Self.saveAfter,
      take?.raw == nil, !isDiscarded(work.dictation)
    else { return }
    writeRecording()
  }

  private func keepRecording() {
    writeRecording()
    if take?.isSaved == true { take?.isKept = true }
  }

  private func writeRecording() {
    guard let take, !take.isSaved, let audio = take.audio, audio.duration >= SpeechGate.shortestTake,
      let recordings = parts.recordings
    else { return }
    let recording = KeptRecording(
      dictation: take.start.dictation, language: take.options.language, mode: take.options.mode, recordedAt: take.began,
      seconds: audio.duration)
    self.take?.isSaved = (try? recordings.keep(audio, as: recording)) != nil
  }

  private func reportNoText(_ error: Error, for id: UUID) {
    let isKept = take?.isKept ?? false
    let kept = isKept ? " The recording is in Recent." : ""
    switch error {
    case is NoSpeechModel: report(.noSpeechModel, for: id, Self.noModelMessage + kept)
    case is DeadlineExceeded:
      report(.transcriptionFailed, for: id, "Turning speech into text took too long." + (isKept ? kept : " Try again."))
    default: report(.transcriptionFailed, for: id, "Transcription failed: \(error.localizedDescription)" + kept)
    }
  }

  /// Turns a kept recording into text, which then is in Recent. Returns what went wrong, for the person; the recording
  /// then stays. With no session on, the caller holds the speech model.
  func retry(_ recording: KeptRecording) async -> String? {
    guard let recordings = parts.recordings else { return nil }
    guard !isWorking(on: recording.dictation), retrying.insert(recording.dictation).inserted else {
      return "This recording is being turned into text already."
    }
    let release = parts.stayAwake()
    defer {
      retrying.remove(recording.dictation)
      release()
    }
    parts.residency.useBegan()
    let problem = await text(of: recording, in: recordings)
    if parts.residency.useEnded() { await dropCleanupModel() }
    // Nobody else would drop the cleanup model.
    if phase == .off { await parts.pipeline.sessionEnded() }
    return problem
  }

  private func text(of recording: KeptRecording, in recordings: KeptRecordings) async -> String? {
    let id = recording.dictation
    guard let audio = await Task.detached(operation: { try? recordings.audio(of: id) }).value else {
      return "The recording could not be read."
    }
    let scores = await parts.timedVoiceScores(audio)
    guard case .transcribe(let speech) = SpeechGate.check(audio, scores: scores, frameSamples: parts.voiceFrame) else {
      return "No speech was heard."
    }
    var options = parts.settings.dictationOptions
    options.language = recording.language
    options.mode = recording.mode
    do {
      let outcome = try await parts.pipeline.run(speech, options: options)
      if outcome.raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "No speech was heard." }
      // The text first: the recording goes only once it is safe.
      try parts.results.keep(outcome, dictation: id, saidAt: recording.recordedAt, now: now())
      try? recordings.delete(id)
      return nil
    } catch is NoSpeechModel {
      return Self.noModelMessage
    } catch is DeadlineExceeded {
      return "Turning speech into text took too long. Try again."
    } catch {
      return "Transcription failed: \(error.localizedDescription)"
    }
  }

  private func deliver(
    _ outcome: DictationOutcome, of take: Take, audio: DictationAudio, speechSeconds: Double, usedVoiceModel: Bool,
    _ clock: StepClock
  ) throws {
    let id = take.start.dictation, results = parts.results
    guard isWorking(on: id) else { return }
    if isDiscarded(id) { return try results.confirm(id) }
    _ = try results.deliver(DictationResult(dictation: id, outcome: outcome), over: parts.channel, now: now())
    onTimings?(DictationTimings(
      date: now(), mode: take.options.mode, audioSeconds: audio.duration, speechSeconds: speechSeconds,
      words: outcome.text.split(whereSeparator: \.isWhitespace).count, usedVoiceModel: usedVoiceModel,
      gateSeconds: clock.seconds(.gate), transcribeSeconds: clock.seconds(.transcribed),
      cleanSeconds: clock.seconds(.cleaned), notes: outcome.notes.map(\.message),
      live: take.start.heard == nil ? take.live?.note : "heard by the keyboard"))
  }

  private func startedCleaning(_ id: UUID, raw: String) {
    // Its recording is kept in place of this: the keyboard must not insert it now.
    if id == abandoned { try? parts.results.confirm(id) }
    guard phase == .transcribing, take?.start.dictation == id else { return }
    take?.raw = raw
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
