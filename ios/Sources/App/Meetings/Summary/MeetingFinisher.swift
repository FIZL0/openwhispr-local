import Combine
import NaturalLanguage
import UIKit

/// What comes after a meeting's transcript: it tells the speakers apart and writes the summary, one meeting at a time.
/// What it needs may come later (a download, a server), and the app may be closed in the middle: it looks again at
/// launch, when the app comes to the front and when a model has been downloaded.
@MainActor
final class MeetingFinisher: ObservableObject {
  static let shared = MeetingFinisher()

  typealias Step = MeetingFinishWork.Step

  /// What is still being done, by meeting.
  @Published private(set) var steps: [UUID: Step] = [:]
  /// Why the last summary was not written, by meeting.
  @Published private(set) var problems: [UUID: String] = [:]
  /// Changes when speakers or a summary have been saved.
  @Published private(set) var changes = 0

  private let store = MeetingStore.shared
  private var queue: [UUID] = []
  private var worker: Task<Void, Never>?
  private var current: (id: UUID, task: Task<Void, Never>)?
  /// Does it, one meeting at a time.
  private lazy var work = MeetingFinishWork(.init(
    store: store,
    findSpeakers: { try await SpeakerFinder.find(in: $0) },
    server: { AppSettings.shared.remoteCleanup },
    writer: { [unowned self] residency in
      model.map { model in
        (model.title, SummaryWriter(model, residency: residency) { line in Task { @MainActor in AppLog.shared.add(line) } })
      }
    },
    needsSpeakers: { [unowned self] in needsSpeakers($0) },
    needsSummary: { [unowned self] in needsSummary($0) },
    language: { Self.language(of: $0) },
    untilFree: { try await Self.untilFree() },
    memoryMB: { Double(MemoryProbe.footprintBytes()) / 1_048_576 },
    onStep: { [unowned self] id, step in steps[id] = step },
    onProblem: { [unowned self] id, problem in problems[id] = problem },
    onSaved: { [unowned self] in changes += 1 },
    log: { id, line in AppLog.shared.add("meeting \(id.uuidString.prefix(4)): \(line)") }))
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
        MainActor.assumeIsolated { if opens || Self.isBusy(now) { self?.work.interrupt() } }
      }.store(in: &watching)
    MeetingRecorder.shared.$current.removeDuplicates()
      .sink { [weak self] id in MainActor.assumeIsolated { if id != nil { self?.work.interrupt() } } }.store(in: &watching)
    NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)
      .sink { [weak self] _ in
        MainActor.assumeIsolated { self?.work.memoryWarning() }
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
        let task = Task { await work.finish(id) }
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
    work.outdated.insert(id)
    try? store.save(MeetingTries(), for: id)
    problems[id] = nil
    add(id)
    if steps[id] == nil, !hasSummaryModel { problems[id] = MeetingFinishWork.explain(NoSummaryModel()) }
  }

  func cancel(_ id: UUID) {
    queue.removeAll { $0 == id }
    work.outdated.remove(id)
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
    work.maySearchSpeakers && store.speakers(id) == nil && ModelItem.speakers.isInstalled(in: ModelFiles.folder)
      && store.tries(id).speakers < MeetingTries.most && hasSpeech(id)
  }

  private func needsSummary(_ id: UUID) -> Bool {
    (store.summary(id) == nil || work.outdated.contains(id)) && hasSummaryModel && store.tries(id).summary < MeetingTries.most && hasSpeech(id)
  }

  var hasSummaryModel: Bool { MeetingSummarizer.usable(AppSettings.shared.remoteCleanup) != nil || model != nil }

  private var model: SummaryModel? {
    SummaryModel.choose(
      picked: AppSettings.shared.summaryModel, downloaded: ModelFiles.downloadedSummaryModels(),
      memoryBytes: ProcessInfo.processInfo.physicalMemory)
  }

  // MARK: - What the work asks

  private static func isBusy(_ phase: SessionState.Phase) -> Bool { phase != .off && phase != .ready }

  /// Until no dictation is being worked on and no meeting is recorded.
  private static func untilFree() async throws {
    while isBusy(DictationSession.shared.phase) || MeetingRecorder.shared.current != nil {
      try await Task.sleep(nanoseconds: 1_000_000_000)
    }
    try Task.checkCancellation()
  }

  private static func language(of paragraphs: [MeetingParagraph]) -> String? {
    let text = paragraphs.lazy.map(\.text).joined(separator: "\n").prefix(4000)
    guard let code = NLLanguageRecognizer.dominantLanguage(for: String(text))?.rawValue else { return nil }
    return Locale(identifier: "en").localizedString(forIdentifier: code)
  }
}
