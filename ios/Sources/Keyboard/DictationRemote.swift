import Foundation

/// The dictation keyboard's side of a dictation: it asks the app to start and stop, follows what the app says, and hands
/// over the text to insert. The app does the recording and the rest, or only the cleanup of what the keyboard heard itself
/// (`handOver`).
///
/// iOS makes a new keyboard after every trip to the app, so which dictation is running comes from the app's own
/// `SessionState`, never from memory alone. It holds no UIKit, so ios/tests/KeyboardTests.swift runs it on Linux.
/// Everything runs on the main thread.
final class DictationRemote {
  enum Phase: Equatable {
    case resting
    /// Asked for, but the app has not said yet that it records.
    case starting(UUID)
    case recording(UUID)
    case transcribing(UUID)
    case cleaning(UUID)

    var dictation: UUID? {
      switch self {
      case .resting: return nil
      case .starting(let id), .recording(let id), .transcribing(let id), .cleaning(let id): return id
      }
    }
  }

  /// With a live session the app answers within about 1 s (`DarwinStartRequest`). After this long it is opened instead
  /// (upstream: 2.4 s).
  static let answerWait: TimeInterval = 2.4
  /// The app takes a start message for this long, so there is nothing to wait for after it.
  static let startWait = TimeInterval(DarwinStartRequest.maxAgeMs) / 1000
  static let insertedKey = "owl.keyboard.inserted"
  static let cancelledKey = "owl.keyboard.cancelled"
  private static let maxInserted = 20

  private(set) var phase = Phase.resting {
    didSet {
      if phase == .resting { handedOver = nil }
      if phase != oldValue { onChange?() }
    }
  }
  /// The newest levels of the running recording, oldest first.
  private(set) var levels: [Float] = [] {
    didSet { if levels != oldValue { onLevels?() } }
  }

  var onChange: (() -> Void)?
  var onLevels: (() -> Void)?
  /// A dictation or the session failed.
  var onError: ((DictationError) -> Void)?
  /// A short line for the person.
  var onHint: ((String) -> Void)?
  /// Puts the texts of these in the field, in this order.
  var insert: (([PendingResult]) -> Void)?
  /// Opens the app at `SessionLink.url`, then says whether iOS did.
  var openApp: ((SessionLink.Purpose, @escaping (Bool) -> Void) -> Void)?
  var now: () -> Date = Date.init

  private let channel: IPCChannel
  private let defaults: UserDefaults
  private let settings: AppSettings
  private let results: PendingResultStore

  /// Each app keeps its own keyboard running behind the scenes. Only the one on screen may insert.
  private var isVisible = false
  private var startedAt = Date.distantPast
  private var hasOpenedApp = false
  /// The app is being opened over this keyboard, so the person no longer reads what it says.
  private var isLeaving = false
  /// The transcript the app was given to clean up, until it says that it is at it.
  private var handedOver: UUID?
  /// Asked to stop: a late "recording" about it no longer counts.
  private var stopped: UUID?

  init(channel: IPCChannel, defaults: UserDefaults, settings: AppSettings, results: PendingResultStore) {
    self.channel = channel
    self.defaults = defaults
    self.settings = settings
    self.results = results
    channel.observe(SessionState.self) { [weak self] in self?.follow($0.message) }
    channel.observe(AudioLevels.self) { [weak self] in self?.show($0.message) }
    channel.observe(DictationResult.self) { [weak self] in self?.take($0) }
    channel.observe(DictationError.self) { [weak self] in self?.take($0) }
  }

  // MARK: - The keyboard comes and goes

  func appear() {
    isVisible = true
    isLeaving = false
    if let error = channel.latest(DictationError.self) { take(error) }
    catchUp()
  }

  func disappear() { isVisible = false }

  /// Several times a second while a dictation is under way: a Darwin notification can get lost, and the app can be
  /// ended by iOS without a word.
  func tick() {
    guard isVisible, phase != .resting else { return }
    if case .starting(let id) = phase {
      let waited = now().timeIntervalSince(startedAt)
      if waited > Self.startWait {
        phase = .resting
        onHint?("OpenWhispr Local did not start. Try again.")
        return
      }
      if waited > Self.answerWait, !hasOpenedApp { return open(for: id) }
    }
    catchUp()
    // Still no word from the app about the transcript it was given.
    if let id = handedOver {
      let waited = now().timeIntervalSince(startedAt)
      if waited > Self.startWait { takeBack(id) } else if waited > Self.answerWait, !hasOpenedApp { open(for: id, .cleanUp) }
    }
  }

