import Foundation
import UIKit

/// Downloads, keeps and deletes the models, only ever on the person's tap. iOS does the downloading outside the app
/// (a background URLSession), so it goes on while the app is in the background or closed by iOS. One they began and did
/// not pause also goes on at the next launch, when iOS had cancelled it. What is there after a pause, a lost connection
/// or a restart is kept (`PartStore`). Each file is checked against its pinned sha256 before
/// it goes into the models folder.
final class ModelDownloads: NSObject, ObservableObject, @unchecked Sendable {  // all but `states` is used on `work` only
  enum State: Equatable {
    case absent
    case downloading(Int64)
    /// Stopped with this much of it here, by the person or by the error in `message`.
    case paused(Int64, message: String?)
    /// Checking and unpacking what came.
    case finishing
    case installed
  }

  static let shared = ModelDownloads()

  /// By model ID. Changed on the main thread only.
  @Published private(set) var states: [String: State] = [:]

  /// The models folder, the same for the whole app.
  let folder = ModelFiles.folder

  private let work = DispatchQueue(label: "model-downloads", qos: .userInitiated)
  private let queue = OperationQueue()
  private var session: URLSession!
  /// What runs, by model, and how much of each part has come in.
  private var tasks: [String: [PartStore.Part: URLSessionTask]] = [:]
  private var received: [String: [PartStore.Part: Int64]] = [:]
  private var retries: [String: [PartStore.Part: Int]] = [:]
  /// Paused with parts under way, which iOS holds as far as they are.
  private var held: Set<String> = []
  private var finishing: Set<String> = []
  private var messages: [String: String] = [:]
  private var lastReport: [String: Date] = [:]
  /// A suspended app can't start the next part, so before that every part is handed to iOS.
  private var inBackground = false
  /// Taps from before iOS said what it was still downloading.
  private var waiting: [() -> Void]? = []
  /// Parts that iOS said had ended before that.
  private var endedEarly: [(task: URLSessionTask, error: Error?)] = []

  private static let sessionID = "com.ryha.openwhisprlocal.models"
  /// Parts under way at a time while the app is open. What those have can be lost, so they are few.
  private static let atOnce = 4
  private static let maxRetries = 5

