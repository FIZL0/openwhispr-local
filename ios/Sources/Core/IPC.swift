import Foundation

/// One kind of message between the keyboard and the app. The newest of each kind lies in the App Group's defaults; a
/// Darwin notification, which can carry no data, tells the other side to read it.
enum IPCKind: String, CaseIterable, Sendable {
  // The keyboard to the app.
  case start, stop
  // The app to the keyboard.
  case state, levels, result, error

  /// Darwin notification names are shared by the whole phone, so they carry the app's id.
  var notificationName: String { "com.ryha.openwhisprlocal.ipc." + rawValue }
  var storageKey: String { "owl.ipc." + rawValue }
}

protocol IPCMessage: Codable, Equatable, Sendable {
  static var kind: IPCKind { get }
}

/// The keyboard asks for a dictation, with the language and mode it shows.
struct StartDictation: IPCMessage {
  static let kind = IPCKind.start
  /// Made by the keyboard; every message about this dictation carries it.
  let dictation: UUID
  let language: String
  let mode: DictationMode
  /// The keyboard has recorded and transcribed it itself: the app only cleans up this transcript, without its microphone.
  var heard: String?
}

struct StopDictation: IPCMessage {
  static let kind = IPCKind.stop
  let dictation: UUID
  /// The person threw the recording away: it is not transcribed.
  var isDiscarded = false
  /// The person no longer waits for the text: the work on it stops, and what was said stays in Recent.
  var isCancelled = false
}

struct SessionState: IPCMessage {
  static let kind = IPCKind.state
  enum Phase: String, Codable, Sendable {
    /// No session: the keyboard has to open the app to start one.
    case off
    case ready, recording, transcribing, cleaning
  }
  let phase: Phase
  /// The dictation it is about; nil when off or ready.
  let dictation: UUID?
}

/// The new loudness since the last message, for the keyboard's dots, oldest first: the average power of 0.05 s each, in decibels, 0 at the
/// loudest.
struct AudioLevels: IPCMessage {
  static let kind = IPCKind.levels
  let dictation: UUID
  let levels: [Float]
}

struct DictationResult: IPCMessage {
  static let kind = IPCKind.result
  let dictation: UUID
  /// The text to insert.
  let text: String
  let raw: String
  let notes: [DictationNote]

  init(dictation: UUID, outcome: DictationOutcome) {
    self.dictation = dictation
    text = outcome.text
    raw = outcome.raw
    notes = outcome.notes
  }
}

/// The dictation gave no text at all.
struct DictationError: IPCMessage {
  static let kind = IPCKind.error
  enum Code: String, Codable, Sendable { case microphoneDenied, microphoneBusy, noSpeechModel, transcriptionFailed, noSpeech }
  /// nil when the session failed before a dictation began.
  let dictation: UUID?
  let code: Code
  let message: String
}

/// Tells the other process that something changed. Tests put their own in place of Darwin notifications.
protocol IPCNotifier: AnyObject {
  func post(_ name: String)
  /// Calls `handler` for every post of `name` until the notifier goes away.
  func observe(_ name: String, _ handler: @escaping () -> Void)
}

/// Sends and reads messages; the app and the keyboard each hold one, over the same App Group.
final class IPCChannel {
  /// A message and when it was sent, so a reader can ignore one from an earlier session.
  struct Received<Message: IPCMessage>: Codable {
    let sentAt: Date
    let message: Message
  }

  private let defaults: UserDefaults
  private let notifier: IPCNotifier

  init(defaults: UserDefaults, notifier: IPCNotifier) {
    self.defaults = defaults
    self.notifier = notifier
  }

  func send<Message: IPCMessage>(_ message: Message, at date: Date = Date()) throws {
    let data = try JSONEncoder().encode(Received(sentAt: date, message: message))
    defaults.set(data, forKey: Message.kind.storageKey)
    defaults.synchronize()  // the other process reads as soon as the notification lands
    notifier.post(Message.kind.notificationName)
  }

  /// The newest message of this kind; nil when there is none, or none this build can read.
  func latest<Message: IPCMessage>(_ type: Message.Type) -> Received<Message>? {
    defaults.synchronize()
    guard let data = defaults.data(forKey: Message.kind.storageKey) else { return nil }
    return try? JSONDecoder().decode(Received<Message>.self, from: data)
  }

  func observe<Message: IPCMessage>(_ type: Message.Type, _ handler: @escaping (Received<Message>) -> Void) {
    notifier.observe(Message.kind.notificationName) { [weak self] in
      if let received = self?.latest(type) { handler(received) }
    }
  }

  /// Forgets a message that has been dealt with.
  func clear<Message: IPCMessage>(_ type: Message.Type) { defaults.removeObject(forKey: Message.kind.storageKey) }
}
