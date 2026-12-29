import Foundation

/// What a capture says; `KeyboardWebCapture` is the one on the phone.
enum TakeEvent {
  /// The microphone is open, at this sample rate.
  case started(sampleRate: Double)
  /// 16-bit samples, one channel.
  case samples(Data)
  /// Another sound or a call took the microphone, or its page is gone.
  case lost(String)
  /// Everything recorded up to the stop has been handed over.
  case stopped
  /// It could not start.
  case failed(String)
}

@MainActor
protocol TakeCapture: AnyObject {
  var onEvent: ((TakeEvent) -> Void)? { get set }
  func start()
  /// `.stopped` follows, after the last samples.
  func stop()
  /// Lets the microphone go at once and says nothing more.
  func close()
}

/// What turns a take into text; `KeyboardTranscriber` is the one on the phone.
@MainActor
protocol TakeTranscriber: AnyObject {
  /// Whether it can be used now, or as soon as a load that is running ends.
  var canTranscribe: Bool { get }
  /// Loads its model ahead of its use, when there is room. Fine to call again.
  func load()
  /// The words as heard; empty when nobody spoke. Waits for a load that is running.
  func text(of audio: DictationAudio, language: String) async throws -> String
  func memoryWarning()
  func appear()
  func disappear()
}

/// Records a dictation in the keyboard itself, with the app closed, and turns it into text there. The sound goes to disk
/// as it comes, among the kept recordings (`KeptRecordings`), so it is in Recent whatever ends the keyboard, until its
/// text is in the field.
///
/// A hide or a lost microphone ends the take: iOS does not stop a hidden keyboard after a switch to another app, and
/// after an alarm no more sound comes, whatever WebKit says (docs/research/keyboard-recording.md).
///
/// It holds no UIKit and no WebKit, so ios/tests/KeyboardDictationTests.swift runs it on Linux.
@MainActor
final class KeyboardDictation {
  struct Conditions {
    /// iOS's major version. Before 26 the keyboard was never seen to record.
    var iOS: Int
    var hasFullAccess: Bool
    /// The person allowed the microphone for the app, which counts for its keyboard too.
    var isMicrophoneAllowed: Bool
    /// Polished is cleaned up in the app, so the app records it too.
    var mode: DictationMode
    /// `TakeTranscriber.canTranscribe`.
    var canTranscribe: Bool
    /// What iOS still lets the keyboard use, in bytes; 0 when it does not say.
    var freeMemory: Int

    /// For the web page and its first use, with some to spare. iOS ends a keyboard that goes over its limit.
    static let memoryNeeded = 32 * 1_048_576

    var canRecord: Bool {
      iOS >= 26 && hasFullAccess && isMicrophoneAllowed && mode == .raw && canTranscribe
        && (freeMemory == 0 || freeMemory >= Self.memoryNeeded)
    }
  }

  /// The microphone is open about 0.3 s after the tap. After this long the app is opened instead.
  static let startWait: TimeInterval = 3
  /// Samples come every 0.06 s. After this long without any the microphone is gone.
  static let silenceWait: TimeInterval = 2
  static let stopWait: TimeInterval = 1
  /// As in the app: a forgotten recording must not run on for ever.
  static let longestTake: TimeInterval = 5 * 60
  /// A later keyboard still turns a recording into text for this long.
  static let waitingFor: TimeInterval = 24 * 60 * 60

  private(set) var phase = DictationRemote.Phase.resting { didSet { if phase != oldValue { onChange?() } } }
  var onChange: (() -> Void)?
  /// The loudness of the newest sound, in decibels, as `AudioLevels` has it.
  var onLevels: (([Float]) -> Void)?
  /// A short line for the person.
  var onHint: ((String) -> Void)?
  /// The microphone could not be had here: the app has to record.
  var onCannotRecord: (() -> Void)?
  var makeCapture: (() -> TakeCapture?)?
  /// Puts the text in the field.
  var insert: ((PendingResult) -> Void)?
  /// The word list, for the text pass.
  var words: () -> [String] = { [] }
  var now: () -> Date = Date.init

  private let recordings: KeptRecordings
  private let results: PendingResultStore
  private let transcriber: TakeTranscriber
  /// The work on a text that still counts. Hiding the keyboard ends that: the next one does it again.
  private var work: UUID?
  /// What that work is still to give the text of.
  private var jobs: [Job] = []
  private var capture: TakeCapture?
  private var take: KeyboardTake?
  private var recording: KeptRecording?
  /// When the running phase, or the newest sound in it, began.
  private var lastSign = Date.distantPast