  private override init() {
    super.init()
    queue.underlyingQueue = work
    queue.maxConcurrentOperationCount = 1
    let config = URLSessionConfiguration.background(withIdentifier: Self.sessionID)
    config.isDiscretionary = false
    config.sessionSendsLaunchEvents = false
    config.httpMaximumConnectionsPerHost = Self.atOnce
    config.httpCookieStorage = nil
    config.urlCache = nil
    session = URLSession(configuration: config, delegate: self, delegateQueue: queue)
    session.getAllTasks { running in self.work.async { self.pickUp(running) } }
    let center = NotificationCenter.default
    center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [self] _ in
      // Keeps the app awake until every part is handed over.
      let app = UIApplication.shared
      var awake = UIBackgroundTaskIdentifier.invalid
      let done = { if awake != .invalid { app.endBackgroundTask(awake); awake = .invalid } }
      awake = app.beginBackgroundTask(withName: "model-downloads", expirationHandler: done)
      work.async { [self] in
        inBackground = true
        for item in ModelItem.all where isRunning(item) { fetchNext(of: item) }
        DispatchQueue.main.async(execute: done)
      }
    }
    center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [self] _ in
      work.async { self.inBackground = false }
    }
  }

  // MARK: - The person's taps

  func state(_ item: ModelItem) -> State { states[item.id] ?? .absent }
  func isInstalled(_ item: ModelItem) -> Bool { state(item) == .installed }

  /// Its files changed without a tap here.
  func lookAgain(at item: ModelItem) { onWork { [self] in report(item) } }

  /// Starts a download, or goes on with one.
  func start(_ item: ModelItem) {
    onWork { [self] in
      guard !isRunning(item), !finishing.contains(item.id), !item.isInstalled(in: folder) else { return report(item) }
      messages[item.id] = nil
      retries[item.id] = nil
      let store = store(item)
      let needed = item.bytes - store.bytesHere() + item.unpackingBytes + 200_000_000
      let free = (try? folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
        .volumeAvailableCapacityForImportantUsage ?? Int64.max
      guard free >= needed else {
        messages[item.id] = "Not enough free space: it needs \(Self.size(needed)), and this iPhone has \(Self.size(free))."
        return report(item)
      }
      do { try store.begin() } catch {
        messages[item.id] = error.localizedDescription
        return report(item)
      }
      held.remove(item.id)
      for task in (tasks[item.id] ?? [:]).values { task.resume() }
      fetchNext(of: item)
      settle(item)
    }
  }

  /// Stops a download and keeps what is here.
  func pause(_ item: ModelItem) {
    onWork { [self] in
      guard isRunning(item) else { return report(item) }
      store(item).stop()
      for (part, task) in tasks[item.id] ?? [:] {
        if received[item.id]?[part] ?? 0 > 0 {
          task.suspend()
        } else {
          tasks[item.id]?[part] = nil
          task.cancel()
        }
      }
      if tasks[item.id]?.isEmpty == false { held.insert(item.id) } else { tasks[item.id] = nil }
      report(item)
    }
  }

  /// Deletes the model, or what there is of it.
  func delete(_ item: ModelItem) {
    onWork { [self] in
      guard !finishing.contains(item.id) else { return }
      stop(item)
      messages[item.id] = nil
      do {
        try store(item).discard()
        for name in item.installedNames {
          let place = folder.appendingPathComponent(name)
          if FileManager.default.fileExists(atPath: place.path) { try FileManager.default.removeItem(at: place) }
        }
      } catch {
        messages[item.id] = "Could not delete it: \(error.localizedDescription)"
      }
      report(item)
    }
  }

  // MARK: - Working through a download

  private func onWork(_ body: @escaping () -> Void) {
    work.async {
      if self.waiting != nil { self.waiting?.append(body) } else { body() }
    }
  }

  private func isRunning(_ item: ModelItem) -> Bool { tasks[item.id] != nil && !held.contains(item.id) }

  private func store(_ item: ModelItem) -> PartStore {
    PartStore(item, in: folder.appendingPathComponent(".partial", isDirectory: true).appendingPathComponent(item.id, isDirectory: true))
  }

  /// At launch: takes over the downloads iOS kept going, and finishes the ones that came in whole meanwhile.
  private func pickUp(_ running: [URLSessionTask]) {
    // A completed one came in while the app was closed. It is under way until iOS hands it over, just after this:
    // left out, its part would be fetched again, and with all of them completed the download would look stopped.
    let early = endedEarly
    endedEarly = []
    let known = running.filter { task in !early.contains { $0.task === task } } + early.map(\.task)
    for task in known where task.state != .canceling {
      guard let (item, part) = Self.parse(task), store(item).isStarted else { task.cancel(); continue }
      // One that was cancelled and has not been handed over yet can be of the same part as one that runs.
      if let other = tasks[item.id]?[part], other.state == .running || other.state == .suspended { continue }
      tasks[item.id, default: [:]][part] = task
      received[item.id, default: [:]][part] = task.countOfBytesReceived
    }
    for item in ModelItem.all {
      let mine = (tasks[item.id] ?? [:]).values
      let store = store(item)
      if store.isStopped {
        // The mark decides: the app can have been closed between writing it and telling iOS.
        // iOS counts suspends: one too many, and Resume would not start it.
        for task in mine where task.state == .running { task.suspend() }
        if !mine.isEmpty { held.insert(item.id) }
      } else if store.isStarted, !item.isInstalled(in: folder) {
        for task in mine where task.state == .suspended { task.resume() }
        fetchNext(of: item)
      }
      // Closed between putting a model in place and throwing its download away.
      if mine.isEmpty, item.isInstalled(in: folder) { try? store.discard() }
      settle(item)
    }
    let taps = waiting ?? []
    waiting = nil
    for ended in early { urlSession(session, task: ended.task, didCompleteWithError: ended.error) }
    for tap in taps { tap() }
  }

  /// Finishes a download whose last part is here; else only says how far it is.
  private func settle(_ item: ModelItem) {
    let store = store(item)
    if tasks[item.id] == nil, !finishing.contains(item.id), store.isStarted, store.missing().isEmpty { finish(item) } else { report(item) }
  }

  private func fetchNext(of item: ModelItem) {
    let running = tasks[item.id] ?? [:]
    let free = inBackground ? Int.max : max(0, Self.atOnce - running.count)
    for part in store(item).missing().filter({ running[$0] == nil }).prefix(free) { fetch(part, of: item) }
  }

  private func fetch(_ part: PartStore.Part, of item: ModelItem, after delay: TimeInterval = 0) {
    var request = URLRequest(url: item.files[part.file].url)
    request.setValue("bytes=\(part.range.lowerBound)-\(part.range.upperBound - 1)", forHTTPHeaderField: "Range")
    request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
    let task = session.downloadTask(with: request)
    task.taskDescription = "\(item.id)|\(part.file)|\(part.index)"
    task.countOfBytesClientExpectsToReceive = part.bytes
    if delay > 0 { task.earliestBeginDate = Date(timeIntervalSinceNow: delay) }
    tasks[item.id, default: [:]][part] = task
    task.resume()
  }

  private static func parse(_ task: URLSessionTask) -> (ModelItem, PartStore.Part)? {
    let words = (task.taskDescription ?? "").split(separator: "|")
    guard words.count == 3, let item = ModelItem.all.first(where: { $0.id == words[0] }),
      let file = Int(words[1]), let index = Int(words[2]),
      let part = PartStore(item, in: URL(fileURLWithPath: "/")).part(file: file, index: index)
    else { return nil }
    return (item, part)
  }

  private func stop(_ item: ModelItem) {
    for task in (tasks.removeValue(forKey: item.id) ?? [:]).values { task.cancel() }
    received[item.id] = nil
    held.remove(item.id)
  }

  private func fail(_ item: ModelItem, _ message: String) {
    stop(item)
    store(item).stop()
    messages[item.id] = message
    report(item)
  }

  private func report(_ item: ModelItem) {
    let state: State
    if finishing.contains(item.id) {
      state = .finishing
    } else if item.isInstalled(in: folder) {
      state = .installed
    } else if isRunning(item) {
      state = .downloading(bytesHere(item))
    } else if store(item).isStarted || messages[item.id] != nil {
      state = .paused(bytesHere(item), message: messages[item.id])
    } else {
      state = .absent
    }
    lastReport[item.id] = Date()
    DispatchQueue.main.async { if self.states[item.id] != state { self.states[item.id] = state } }
  }

  /// The parts that are here, and what has come of those under way or held.
  private func bytesHere(_ item: ModelItem) -> Int64 {
    let under = tasks[item.id] ?? [:]
    return store(item).bytesHere(with: (received[item.id] ?? [:]).filter { under[$0.key] != nil })
  }

  /// Checks what came, puts it in place and throws the rest away.
  private func finish(_ item: ModelItem) {
    finishing.insert(item.id)
    report(item)
    // Off `work`, so that another download goes on while a big file is checked.
    DispatchQueue.global(qos: .userInitiated).async { [self] in
      let store = store(item)
      let result = Result { try Self.install(item, from: store, into: folder) }
      work.async { [self] in
        finishing.remove(item.id)
        if case .failure(let error) = result {
          // Whatever was wrong with it, going on from the same parts would end the same way.
          if error is Damaged { try? store.discard() }
          messages[item.id] = error is Damaged ? "The download came in damaged. Please download it again." : error.localizedDescription
        }
        report(item)
      }
    }
  }

  private struct Damaged: Error {}

  private static func install(_ item: ModelItem, from store: PartStore, into folder: URL) throws {
    let files = FileManager.default
    for (index, file) in item.files.enumerated() {
      try store.join(index)  // the app may have been closed in the middle of the last one
      guard try ZipArchiveExtractor.sha256Hex(of: store.joined(index)) == file.sha256 else { throw Damaged() }
    }
    for name in item.installedNames {
      let old = folder.appendingPathComponent(name)
      if files.fileExists(atPath: old.path) { try files.removeItem(at: old) }
    }
    // A zip last: its mark is what says the whole model is there.
    for (index, file) in item.files.enumerated().sorted(by: { ($0.element.unzipRoot == nil ? 0 : 1) < ($1.element.unzipRoot == nil ? 0 : 1) }) {
      let place = folder.appendingPathComponent(file.path)
      if let root = file.unzipRoot {
        try ZipArchiveExtractor.extract(zipURL: store.joined(index), to: place, expectedSha256: nil, archiveRoot: root)
        try Data().write(to: place.appendingPathComponent(ModelItem.unpackedMark))
      } else {
        try files.createDirectory(at: place.deletingLastPathComponent(), withIntermediateDirectories: true)
        try files.moveItem(at: store.joined(index), to: place)
      }
    }
    try store.discard()
  }

  static func size(_ bytes: Int64) -> String { ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) }
}

