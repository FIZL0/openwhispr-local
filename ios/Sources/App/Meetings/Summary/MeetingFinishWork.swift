import Foundation

/// The Summary model on the phone, as the work below uses it: `SummaryWriter`, or a stand-in in the tests.
protocol SummaryWriting: Sendable {
  /// Throws `SummaryFailure.interrupted` when `interrupt` ended it.
  func ask(_ prompt: CleanupPrompt) async throws -> String
  /// Stops what runs and gives the memory back.
  func interrupt()
}

enum SummaryFailure: Error { case missing, memory, backend, interrupted }

/// How long each step after the transcript may take, counted only while the app runs. Core ML and llama.cpp can hang,
/// and nothing stops them there: without an end every later meeting would wait too. Nobody waits for these steps, so
/// the limits leave much room for an old or a hot phone.
struct FinishLimits: Sendable {
  /// The speakers, their models' load included (2 s for a meeting of 2.5 minutes on the iPhone 15 Pro).
  var speakers: TimeInterval = 120
  /// One request to the Summary model, its load included (18 s on the iPhone 15 Pro; a full one takes about twice that).
  var summary: TimeInterval = 600

  func speakers(for duration: TimeInterval) -> TimeInterval { speakers + duration / 4 }
}

/// How many calls have not returned yet, also of those that nobody waits for any more.
private final class Running: @unchecked Sendable {
  private let lock = NSLock()
  private var running = 0
  var count: Int { lock.withLock { running } }
  func change(by difference: Int) { lock.withLock { running += difference } }
}

/// What `MeetingFinisher` does for one meeting: it tells the speakers apart, then writes the summary.
///
/// It holds no iOS calls, so ios/tests/MeetingSummaryTests.swift runs it on Linux.
@MainActor
final class MeetingFinishWork {
  enum Step: Equatable {
    case waiting, speakers
    /// This part of so many.
    case summary(Int, Int)
  }

  struct Parts {
    let store: MeetingStore
    let findSpeakers: @Sendable (URL) async throws -> MeetingSpeakers
    /// The person's cleanup server, if they set one up.
    let server: @MainActor () -> RemoteServer?
    /// A new writer for the Summary model on the phone, by name; nil when none is downloaded.
    let writer: @MainActor (SummaryResidency) -> (name: String, writer: any SummaryWriting)?
    let needsSpeakers: @MainActor (UUID) -> Bool
    let needsSummary: @MainActor (UUID) -> Bool
    let language: @MainActor ([MeetingParagraph]) -> String?
    /// Returns once no dictation is being worked on and no meeting is recorded.
    let untilFree: @MainActor () async throws -> Void
    let memoryMB: @MainActor () -> Double
    let onStep: @MainActor (UUID, Step) -> Void
    /// Why the summary was not written; nil when it is tried again.
    let onProblem: @MainActor (UUID, String?) -> Void
    /// Speakers or a summary have been saved.
    let onSaved: @MainActor () -> Void
    /// Never what was said, nor a name.
    let log: @MainActor (UUID, String) -> Void
    var limits = FinishLimits()
  }

  /// Meetings whose summary is to be written again. The old one stays until the new one is there.
  var outdated: Set<UUID> = []
  private let parts: Parts
  private let store: MeetingStore
  private var writer: (any SummaryWriting)?
  private let residency = SummaryResidency()
  /// After this many memory warnings in one request, the summary waits until the app is opened again.
  private static let mostWarnings = 3
  /// Each speaker search that hangs keeps one of the few threads that all of the app's tasks share, dictation too. While
  /// so many that were let go of still run, no more are started.
  static let mostHungSearches = 2
  private let searches = Running()
  var maySearchSpeakers: Bool { searches.count < Self.mostHungSearches }

  init(_ parts: Parts) {
    self.parts = parts
    store = parts.store
  }

  /// Something else goes first: the summary is stopped, and asked for again after it.
  func interrupt() { writer?.interrupt() }

  func memoryWarning() {
    residency.memoryWarning(now: Date())
    interrupt()
  }

  func finish(_ id: UUID) async {
    if maySearchSpeakers, parts.needsSpeakers(id) { await findSpeakers(id) }
    if !Task.isCancelled, parts.needsSummary(id) { await summarize(id) }
  }

