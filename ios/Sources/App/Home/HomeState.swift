import Foundation

/// What the home screen shows, from facts alone: what is missing, and what the microphone is doing.
struct HomeState: Equatable {
  /// How far a download is.
  struct Progress: Equatable {
    var text: String
    /// 0 to 1; nil when a bar would say nothing.
    var fraction: Double?
  }

  struct Meeting: Equatable {
    var seconds: TimeInterval
    var isPaused = false
  }

  /// The word at the top right.
  enum Status: Equatable {
    case notSetUp, ready, microphoneOn, listening, writing, meetingPaused
    case meeting(TimeInterval)
  }

  var prompts: [HomePrompt] = []
  /// The first-run setup was left before its end.
  var canContinueSetup = false
  /// Just after launch nothing is known about the models yet.
  var isKnown = true
  /// Of the models that are missing.
  var progress: Progress?
  var phase = SessionState.Phase.off
  /// Why the last dictation could not start.
  var failure: String?
  var recorded: Meeting?

  /// A meeting has the microphone on without a session.
  var meeting: Meeting? { phase == .off ? recorded : nil }
  var isMicrophoneOn: Bool { phase != .off || meeting != nil }
  /// The last dictation could not start, and nothing has the microphone since.
  var isProblem: Bool { !isMicrophoneOn && failure != nil }

  /// What has the microphone goes first. Nil when neither "Ready" nor "Not set up" would be true: something is still to do
  /// but a dictation works without it (a cleanup model, the end of the setup), the last one failed, or it is not known yet.
  var status: Status? {
    if let meeting { return meeting.isPaused ? .meetingPaused : .meeting(meeting.seconds) }
    switch phase {
    case .ready: return .microphoneOn
    case .recording: return .listening
    case .transcribing, .cleaning: return .writing
    case .off:
      if prompts.contains(where: { $0 != .downloadCleanup }) { return .notSetUp }
      return isKnown && failure == nil && prompts.isEmpty && !canContinueSetup ? .ready : nil
    }
  }

  var title: String {
    if let meeting { return meeting.isPaused ? "Meeting paused" : "Recording a meeting" }
    switch phase {
    case .off: return isProblem ? "Dictation did not start" : "The microphone is off"
    case .ready: return "Ready to dictate"
    case .recording: return "Listening"
    case .transcribing, .cleaning: return "Writing your text"
    }
  }

  var note: String {
    if meeting != nil { return "Open Meetings to see it or end it." }
    switch phase {
    case .off: return failure ?? "It turns on when you dictate."
    case .ready: return "The microphone is on. It turns off by itself after a while without a dictation."
    case .recording: return "Tap Done on the keyboard when you have finished."
    case .transcribing, .cleaning: return "The keyboard inserts it when it is done."
    }
  }
}