// MARK: - What iOS says

extension ModelDownloads: URLSessionDownloadDelegate {
  func urlSession(
    _ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64
  ) {
    guard let (item, part) = Self.parse(downloadTask), tasks[item.id]?[part] === downloadTask else { return }
    received[item.id, default: [:]][part] = min(totalBytesWritten, part.bytes)
    if Date().timeIntervalSince(lastReport[item.id] ?? .distantPast) > 0.3 { report(item) }
  }

  func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
    // Also for a part that came in while the app was closed: its task is not in `tasks`, and it counts all the same.
    guard let (item, part) = Self.parse(downloadTask) else { return }
    let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
    if status == 206 || status == 200 { try? store(item).add(part, from: location) }
  }

  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    guard let (item, part) = Self.parse(task) else { return }
    if waiting != nil { return endedEarly.append((task, error)) }
    guard tasks[item.id]?[part] === task else { return settle(item) }  // one we stopped
    tasks[item.id]?[part] = nil
    received[item.id]?[part] = nil
    let store = store(item)
    if store.missing().contains(part), held.contains(item.id) {
      // iOS gave up on a part it held for us. Resume fetches it again.
      if tasks[item.id]?.isEmpty == true {
        tasks[item.id] = nil
        held.remove(item.id)
      }
      return report(item)
    }
    if store.missing().contains(part) {
      let status = (task.response as? HTTPURLResponse)?.statusCode ?? 0
      let tried = (retries[item.id]?[part] ?? 0) + 1
      retries[item.id, default: [:]][part] = tried
      if tried <= Self.maxRetries, (error as? URLError)?.code == .cancelled {
        // Not by us: iOS cancels them all when it closes the app because a switch of it changed in Settings, and when
        // the person closes it in the app switcher.
        fetchNext(of: item)
        return report(item)
      }
      if tried <= Self.maxRetries, error != nil || status >= 500 || status == 429 {
        return fetch(part, of: item, after: Double(tried) * 2)
      }
      let saved = status == 200 || status == 206
      let why = error?.localizedDescription ?? (saved ? "A part of it could not be saved." : "Hugging Face answered with error \(status).")
      return fail(item, "The download stopped: \(why)")
    }
    if !held.contains(item.id) { fetchNext(of: item) }
    if tasks[item.id]?.isEmpty == true {
      tasks[item.id] = nil
      held.remove(item.id)
    }
    settle(item)
  }
}