  var isAppAlive: Bool { SessionHeartbeat.route(in: defaults, now: now()) == .notifyApp }

  /// Reads what the messages would have said.
  private func catchUp() {
    let isAlive = isAppAlive
    if isAlive, let state = channel.latest(SessionState.self) { follow(state.message) }
    // An app that is still being opened counts as alive: the raw text must not come before its answer.
    let hasInserted = deliver(results.toRedeliver(appIsAlive: isAlive || handedOver != nil, now: now()))
    if isAlive || handedOver != nil || phase == .resting { return }
    if case .starting = phase { return }
    phase = .resting
    if !hasInserted { onHint?("OpenWhispr Local was closed. Tap Dictate to start again.") }
  }

  // MARK: - The Dictate button

  func tapDictate() {
    switch phase {
    case .resting: start()
    case .starting(let id):
      // The app drops the request. If it had begun to record already, this ends the recording like any other: what was
      // said is still inserted, not lost.
      guard send(StopDictation(dictation: id)) else { return }
      stopped = id
      phase = .resting
    case .recording(let id):
      guard send(StopDictation(dictation: id)) else { return }
      stopped = id
      phase = .transcribing(id)
    case .transcribing, .cleaning: break
    }
  }

  /// Throws the running recording away. Its text is not inserted either when the app had already stopped recording by
  /// itself.
  func discard() {
    guard case .recording(let id) = phase, send(StopDictation(dictation: id, isDiscarded: true)) else { return }
    stopped = id
    markDone([id])
    phase = .resting
  }

  /// Stops waiting for the text, whether or not the app answers. It is never inserted; what was said stays in Recent.
  func cancel() {
    switch phase {
    case .resting, .starting, .recording: return
    case .transcribing(let id), .cleaning(let id):
      // First: the text can come at any moment.
      add([id], to: Self.cancelledKey)
      markDone([id])
      stopped = id
      phase = .resting
      send(StopDictation(dictation: id, isCancelled: true))
    }
  }

  /// The person does something about the last error.
  func forgetError() { channel.clear(DictationError.self) }

  private func start() {
    forgetError()
    let id = UUID()
    let isAlive = isAppAlive
    guard send(StartDictation(dictation: id, language: settings.language, mode: settings.mode)) else { return }
    startedAt = now()
    hasOpenedApp = false
    isLeaving = false
    levels = []
    phase = .starting(id)
    if !isAlive { open(for: id) }
  }

  /// The keyboard recorded and transcribed this one itself; the app cleans it up, and is opened for that when no session
  /// is live and it did not stay ready. False when the app can't be asked: then nothing is left behind.
  func handOver(_ outcome: DictationOutcome, dictation id: UUID, language: String) -> Bool {
    guard phase == .resting else { return false }
    forgetError()
    // One that stayed ready but gives no answer is opened after all (`tick`).
    let isListening = isAppAlive || ReadyUntil.isReady(in: defaults, now: now())
    // First: from here on the words are there, whatever becomes of the app and this keyboard.
    do { try results.saveRaw(outcome.raw, text: outcome.text, dictation: id, now: now()) } catch { return false }
    guard send(StartDictation(dictation: id, language: language, mode: .polished, heard: outcome.raw)) else {
      try? results.confirm(id)
      return false
    }
    startedAt = now()
    hasOpenedApp = false
    isLeaving = false
    handedOver = id
    phase = .cleaning(id)
    if !isListening { open(for: id, .cleanUp) }
    return true
  }

  /// The app did not come: the raw text is inserted.
  private func takeBack(_ id: UUID) {
    guard isVisible, handedOver == id else { return }
    send(StopDictation(dictation: id))
    handedOver = nil
    let hasInserted = deliver(results.toRedeliver(appIsAlive: false, now: now()))
    phase = .resting
    if !hasInserted { onHint?("Your text is in Recent in OpenWhispr Local.") }
  }

  private func open(for id: UUID, _ purpose: SessionLink.Purpose = .dictate) {
    hasOpenedApp = true
    isLeaving = true
    openApp?(purpose) { [weak self] didOpen in
      if !didOpen { self?.isLeaving = false }
      if !didOpen, purpose == .cleanUp { self?.takeBack(id) }
      guard let self, !didOpen, self.phase == .starting(id) else { return }
      // Taken back: the app must not record when the person opens it by hand.
      self.send(StopDictation(dictation: id))
      self.phase = .resting
      self.onHint?("Could not open OpenWhispr Local. Open it yourself, then try again.")
    }
  }

