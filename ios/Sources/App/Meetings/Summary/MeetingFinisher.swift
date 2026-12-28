import Combine
import NaturalLanguage
import UIKit

/// What comes after a meeting's transcript: it tells the speakers apart and writes the summary, one meeting at a time.
/// What it needs may come later (a download, a server), and the app may be closed in the middle: it looks again at
/// launch, when the app comes to the front and when a model has been downloaded.
@MainActor
final class MeetingFinisher: ObservableObject {
  static let shared = MeetingFinisher()

  enum Step: Equatable {
    case waiting, speakers
    /// This part of so many.
    case summary(Int, Int)
  }

  /// What is still being done, by meeting.
  @Published private(set) var steps: [UUID: Step] = [:]
  /// Why the last summary was not written, by meeting.
  @Published private(set) var problems: [UUID: String] = [:]
  /// Changes when speakers or a summary have been saved.
  @Published private(set) var changes = 0

  private let store = MeetingStore.shared
  private var queue: [UUID] = []
  /// Meetings whose summary is to be written again. The old one stays until the new one is there.
  private var outdated: Set<UUID> = []
  private var worker: Task<Void, Never>?
  private var current: (id: UUID, task: Task<Void, Never>)?
  private var writer: SummaryWriter?
  private let residency = SummaryResidency()
  /// After this many memory warnings in one request, the summary waits until the app is opened again.
  private static let mostWarnings = 3
  private var watching: Set<AnyCancellable> = []

