import Foundation

/// What the dictation keyboard shows: `DictationRemote` and the screen tell it what happened, and from that it says
/// which state to show, in which words and with which buttons. It holds no UIKit, so ios/tests/KeyboardStateTests.swift
/// runs it on Linux.
struct DictationStateMachine {
  enum State: Equatable {
    case ready
    /// Asked for, but no sound has come from the microphone yet.
    case starting
    /// The microphone is really recording.
    case listening
    case processing(isSlow: Bool)
    /// A text was inserted that is not what was heard word for word.
    case canUndo
    case hint(String)
    case needsFullAccess
    case microphoneDenied(String)
    /// Another app has the microphone, or it gave no sound.
    case microphoneBusy(String)
  }

  enum Button: Equatable { case dictate, stop, discard, cancel, undo, openSettings, retry }

  /// What was put in the field, and what was heard.
  struct Insertion: Equatable {
    let text: String
    let raw: String

    /// A shorter part of the text, such as its last period, can just as well be another text.
    private static let enough = 20

    /// Whether the text before the cursor still ends with what was inserted. iOS may give only the last part of it.
    func isStillThere(before context: String?) -> Bool {
      guard let context, !context.isEmpty else { return false }
      return context.hasSuffix(text) || (context.count >= Self.enough && text.hasSuffix(context))
    }
  }

  static let slowAfter: TimeInterval = 3

  /// With VoiceOver it is there for 30 s after the text has been read, at about 12 characters a second.
  static func undoSeconds(for text: String, voiceOver: Bool) -> TimeInterval {
    voiceOver ? 30 + Double(text.count) / 12 : 10
  }

  /// Long enough to look down and read it: 4 s, and up to 8 for a long one.
  static func hintSeconds(for text: String) -> TimeInterval { min(8, max(4, 1 + Double(text.count) / 12)) }

  var hasFullAccess = true
  /// Ribbon 1's slow first load runs in the keyboard.
  var isGettingReady = false
  private(set) var phase = DictationRemote.Phase.resting
  private(set) var undo: Insertion?

  /// The dictation whose sound has begun to come in.
  private var heard: UUID?
  private var heardSince: Date?
  private var processingSince: Date?
  private var isSlow = false
  private var undoUntil = Date.distantPast
  private var hint: String?
  private var hintUntil = Date.distantPast
  private var problem: State?

  // MARK: - What happened

  mutating func follow(_ phase: DictationRemote.Phase, now: Date) {
    guard phase != self.phase else { return }
    self.phase = phase
    switch phase {
    case .resting: processingSince = nil
    case .starting, .recording:
      processingSince = nil
      clearMessages()
      undo = nil
    case .transcribing, .cleaning:
      // Counted from the first of the two: the person waits for both.
      if processingSince == nil { processingSince = now }
      clearMessages()
      undo = nil
    }
    advance(to: now)
  }

  /// Loudness came in. True the first time in a dictation: the microphone is on now.
  mutating func hear(now: Date = Date()) -> Bool {
    guard case .recording(let id) = phase, heard != id else { return false }
    heard = id
    heardSince = now
    return true
  }

  /// How long the microphone has been heard in this dictation; nil while it is not.
  func listened(until now: Date) -> TimeInterval? {
    guard state == .listening, let heardSince else { return nil }
    return max(0, now.timeIntervalSince(heardSince))
  }

  mutating func fail(_ error: DictationError, now: Date) {
    switch error.code {
    case .microphoneDenied: problem = .microphoneDenied(error.message)
    case .microphoneBusy: problem = .microphoneBusy(error.message)
    case .noSpeechModel, .transcriptionFailed, .noSpeech: show(hint: error.message, now: now)
    }
  }

  mutating func show(hint text: String, now: Date) {
    hint = text
    hintUntil = now.addingTimeInterval(Self.hintSeconds(for: text))
  }