  init(recordings: KeptRecordings, results: PendingResultStore, transcriber: TakeTranscriber) {
    self.recordings = recordings
    self.results = results
    self.transcriber = transcriber
  }

  // MARK: - The keyboard comes and goes

  /// Loads the page before the first tap, which saves 0.1 s, and Ribbon 1. It does not touch the microphone.
  func prepare() {
    transcriber.load()
    guard capture == nil, let made = makeCapture?() else { return }
    made.onEvent = { [weak self] in self?.handle($0) }
    capture = made
  }

  /// Turns what the last keyboard left into text. A recording that can't be, or not any more, stays in Recent.
  func appear() {
    transcriber.appear()
    guard phase == .resting else { return }
    let waiting = recordings.list().filter { $0.waitsForKeyboard == true }
    let recent = waiting.filter { now().timeIntervalSince($0.recordedAt) < Self.waitingFor }
    let isUsed = !recent.isEmpty && transcriber.canTranscribe
    for recording in waiting where !isUsed || !recent.contains(recording) { stopWaiting(recording) }
    if isUsed {
      // In the order they were said.
      turnIntoText(recent.reversed().map { Job(recording: $0, end: $0.isWhole == true ? .done : .keyboardHid, inserts: isFresh($0)) })
    } else if !recent.isEmpty {
      onHint?(End.keyboardHid.reason + Self.inRecent)
    }
  }

  /// As with the app's texts: later the person may be in another field.
  private func isFresh(_ recording: KeptRecording) -> Bool {
    now().timeIntervalSince(recording.recordedAt) - recording.seconds <= PendingResult.redeliveryWindow
  }

  func disappear() {
    end(.keyboardHid)
    if work != nil {
      work = nil  // its recording still waits for a keyboard
      jobs = []
      phase = .resting
    }
    dropCapture()
    transcriber.disappear()
  }

  /// The page and the model can be made again; a recording goes on.
  func memoryWarning() {
    transcriber.memoryWarning()
    if phase == .resting { dropCapture() }
  }

  /// A few times a second while a dictation is under way.
  func tick() {
    let waited = now().timeIntervalSince(lastSign)
    switch phase {
    case .starting: if waited > Self.startWait { giveUp() }
    case .recording: if waited > Self.silenceWait { end(.microphoneLost) }
    case .transcribing: if take != nil, waited > Self.stopWait { end(.done) }
    case .resting, .cleaning: break
    }
  }

  // MARK: - The buttons

  func start(language: String, mode: DictationMode) {
    guard phase == .resting else { return }
    prepare()
    guard let capture else { onCannotRecord?(); return }
    let id = UUID()
    recording = KeptRecording(
      dictation: id, language: language, mode: mode, recordedAt: now(), seconds: 0, waitsForKeyboard: true)
    lastSign = now()
    phase = .starting(id)
    capture.start()
  }

  /// Before any sound has come it takes the tap back.
  func stop() {
    switch phase {
    case .starting: forget()
    case .recording(let id):
      lastSign = now()
      phase = .transcribing(id)
      capture?.stop()
    case .resting, .transcribing, .cleaning: break
    }
  }

  func discard() {
    if case .recording = phase { forget() }
  }

  /// Waits no longer for the last samples or the text, which is never inserted. What was recorded stays in Recent.
  func cancel() {
    guard case .transcribing = phase else { return }
    work = nil
    var given = jobs.map(\.recording)
    jobs = []
    if let take {
      dropCapture()  // so that a late answer to the stop does not end the next take
      self.take = nil
      recording = nil
      if take.finish(isWhole: true) { given.append(take.recording) }
    }
    given.forEach(stopWaiting)
    phase = .resting
    prepare()
  }

  // MARK: - The capture

  private func handle(_ event: TakeEvent) {
    switch event {
    case .started(let sampleRate): begin(sampleRate)
    case .samples(let data): add(data)
    case .stopped: if case .transcribing = phase, take != nil { end(.done) }
    case .lost, .failed:
      switch phase {
      case .starting: giveUp()
      case .recording: end(.microphoneLost)
      case .transcribing: if take == nil { dropCapture() } else { end(.done) }
      case .resting, .cleaning: dropCapture()
      }
    }
  }