  func start() {
    guard watching.isEmpty else { return }
    NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
      .sink { [weak self] _ in MainActor.assumeIsolated { self?.addAll() } }.store(in: &watching)
    // Also right after launch, once the downloads that are here have been looked through.
    ModelDownloads.shared.$states.map { $0.filter { $0.value == .installed }.keys.sorted() }.removeDuplicates()
      .receive(on: DispatchQueue.main)
      .sink { [weak self] _ in MainActor.assumeIsolated { self?.addAll() } }.store(in: &watching)
    // A dictation goes first: it needs the processor, and its cleanup model the memory.
    DictationSession.shared.$phase.removeDuplicates().scan((SessionState.Phase.off, .off)) { ($0.1, $1) }
      .sink { [weak self] before, now in
        let opens = before == .off && now != .off
        MainActor.assumeIsolated { if opens || Self.isBusy(now) { self?.writer?.interrupt() } }
      }.store(in: &watching)
    MeetingRecorder.shared.$current.removeDuplicates()
      .sink { [weak self] id in MainActor.assumeIsolated { if id != nil { self?.writer?.interrupt() } } }.store(in: &watching)
    NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)
      .sink { [weak self] _ in
        MainActor.assumeIsolated {
          self?.residency.memoryWarning(now: Date())
          self?.writer?.interrupt()
        }
      }.store(in: &watching)
  }

  // MARK: - What there is to do

  private func addAll() { for meeting in store.all { add(meeting.id) } }

  /// Does what can be done for this meeting now, if anything.
  func add(_ id: UUID) {
    guard current?.id != id, !queue.contains(id), needsSpeakers(id) || needsSummary(id) else { return }
    queue.append(id)
    steps[id] = .waiting
    guard worker == nil else { return }
    let release = stayAwake("meeting summary")
    worker = Task {
      while !queue.isEmpty {
        let id = queue.removeFirst()
        let task = Task { await finish(id) }
        current = (id, task)
        await task.value
        current = nil
        steps[id] = nil
      }
      worker = nil
      release()
    }
  }

  /// On the person's tap: writes the summary again, or for the first time after it failed too often.
  func summarizeAgain(_ id: UUID) {
    guard current?.id != id else { return }
    outdated.insert(id)
    try? store.save(MeetingTries(), for: id)
    problems[id] = nil
    add(id)
    if steps[id] == nil, !hasSummaryModel { problems[id] = Self.explain(NoSummaryModel()) }
  }

  func cancel(_ id: UUID) {
    queue.removeAll { $0 == id }
    outdated.remove(id)
    if current?.id == id { current?.task.cancel() } else { steps[id] = nil }
    problems[id] = nil
  }

  func rename(_ speaker: Int, of id: UUID, to name: String) {
    guard var speakers = store.speakers(id) else { return }
    speakers.rename(speaker, to: name)
    try? store.save(speakers, for: id)
    changes += 1
  }

  private func hasSpeech(_ id: UUID) -> Bool {
    store.meeting(id)?.status == .done && store.chunks(id).contains { !$0.text.isEmpty }
  }

  private func needsSpeakers(_ id: UUID) -> Bool {
    store.speakers(id) == nil && ModelItem.speakers.isInstalled(in: ModelFiles.folder)
      && store.tries(id).speakers < MeetingTries.most && hasSpeech(id)
  }

  private func needsSummary(_ id: UUID) -> Bool {
    (store.summary(id) == nil || outdated.contains(id)) && hasSummaryModel && store.tries(id).summary < MeetingTries.most && hasSpeech(id)
  }

  var hasSummaryModel: Bool { MeetingSummarizer.usable(AppSettings.shared.remoteCleanup) != nil || model != nil }

  private var model: SummaryModel? {
    SummaryModel.choose(
      picked: AppSettings.shared.summaryModel, downloaded: ModelFiles.downloadedSummaryModels(),
      memoryBytes: ProcessInfo.processInfo.physicalMemory)
  }

  // MARK: - Doing it

  private static func isBusy(_ phase: SessionState.Phase) -> Bool { phase != .off && phase != .ready }

  /// Until no dictation is being worked on and no meeting is recorded.
  private func untilFree() async throws {
    while Self.isBusy(DictationSession.shared.phase) || MeetingRecorder.shared.current != nil {
      try await Task.sleep(nanoseconds: 1_000_000_000)
    }
    try Task.checkCancellation()
  }

  private func finish(_ id: UUID) async {
    if needsSpeakers(id) { await findSpeakers(id) }
    if !Task.isCancelled, needsSummary(id) { await summarize(id) }
  }

  private func findSpeakers(_ id: UUID) async {
    do {
      try await untilFree()
      steps[id] = .speakers
      // Counted before it starts, so that it also counts when it ends the app.
      count(id) { $0.speakers += 1 }
      let started = Date(), recording = store.audio(id)
      let found = try await Task.detached(priority: .userInitiated) { try await SpeakerFinder.find(in: recording) }.value
      try Task.checkCancellation()
      try store.save(found, for: id)
      count(id) { $0.speakers = 0 }
      // Written before the speakers were known, it can't say who takes on what.
      if store.summary(id) != nil, !found.turns.isEmpty { outdated.insert(id) }
      changes += 1
      log(id, String(
        format: "%d speakers in %d turns, found in %.1f s, memory %.0f MB", Set(found.turns.map(\.speaker)).count,
        found.turns.count, -started.timeIntervalSinceNow, Double(MemoryProbe.footprintBytes()) / 1_048_576))
    } catch {
      if !(error is CancellationError) { log(id, "speakers not found: \(error)") }
    }
  }

  private func summarize(_ id: UUID) async {
    let paragraphs = store.paragraphs(id), settings = AppSettings.shared
    let writer = model.map { SummaryWriter($0, residency: residency) { line in Task { @MainActor in AppLog.shared.add(line) } } }
    self.writer = writer
    defer {
      writer?.interrupt()
      self.writer = nil
    }
    do {
      try await untilFree()
      steps[id] = .summary(1, 1)
      count(id) { $0.summary += 1 }
      problems[id] = nil
      let started = Date()
      var summarizer = MeetingSummarizer(
        server: settings.remoteCleanup,
        onPhone: writer.flatMap { writer in
          model.map { ($0.title, { prompt in try await self.ask(writer, prompt, id) }) }
        })
      summarizer.language = Self.language(of: paragraphs)
      let summary = try await summarizer.summarize(paragraphs) { part, all in await self.show(.summary(part, all), id) }
      try Task.checkCancellation()
      try store.save(summary, for: id)
      outdated.remove(id)
      count(id) { $0.summary = 0 }
      changes += 1
      log(id, String(
        format: "summary by %@ in %.1f s: %d key points, %d decisions, %d action items", summary.writtenBy,
        -started.timeIntervalSinceNow, summary.keyPoints.count, summary.decisions.count, summary.actionItems.count))
    } catch {
      guard !Task.isCancelled else { return }
      // What may be different the next time does not count.
      if error is RemoteError || error is SummaryWriter.Failure { count(id) { $0.summary = 0 } }
      problems[id] = Self.explain(error)
      log(id, "no summary: \(error)")
    }
  }

  /// Asks the model on the phone, and asks again when something that goes first, or a memory warning, came in between.
  private func ask(_ writer: SummaryWriter, _ prompt: CleanupPrompt, _ id: UUID) async throws -> String {
    var warnings = 0
    while true {
      try await untilCooledDown(id)
      try await untilFree()
      // A warning during a dictation: the summary did not bring it on, so it does not count here.
      if !residency.mayLoad(now: Date()) { continue }
      do { return try await writer.ask(prompt) } catch SummaryWriter.Failure.interrupted {
        try Task.checkCancellation()
        // A session that has just opened loads its own models first.
        try await Task.sleep(nanoseconds: 3_000_000_000)
        if !residency.mayLoad(now: Date()) { warnings += 1 }
        if warnings == Self.mostWarnings { throw SummaryWriter.Failure.memory }
      }
    }
  }

  /// Waits after a memory warning. The model is out of memory by now, so an app that iOS ends during the wait was not
  /// ended by the summary: that is not a failed try.
  private func untilCooledDown(_ id: UUID) async throws {
    guard !residency.mayLoad(now: Date()) else { return }
    log(id, "the summary waits after a memory warning")
    count(id) { $0.summary = max(0, $0.summary - 1) }
    try await residency.untilCooledDown()
    count(id) { $0.summary += 1 }
    log(id, "the summary goes on")
  }

  private func show(_ step: Step, _ id: UUID) { steps[id] = step }

  private func count(_ id: UUID, _ change: (inout MeetingTries) -> Void) {
    var tries = store.tries(id)
    change(&tries)
    try? store.save(tries, for: id)
  }

  private static func language(of paragraphs: [MeetingParagraph]) -> String? {
    let text = paragraphs.lazy.map(\.text).joined(separator: "\n").prefix(4000)
    guard let code = NLLanguageRecognizer.dominantLanguage(for: String(text))?.rawValue else { return nil }
    return Locale(identifier: "en").localizedString(forIdentifier: code)
  }

  private static func explain(_ error: Error) -> String {
    switch error {
    case is NoSummaryModel: return "Download a summary model, or set up a cleanup server, to get a summary."
    case is RemoteError: return "Your cleanup server gave no summary. The app tries again when you open it."
    case SummaryWriter.Failure.memory: return "Not enough free memory for the summary. The app tries again when you open it."
    default: return "The summary could not be written."
    }
  }

  /// Never what was said, nor a name.
  private func log(_ id: UUID, _ line: String) { AppLog.shared.add("meeting \(id.uuidString.prefix(4)): \(line)") }
}