  private func findSpeakers(_ id: UUID) async {
    do {
      try await parts.untilFree()
      parts.onStep(id, .speakers)
      // Counted before it starts, so that it also counts when it ends the app.
      count(id) { $0.speakers += 1 }
      let started = Date(), recording = store.audio(id), find = parts.findSpeakers
      let limit = parts.limits.speakers(for: store.meeting(id)?.duration ?? 0)
      let searches = searches
      searches.change(by: 1)
      let found = try await withDeadline(limit, step: 1) {
        defer { searches.change(by: -1) }
        return try await find(recording)
      }
      try Task.checkCancellation()
      try store.save(found, for: id)
      count(id) { $0.speakers = 0 }
      // Written before the speakers were known, it can't say who takes on what.
      if store.summary(id) != nil, !found.turns.isEmpty { outdated.insert(id) }
      parts.onSaved()
      parts.log(id, String(
        format: "%d speakers in %d turns, found in %.1f s, memory %.0f MB", Set(found.turns.map(\.speaker)).count,
        found.turns.count, -started.timeIntervalSinceNow, parts.memoryMB()))
    } catch {
      if !(error is CancellationError) { parts.log(id, "speakers not found: \(error)") }
    }
  }

  private func summarize(_ id: UUID) async {
    let paragraphs = store.paragraphs(id), onPhone = parts.writer(residency)
    writer = onPhone?.writer
    defer {
      writer?.interrupt()
      writer = nil
    }
    do {
      try await parts.untilFree()
      parts.onStep(id, .summary(1, 1))
      count(id) { $0.summary += 1 }
      parts.onProblem(id, nil)
      let started = Date()
      var summarizer = MeetingSummarizer(
        server: parts.server(),
        onPhone: onPhone.map { onPhone in
          (onPhone.name, { prompt in try await self.ask(onPhone.writer, prompt, id) })
        })
      summarizer.language = parts.language(paragraphs)
      let summary = try await summarizer.summarize(paragraphs) { part, all in await self.show(.summary(part, all), id) }
      try Task.checkCancellation()
      try store.save(summary, for: id)
      outdated.remove(id)
      count(id) { $0.summary = 0 }
      parts.onSaved()
      parts.log(id, String(
        format: "summary by %@ in %.1f s: %d key points, %d decisions, %d action items", summary.writtenBy,
        -started.timeIntervalSinceNow, summary.keyPoints.count, summary.decisions.count, summary.actionItems.count))
    } catch {
      guard !Task.isCancelled else { return }
      // What may be different the next time does not count.
      if error is RemoteError || error is SummaryFailure { count(id) { $0.summary = 0 } }
      parts.onProblem(id, Self.explain(error))
      parts.log(id, "no summary: \(error)")
    }
  }

  /// Asks the model on the phone, and asks again when something that goes first, or a memory warning, came in between.
  private func ask(_ writer: any SummaryWriting, _ prompt: CleanupPrompt, _ id: UUID) async throws -> String {
    let limit = parts.limits.summary
    var warnings = 0
    while true {
      try await untilCooledDown(id)
      try await parts.untilFree()
      // A warning during a dictation: the summary did not bring it on, so it does not count here.
      if !residency.mayLoad(now: Date()) { continue }
      do { return try await withDeadline(limit, step: 1) { try await writer.ask(prompt) } } catch SummaryFailure.interrupted {
        try Task.checkCancellation()
        // A session that has just opened loads its own models first.
        try await Task.sleep(nanoseconds: 3_000_000_000)
        if !residency.mayLoad(now: Date()) { warnings += 1 }
        if warnings == Self.mostWarnings { throw SummaryFailure.memory }
      }
    }
  }

  /// Waits after a memory warning. The model is out of memory by now, so an app that iOS ends during the wait was not
  /// ended by the summary: that is not a failed try.
  private func untilCooledDown(_ id: UUID) async throws {
    guard !residency.mayLoad(now: Date()) else { return }
    parts.log(id, "the summary waits after a memory warning")
    count(id) { $0.summary = max(0, $0.summary - 1) }
    try await residency.untilCooledDown()
    count(id) { $0.summary += 1 }
    parts.log(id, "the summary goes on")
  }

  private func show(_ step: Step, _ id: UUID) { parts.onStep(id, step) }

  private func count(_ id: UUID, _ change: (inout MeetingTries) -> Void) {
    var tries = store.tries(id)
    change(&tries)
    try? store.save(tries, for: id)
  }

  static func explain(_ error: Error) -> String {
    switch error {
    case is NoSummaryModel: return "Download a summary model, or set up a cleanup server, to get a summary."
    case is RemoteError: return "Your cleanup server gave no summary. The app tries again when you open it."
    case SummaryFailure.memory: return "Not enough free memory for the summary. The app tries again when you open it."
    default: return "The summary could not be written."
    }
  }
}