  mutating func inserted(_ insertion: Insertion, now: Date, voiceOver: Bool = false) {
    func words(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    let isChanged = !words(insertion.raw).isEmpty && words(insertion.raw) != words(insertion.text)
    undo = isChanged ? insertion : nil
    undoUntil = now.addingTimeInterval(Self.undoSeconds(for: insertion.text, voiceOver: voiceOver))
  }

  /// The person typed, or undid the insertion.
  mutating func endUndo() { undo = nil }

  /// The keyboard comes on screen: what it said before it went no longer counts.
  mutating func appear() {
    clearMessages()
    undo = nil
  }

  mutating func clearMessages() {
    hint = nil
    problem = nil
  }

  /// Lets time pass: call it a few times a second while `needsTime`.
  mutating func advance(to now: Date) {
    isSlow = processingSince.map { now.timeIntervalSince($0) >= Self.slowAfter } ?? false
    if hint != nil, now >= hintUntil { hint = nil }
    if undo != nil, now >= undoUntil { undo = nil }
  }

  var needsTime: Bool { phase != .resting || hint != nil || undo != nil }

  // MARK: - What to show

  var state: State {
    switch phase {
    case .starting: return .starting
    case .recording(let id): return heard == id ? .listening : .starting
    case .transcribing, .cleaning: return .processing(isSlow: isSlow)
    case .resting:
      if !hasFullAccess { return hint.map(State.hint) ?? .needsFullAccess }
      // A hint first: it can say that the way out of the problem did not work.
      if let hint { return .hint(hint) }
      if let problem { return problem }
      return undo == nil ? .ready : .canUndo
    }
  }

  /// The words in the top row. Those of `canUndo` are only for VoiceOver: on screen the Undo button says enough.
  var message: String? {
    switch state {
    case .ready where isGettingReady, .processing where isGettingReady: return "Getting ready for the first time…"
    case .ready, .starting, .listening, .processing(isSlow: false): return nil
    case .processing(isSlow: true): return "Taking longer than usual…"
    case .canUndo: return "Go back to the words as heard?"
    case .hint(let text), .microphoneDenied(let text), .microphoneBusy(let text): return text
    case .needsFullAccess: return "To dictate, allow Full Access for this keyboard in Settings."
    }
  }

  /// What only VoiceOver says: on screen the Done button, the dots and the Undo button show it.
  var spoken: String? {
    switch state {
    case .ready where isGettingReady, .processing where isGettingReady: return message
    case .starting: return "Starting…"
    case .listening: return "Listening…"
    case .processing(isSlow: false): return "Processing…"
    case .canUndo: return "Undo is at the top of the keyboard."
    default: return nil
    }
  }

  enum Dots { case resting, starting, listening, processing }

  /// What the dots show. They stay dim until sound comes in, so that the microphone never looks on too early.
  var dots: Dots {
    switch state {
    case .starting: return .starting
    case .listening: return .listening
    case .processing: return .processing
    case .ready, .canUndo, .hint, .needsFullAccess, .microphoneDenied, .microphoneBusy: return .resting
    }
  }

  /// The language and the mode stay as they are during a dictation.
  var canPick: Bool { phase == .resting }

  /// The large button; nil while there is nothing to do but wait.
  var mainButton: Button? {
    if phase == .resting, !hasFullAccess { return .openSettings }
    switch state {
    // Done from the tap on, so that the button changes once. Before the app records, it takes the request back. After
    // that, also before sound comes in, what was said is still inserted.
    case .starting, .listening: return .stop
    case .processing: return nil
    case .microphoneDenied: return .openSettings
    case .microphoneBusy: return .retry
    case .ready, .canUndo, .hint, .needsFullAccess: return .dictate
    }
  }

  /// The other button: the X at the strip's left end (Discard, then Cancel), or Undo in the top row.
  var sideButton: Button? {
    switch phase {
    case .recording: return .discard
    case .transcribing, .cleaning: return .cancel
    case .starting, .resting: return state == .canUndo ? .undo : nil
    }
  }
}
