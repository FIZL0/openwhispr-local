import Foundation

/// Speech to text on the phone (Ribbon 1).
protocol LocalTranscriber: Sendable {
  func transcribe(_ audio: DictationAudio, language: String) async throws -> String
  /// Whether its model is loaded, so that no slow load comes first.
  var isReady: Bool { get }
  /// What it was doing hangs: lets go of it without waiting, so that the next call starts afresh.
  func giveUp() async
}

extension LocalTranscriber {
  var isReady: Bool { false }
  func giveUp() async {}
}

/// Runs a Text Edit model on the phone (llama.cpp).
protocol LocalCleaner: Sendable {
  func downloaded() async -> Set<CleanupModel>
  /// Loads the model in place of any other; returns at once when it is already loaded.
  func load(_ model: CleanupModel) async throws
  /// Runs one rendered prompt at temperature 0. Throws when the reply was cut off by `maxTokens` or the context.
  /// Has to stop soon after its task is cancelled or `unload` is called.
  func complete(_ prompt: String, maxTokens: Int) async throws -> String
  func unload() async
  /// Works through the start of the prompts to come, so that `complete` only pays for the rest. Failing is fine.
  func prefill(_ prefix: String) async
}

extension LocalCleaner {
  func prefill(_ prefix: String) async {}
}

/// Something the person should hear about a dictation that still gave them text.
enum DictationNote: Codable, Equatable, Sendable {
  case remoteTranscriptionFailed
  case remoteCleanupFailed
  /// Cleanup now uses this smaller model until the session ends.
  case smallerCleanupModel(CleanupModel)
  // With one of these the text is the raw transcript.
  case noCleanupModel
  case cleanupTimedOut
  case cleanupFailed
  // Only from the keyboard's own cleanup.
  /// iOS is still getting Apple's model: later it works.
  case appleModelNotReady
  case noAppleIntelligence
  case languageNotCleanedUp
  /// Text Edit has too little room in the keyboard: for its memory, or for a dictation this long.
  case noMemoryForCleanup
  case tooLongForKeyboard

  var message: String {
    switch self {
    case .remoteTranscriptionFailed: return "Transcription server not available. Used this iPhone."
    case .remoteCleanupFailed: return "Cleanup server gave no usable text."
    case .smallerCleanupModel(let model): return "Low memory. Cleanup now uses \(model.title)."
    case .noCleanupModel: return "No cleanup model on this iPhone. Inserted the raw text."
    case .cleanupTimedOut: return "Cleanup took too long. Inserted the raw text."
    case .cleanupFailed: return "Cleanup failed. Inserted the raw text."
    case .appleModelNotReady: return "Apple Intelligence is not ready yet. Inserted the raw text."
    case .noAppleIntelligence: return "Apple Intelligence is not available. Inserted the raw text."
    case .languageNotCleanedUp: return "Apple Intelligence can't clean up this language. Inserted the raw text."
    case .noMemoryForCleanup: return "Not enough free memory to clean up. Inserted the raw text."
    case .tooLongForKeyboard: return "Too long to clean up in the keyboard. Inserted the raw text."
    }
  }
}

struct DictationOutcome: Equatable, Sendable {
  /// What to insert: the cleaned text, or in Raw mode and whenever cleanup failed the transcript after `TextPass`.
  let text: String
  /// The transcript exactly as it was heard.
  let raw: String
  let notes: [DictationNote]
}

enum DictationStep: Equatable, Sendable {
  case transcribing
  /// The raw transcript is there and is being cleaned up.
  case cleaning(raw: String)
}

/// What one dictation runs with, read from Settings when it starts.
struct DictationOptions: Sendable {
  var language = DictationLanguage.auto
  var mode = DictationMode.polished
  var customPrompt: String?
  var words: [String] = []
  var cleanupModel: CleanupModel?
  var remoteTranscription: RemoteServer?
  var remoteCleanup: RemoteServer?
}