  private func begin(_ sampleRate: Double) {
    guard case .starting(let id) = phase, let recording else { return }
    // The recordings hold no other rate.
    guard Int(sampleRate) == DictationAudio.sampleRate, let take = try? KeyboardTake(recording, in: recordings) else {
      return giveUp()
    }
    self.take = take
    lastSign = now()
    phase = .recording(id)
  }

  private func add(_ data: Data) {
    guard let take else { return }
    lastSign = now()
    do { try take.append(data) } catch {
      return end(.notSaved)
    }
    guard case .recording = phase else { return }
    onLevels?([KeyboardTake.level(of: data)])
    if take.seconds >= Self.longestTake { stop() }
  }

  // MARK: - The end

  private enum End {
    case done, keyboardHid, microphoneLost, notSaved

    /// Why it ended, when the person did not end it.
    var reason: String {
      switch self {
      case .done: return ""
      case .keyboardHid: return "The recording stopped when the keyboard closed."
      case .microphoneLost: return "The microphone was taken away, so the recording stopped."
      case .notSaved: return "The recording could not go on. Is the iPhone's storage full?"
      }
    }
  }

  private static let inRecent = " It is in Recent in OpenWhispr Local."

  private func end(_ end: End) {
    guard let take else {
      // Hidden before the microphone was open.
      if case .starting = phase { forget() }
      return
    }
    self.take = nil
    recording = nil
    if end != .done { dropCapture() }
    // It waits for a keyboard until its text is there: this one may be closed or ended before.
    let isKept = take.finish(isWhole: end == .done)
    if isKept, end != .keyboardHid {
      turnIntoText([Job(recording: take.recording, end: end, inserts: true)])
    } else {
      phase = .resting
    }
    guard end != .keyboardHid else { return }  // nobody sees it: the next keyboard goes on
    prepare()
    if !isKept, end != .done { onHint?(end.reason + " Try again.") }
  }

  // MARK: - The text

  private struct Job {
    let recording: KeptRecording
    let end: End
    /// Else its text goes to Recent.
    let inserts: Bool
  }

  /// One after the other. `hint` is said once all are done.
  private func turnIntoText(_ jobs: [Job], hint: String? = nil) {
    self.jobs = jobs
    guard let job = jobs.first else {
      phase = .resting
      if let hint { onHint?(hint) }
      return
    }
    let id = job.recording.dictation, mine = UUID()
    work = mine
    phase = .transcribing(id)
    Task { [weak self, recordings, transcriber] in
      var heard: String?
      if let audio = try? await Task.detached(operation: { try recordings.audio(of: id) }).value {
        heard = try? await transcriber.text(of: audio, language: job.recording.language)
      }
      guard let self, self.work == mine else { return }
      self.work = nil
      let said = self.finish(job, heard: heard)
      self.turnIntoText(Array(jobs.dropFirst()), hint: said ?? hint)
    }
  }

  /// Returns what to say to the person. The recording goes only once its text is safe.
  private func finish(_ job: Job, heard: String?) -> String? {
    let recording = job.recording, id = recording.dictation
    let reason = job.end == .done ? "" : job.end.reason + " "
    guard let heard else {
      stopWaiting(recording)
      return reason + "It could not be turned into text here. Try it again in Recent in OpenWhispr Local."
    }
    guard !heard.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      try? recordings.delete(id)
      return reason + "No speech was heard."
    }
    let text = TextPass(language: recording.language, words: words()).apply(heard)
    if job.inserts, let insert {
      insert(PendingResult(dictation: id, text: text, raw: heard, notes: [], isCleaning: false, savedAt: now()))
    } else {
      do {
        try results.keep(
          DictationOutcome(text: text, raw: heard, notes: []), dictation: id, saidAt: recording.recordedAt, now: now())
      } catch {
        stopWaiting(recording)
        return reason + Self.inRecent.dropFirst()
      }
    }
    try? recordings.delete(id)
    if job.inserts { return reason.isEmpty ? nil : job.end.reason }
    return reason + "Its text is in Recent in OpenWhispr Local."
  }

  /// From here on it is only in Recent.
  private func stopWaiting(_ recording: KeptRecording) {
    var recording = recording
    recording.waitsForKeyboard = nil
    try? recordings.note(recording)
  }

  /// Nothing of it is kept.
  private func forget() {
    dropCapture()
    take?.delete()
    take = nil
    recording = nil
    phase = .resting
    prepare()
  }

  private func giveUp() {
    dropCapture()
    recording = nil
    phase = .resting
    onCannotRecord?()
  }

  private func dropCapture() {
    capture?.onEvent = nil
    capture?.close()
    capture = nil
  }
}
