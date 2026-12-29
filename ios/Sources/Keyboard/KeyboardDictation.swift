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

/// Records a dictation in the keyboard itself, with the app closed. The sound goes to disk as it comes, among the kept
/// recordings (`KeptRecordings`), so it is in Recent whatever ends the keyboard.
///
/// A hide or a lost microphone ends the take: iOS does not stop a hidden keyboard after a switch to another app, and
/// after an alarm no more sound comes, whatever WebKit says (docs/research/keyboard-recording.md).
///
/// It holds no UIKit and no WebKit, so ios/tests/KeyboardDictationTests.swift runs it on Linux.
@MainActor
final class KeyboardDictation {
  /// Whether the keyboard can turn its recordings into text. Until it can, only test builds record here
  /// (`TestInput.keyboardRecords`): the app gives the text, a recording alone does not.
  static let canTranscribe = false

  struct Conditions {
    /// iOS's major version. Before 26 the keyboard was never seen to record.
    var iOS: Int
    var hasFullAccess: Bool
    /// The person allowed the microphone for the app, which counts for its keyboard too.
    var isMicrophoneAllowed: Bool
    /// What iOS still lets the keyboard use, in bytes; 0 when it does not say.
    var freeMemory: Int

    /// For the web page and its first use, with some to spare. iOS ends a keyboard that goes over its limit.
    static let memoryNeeded = 32 * 1_048_576

    var canRecord: Bool {
      iOS >= 26 && hasFullAccess && isMicrophoneAllowed && (freeMemory == 0 || freeMemory >= Self.memoryNeeded)
    }
  }

  /// The microphone is open about 0.3 s after the tap. After this long the app is opened instead.
  static let startWait: TimeInterval = 3
  /// Samples come every 0.06 s. After this long without any the microphone is gone.
  static let silenceWait: TimeInterval = 2
  static let stopWait: TimeInterval = 1
  /// As in the app: a forgotten recording must not run on for ever.
  static let longestTake: TimeInterval = 5 * 60
  /// A later keyboard still says what became of a recording for this long.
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
  var now: () -> Date = Date.init

  private let recordings: KeptRecordings
  private var capture: TakeCapture?
  private var take: KeyboardTake?
  private var recording: KeptRecording?
  /// When the running phase, or the newest sound in it, began.
  private var lastSign = Date.distantPast

  init(recordings: KeptRecordings) { self.recordings = recordings }

  // MARK: - The keyboard comes and goes

  /// Loads the page before the first tap, which saves 0.1 s. It does not touch the microphone.
  func prepare() {
    guard capture == nil, let made = makeCapture?() else { return }
    made.onEvent = { [weak self] in self?.handle($0) }
    capture = made
  }

  /// Says once what became of a recording that ended with the keyboard that made it.
  func appear() {
    guard phase == .resting else { return }
    let waiting = recordings.list().filter { $0.waitsForKeyboard == true }
    for var recording in waiting {
      recording.waitsForKeyboard = nil
      try? recordings.note(recording)
    }
    if let newest = waiting.first, now().timeIntervalSince(newest.recordedAt) < Self.waitingFor {
      onHint?("The recording stopped when the keyboard closed. It is in Recent in OpenWhispr Local.")
    }
  }

  func disappear() {
    end(.keyboardHid)
    dropCapture()
  }

  /// The page can be made again; a recording goes on.
  func memoryWarning() {
    if phase == .resting { dropCapture() }
  }

  /// A few times a second while a dictation is under way.
  func tick() {
    let waited = now().timeIntervalSince(lastSign)
    switch phase {
    case .starting: if waited > Self.startWait { giveUp() }
    case .recording: if waited > Self.silenceWait { end(.microphoneLost) }
    case .transcribing: if waited > Self.stopWait { end(.done) }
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

  /// Waits no longer for the last samples. What was recorded stays in Recent.
  func cancel() {
    guard case .transcribing = phase else { return }
    dropCapture()  // so that a late answer to the stop does not end the next take
    end(.done)
  }

  // MARK: - The capture

  private func handle(_ event: TakeEvent) {
    switch event {
    case .started(let sampleRate): begin(sampleRate)
    case .samples(let data): add(data)
    case .stopped: if case .transcribing = phase { end(.done) }
    case .lost, .failed:
      switch phase {
      case .starting: giveUp()
      case .recording: end(.microphoneLost)
      case .transcribing: end(.done)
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

  private enum End { case done, keyboardHid, microphoneLost, notSaved }

  private func end(_ end: End) {
    guard let take else {
      // Hidden before the microphone was open.
      if phase != .resting { forget() }
      return
    }
    self.take = nil
    recording = nil
    if end != .done { dropCapture() }
    let isKept = take.finish(waitsForKeyboard: end == .keyboardHid)
    phase = .resting
    if end != .keyboardHid { prepare() }
    let place = isKept ? " It is in Recent in OpenWhispr Local." : " Try again."
    switch end {
    case .done: if isKept { onHint?("Recorded." + place) }
    case .keyboardHid: break  // nobody sees it: the next keyboard says it
    case .microphoneLost: onHint?("The microphone was taken away, so the recording stopped." + place)
    case .notSaved: onHint?("The recording could not go on. Is the iPhone's storage full?" + (isKept ? place : ""))
    }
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