extension AppSettings {
  var dictationOptions: DictationOptions {
    DictationOptions(
      language: language, mode: mode, customPrompt: customCleanupPrompt, words: wordList, cleanupModel: cleanupModel,
      remoteTranscription: remoteTranscription, remoteCleanup: remoteCleanup)
  }
}

/// Whether a call has returned, read from another task.
private final class Ended: @unchecked Sendable {
  private let lock = NSLock()
  private var value = false
  var isNoted: Bool { lock.withLock { value } }
  func note() { lock.withLock { value = true } }
}

/// Turns a recording into the text to insert. The person's server goes first when one is set, then the phone. Once
/// there is a transcript this never fails: whatever goes wrong in cleanup, the raw transcript comes back.
actor DictationPipeline {
  private let transcriber: LocalTranscriber
  private let cleaner: LocalCleaner
  private let remote: RemoteClient
  private let memoryBytes: UInt64
  private let loadTimeout: TimeInterval
  private let limits: SpeechLimits

  /// The largest model this session may still use, once one was too large.
  private var largest: CleanupModel?
  /// The model that is loaded or being loaded.
  private var current: CleanupModel?
  /// A step down the person has not been told about yet.
  private var untoldStep: CleanupModel?
  /// Ends when a cancelled transcription has returned, or was let go of because it hangs.
  private var leftover: Task<Void, Never>?

  init(
    transcriber: LocalTranscriber, cleaner: LocalCleaner, remote: RemoteClient = RemoteClient(),
    memoryBytes: UInt64 = ProcessInfo.processInfo.physicalMemory, loadTimeout: TimeInterval = 30,
    limits: SpeechLimits = SpeechLimits()
  ) {
    self.transcriber = transcriber
    self.cleaner = cleaner
    self.remote = remote
    self.memoryBytes = memoryBytes
    self.loadTimeout = loadTimeout
    self.limits = limits
  }

  /// Throws only when there is no transcript at all, with `DeadlineExceeded` when Ribbon 1 took too long. Empty text
  /// means no speech was heard.
  func run(
    _ audio: DictationAudio, options: DictationOptions, onStep: @Sendable (DictationStep) -> Void = { _ in }
  ) async throws -> DictationOutcome {
    onStep(.transcribing)
    var notes: [DictationNote] = []
    var heard: String?
    if let server = options.remoteTranscription {
      do {
        let remote = self.remote, timeout = 15 + audio.duration
        heard = try await withDeadline(timeout + RemoteClient.connectTimeout) {
          try await remote.transcribe(wav: audio.wav(), language: options.language, on: server, timeout: timeout)
        }
      } catch {
        notes.append(.remoteTranscriptionFailed)
      }
    }
    let raw: String
    if let heard, !heard.isEmpty {
      raw = heard
    } else if heard != nil {
      // The server heard nothing: let the phone listen too before the dictation counts as silence.
      do { raw = try await hear(audio, language: options.language) } catch let error as DeadlineExceeded {
        throw error
      } catch { raw = "" }
    } else {
      raw = try await hear(audio, language: options.language)
    }

    // Cancelled: a late stretch (`LiveChunks`), or the person cancelled the dictation. Nobody waits for it then.
    try Task.checkCancellation()
    let pass = TextPass(language: options.language, words: options.words)
    let text = pass.apply(raw)
    guard options.mode == .polished, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      return DictationOutcome(text: text, raw: raw, notes: notes)
    }
    onStep(.cleaning(raw: raw))
    let cleaned = await cleanUp(heard: raw, options: options)
    return DictationOutcome(text: cleaned.text, raw: raw, notes: notes + cleaned.notes)
  }

  /// The text pass and cleanup, for a transcript as it was heard.
  func cleanUp(heard raw: String, options: DictationOptions) async -> DictationOutcome {
    let pass = TextPass(language: options.language, words: options.words)
    // Text Edit joins lines that are already broken, but breaks them itself where it reads "new line".
    let cleaned = await clean(pass.apply(raw, readsMarks: false), fallback: pass.apply(raw), options: options)
    return DictationOutcome(text: cleaned.text, raw: raw, notes: cleaned.notes)
  }

  /// Ribbon 1, for a limited time. One that hangs is let go, so that it is not in the way of the next dictation.
  private func hear(_ audio: DictationAudio, language: String) async throws -> String {
    // Else this one would wait behind a hanging one, and be lost with it.
    await leftover?.value
    try Task.checkCancellation()
    let transcriber = self.transcriber, isReady = transcriber.isReady
    let start = DispatchTime.now().uptimeNanoseconds
    let ended = Ended()
    do {
      return try await withDeadline(limits.transcription(for: audio, isReady: isReady)) {
        defer { ended.note() }
        return try await transcriber.transcribe(audio, language: language)
      }
    } catch {
      let seconds = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9
      // Cancelled: by the person, or a stretch of "Clean up while I talk" that was late. The whole recording comes next.
      let isStuck = error is CancellationError && isReady && seconds >= limits.stuck
      if error is DeadlineExceeded || isStuck {
        await transcriber.giveUp()
      } else if error is CancellationError {
        // Cancelled too early to tell whether it hangs.
        let end = start + UInt64((isReady ? limits.stuck : limits.stuckLoad) * 1e9)
        leftover = Task {
          while !ended.isNoted, DispatchTime.now().uptimeNanoseconds < end {
            try? await Task.sleep(nanoseconds: 20_000_000)
          }
          if !ended.isNoted { await transcriber.giveUp() }
        }
      }
      throw error
    }
  }

  /// Cleans up a transcript, or gives it (or `fallback`) back as it is with a note that says why.
  func clean(_ raw: String, fallback: String? = nil, options: DictationOptions) async -> DictationOutcome {
    var notes: [DictationNote] = []
    let timeout = CleanupPrompt.timeout(for: raw)
    if let server = options.remoteCleanup {
      let prompt = CleanupPrompt.remote(
        raw, model: server.model, language: options.language, words: options.words, customPrompt: options.customPrompt)
      let remote = self.remote
      if let replies = try? await withDeadline(timeout, { try await remote.complete(prompt, on: server, timeout: timeout) }) {
        if let text = try? prompt.accepted(replies) { return DictationOutcome(text: text, raw: raw, notes: notes) }
      }
      notes.append(.remoteCleanupFailed)
    }

    let prompt = CleanupPrompt.onDevice(
      raw, language: options.language, words: options.words, customPrompt: options.customPrompt)
    var text: String?
    do {
      text = try await cleanOnDevice(prompt, picked: options.cleanupModel, timeout: timeout)
    } catch let failure as OnDeviceFailure {
      notes.append(failure.note)
    } catch {
      notes.append(error is DeadlineExceeded ? .cleanupTimedOut : .cleanupFailed)
    }
    if let step = untoldStep, !Task.isCancelled {
      notes.insert(.smallerCleanupModel(step), at: 0)
      untoldStep = nil
    }
    return DictationOutcome(text: text ?? fallback ?? raw, raw: raw, notes: notes)
  }

  /// Gets the on-device model ready while the person is still speaking: loads it and works through the system prompt.
  /// Does nothing when the dictation won't need it. A model that can't be loaded steps down here already.
  func prepare(_ options: DictationOptions) async {
    guard options.mode == .polished, options.remoteCleanup == nil else { return }
    let system = CleanupPrompt.onDeviceSystem(
      language: options.language, words: options.words, customPrompt: options.customPrompt)
    while let model = await modelToUse(picked: options.cleanupModel) {
      current = model
      do {
        try await cleaner.load(model)
        await cleaner.prefill(CleanupPrompt.prefix(system: system))
        return
      } catch {
        // The dictation itself may have gone on with another model meanwhile.
        if current == model { current = nil }
        if error is CancellationError { return }
        if await !stepDown(from: model) { return }
      }
    }
  }

  /// The app got a memory warning: frees the loaded model and steps down one size for the rest of the session. With
  /// no smaller model downloaded it keeps the size, and tries to load it again for the next dictation: the cleaner may
  /// refuse for a while (`CleanupResidency`), and the raw text is then inserted. Returns the model it freed.
  @discardableResult
  func memoryWarning() async -> CleanupModel? {
    guard let model = current else { return nil }
    await stepDown(from: model)
    current = nil
    await cleaner.unload()
    return model
  }

  /// Text that came with the note about a smaller model was dropped: the next text brings the note again.
  func tellStepAgain() { untoldStep = largest }

  /// Nobody has dictated for a while: frees the model. The next dictation loads the same one again.
  func unloadIdleModel() async {
    guard current != nil else { return }
    current = nil
    await cleaner.unload()
  }

  /// A new session starts with the person's own choice of model again.
  func sessionEnded() async {
    largest = nil
    untoldStep = nil
    current = nil
    await cleaner.unload()
  }

  // MARK: - On the phone

  private struct OnDeviceFailure: Error { let note: DictationNote }

  /// Throws `OnDeviceFailure` or `DeadlineExceeded`.
  private func cleanOnDevice(_ prompt: CleanupPrompt, picked: CleanupModel?, timeout: TimeInterval) async throws -> String {
    let cleaner = self.cleaner
    while true {
      guard let model = await modelToUse(picked: picked) else { throw OnDeviceFailure(note: .noCleanupModel) }
      current = model
      do {
        try await withDeadline(loadTimeout) { try await cleaner.load(model) }
      } catch let error as DeadlineExceeded {
        // The person has waited long enough: the raw text now, the smaller model from the next dictation on.
        current = nil
        await stepDown(from: model)
        throw error
      } catch let error as CancellationError {
        // When only this caller was cancelled, `prepare` or another dictation may have loaded it all the same.
        if !Task.isCancelled { current = nil }
        throw error
      } catch {
        current = nil
        if await stepDown(from: model) { continue }
        throw OnDeviceFailure(note: .cleanupFailed)
      }
      // A memory warning may have come while it loaded: it is loaded all the same.
      current = model
      if await modelToUse(picked: picked) != model { continue }
      do {
        let replies = try await withDeadline(timeout) {
          var replies: [String] = []
          for part in prompt.parts {
            replies.append(try await cleaner.complete(prompt.rendered(part), maxTokens: part.maxTokens))
          }
          return replies
        }
        return try prompt.accepted(replies)
      } catch let error as DeadlineExceeded {
        throw error
      } catch {
        // A memory warning unloads the model under a running cleanup: go on with the smaller one.
        if await modelToUse(picked: picked) != model { continue }
        throw OnDeviceFailure(note: .cleanupFailed)
      }
    }
  }

  private func modelToUse(picked: CleanupModel?) async -> CleanupModel? {
    var downloaded = await cleaner.downloaded()
    if let largest { downloaded = downloaded.filter { $0.sizeBytes <= largest.sizeBytes } }
    return CleanupModel.choose(picked: picked, downloaded: downloaded, memoryBytes: memoryBytes)
      .flatMap { choice in
        // After a step down, a pick that is now too large means the largest one still allowed.
        guard let largest, let picked, picked.sizeBytes > largest.sizeBytes else { return choice }
        return downloaded.contains(largest) ? largest : choice
      }
  }

  /// Whether there is a smaller downloaded model to go on with.
  @discardableResult
  private func stepDown(from model: CleanupModel) async -> Bool {
    let downloaded = await cleaner.downloaded()
    guard let next = model.smaller.first(where: downloaded.contains) else { return false }
    if let largest, largest.sizeBytes <= next.sizeBytes { return true }
    largest = next
    untoldStep = next
    return true
  }
}