  @discardableResult
  private func send<Message: IPCMessage>(_ message: Message) -> Bool {
    do {
      try channel.send(message, at: now())
      return true
    } catch {
      onHint?("Could not reach OpenWhispr Local.")
      return false
    }
  }

  // MARK: - What the app says

  private func follow(_ state: SessionState) {
    guard isVisible else { return }
    if let id = handedOver {
      // What it said before it had this one.
      guard state.dictation == id else { return }
      handedOver = nil
    }
    let isStarting: Bool
    if case .starting = phase { isStarting = true } else { isStarting = false }
    guard let id = state.dictation, state.phase != .off, state.phase != .ready else {
      // Before a recording begins the app is ready, or still off.
      guard !isStarting, phase != .resting else { return }
      // The message that says why it gave no text comes before this one, but can get lost.
      if let error = channel.latest(DictationError.self), error.message.dictation == phase.dictation {
        take(error)
        if phase == .resting { return }
      }
      phase = .resting
      // In case the message with its text got lost.
      deliver(results.toRedeliver(appIsAlive: true, now: now()))
      return
    }
    // The one before may still be worked on while the next is asked for.
    if isStarting, phase.dictation != id { return }
    if inserted.contains(id) { return }
    switch state.phase {
    case .recording: if stopped != id { phase = .recording(id) }
    case .transcribing: phase = .transcribing(id)
    case .cleaning: phase = .cleaning(id)
    case .off, .ready: break
    }
  }

  private func show(_ message: AudioLevels) {
    guard isVisible, phase == .recording(message.dictation) else { return }
    levels = message.levels
  }

  private func take(_ received: IPCChannel.Received<DictationError>) {
    let error = received.message
    guard isVisible, isRecent(received.sentAt) else { return }
    if let id = error.dictation, let running = phase.dictation, id != running { return }
    if let id = handedOver {
      // The app could not take it: the words are here all the same.
      forgetError()
      return takeBack(id)
    }
    // The next keyboard must not say it again, unless this one went away before anyone could read it.
    // iOS can open the keyboard twice in a row, so a microphone that is not allowed is said until the person acts on it.
    if !isLeaving, error.code != .microphoneDenied { forgetError() }
    if let id = error.dictation, inserted.contains(id) { return }
    phase = .resting
    onError?(error)
  }

  private func take(_ received: IPCChannel.Received<DictationResult>) {
    // A keyboard iOS had paused reads its messages when it wakes up, maybe long after: that text is in Recent by then.
    guard isVisible, isRecent(received.sentAt) else { return }
    let result = received.message
    deliver([PendingResult(
      dictation: result.dictation, text: result.text, raw: result.raw, notes: result.notes, isCleaning: false,
      savedAt: received.sentAt)])
  }

  private func isRecent(_ date: Date) -> Bool { now().timeIntervalSince(date) <= PendingResult.redeliveryWindow }

  // MARK: - The text

  /// Every keyboard shares this list, so a text goes into one field only. A discarded or cancelled dictation is in it
  /// too.
  private var inserted: [UUID] { list(Self.insertedKey) }
  /// Those whose text stays in Recent.
  private var cancelled: [UUID] { list(Self.cancelledKey) }

  private func markDone(_ ids: [UUID]) { add(ids, to: Self.insertedKey) }

  private func list(_ key: String) -> [UUID] { (defaults.stringArray(forKey: key) ?? []).compactMap(UUID.init) }

  private func add(_ ids: [UUID], to key: String) {
    defaults.set((list(key) + ids).suffix(Self.maxInserted).map(\.uuidString), forKey: key)
    defaults.synchronize()
  }

  /// Inserts what has not been inserted yet; true when that put any text in the field.
  @discardableResult
  private func deliver(_ pending: [PendingResult]) -> Bool {
    let done = inserted, cancelled = self.cancelled
    var new: [PendingResult] = []
    for result in pending {
      let id = result.dictation
      if done.contains(id) {
        // Discarded, or confirming it failed the first time.
        if !cancelled.contains(id) { try? results.confirm(id) }
      } else if result.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        // Not confirmed, so what was heard stays in Recent.
        if phase.dictation == id { onHint?("No words to insert.") }
      } else {
        new.append(result)
      }
    }
    if !new.isEmpty {
      insert?(new)
      markDone(new.map(\.dictation))
      for result in new { try? results.confirm(result.dictation) }
      if let note = new.last?.notes.last { onHint?(note.message) }
    }
    if let running = phase.dictation, pending.contains(where: { $0.dictation == running }) { phase = .resting }
    return !new.isEmpty
  }
}
