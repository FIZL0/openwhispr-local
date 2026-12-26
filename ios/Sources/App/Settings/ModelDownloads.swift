import Foundation
import UIKit

/// Downloads, keeps and deletes the models, only ever on the person's tap. iOS does the downloading outside the app
/// (a background URLSession), so it goes on while the app is in the background or closed by iOS. What is there after a
/// pause, a lost connection or a restart is kept (`PartStore`). Each file is checked against its pinned sha256 before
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
  let folder = Spike.modelsDir

  private let work = DispatchQueue(label: "model-downloads", qos: .userInitiated)
  private let queue = OperationQueue()
  private var session: URLSession!
  /// What runs, by model, and how much of each part has come in.
  private var tasks: [String: [PartStore.Part: URLSessionTask]] = [:]
  private var received: [String: [PartStore.Part: Int64]] = [:]
  private var retries: [String: Int] = [:]
  private var finishing: Set<String> = []
  private var messages: [String: String] = [:]
  private var lastReport: [String: Date] = [:]
  /// A suspended app can't start the next part, so before that every part is handed to iOS.
  private var inBackground = false
  /// Taps from before iOS said what it was still downloading.
  private var waiting: [() -> Void]? = []

  private static let sessionID = "com.ryha.openwhisprlocal.models"
  /// Parts under way at a time while the app is open. A pause loses what those have, so they are few.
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
    for (name, background) in [(UIApplication.didEnterBackgroundNotification, true), (UIApplication.willEnterForegroundNotification, false)] {
      NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { [self] _ in
        // Waited for: the app may be suspended as soon as this returns.
        work.sync {
          inBackground = background
          for item in ModelItem.all where tasks[item.id] != nil { fetchNext(of: item) }
        }
      }
    }
  }

  // MARK: - The person's taps

  func state(_ item: ModelItem) -> State { states[item.id] ?? .absent }
  func isInstalled(_ item: ModelItem) -> Bool { state(item) == .installed }

  /// Starts a download, or goes on with one.
  func start(_ item: ModelItem) {
    onWork { [self] in
      guard tasks[item.id] == nil, !finishing.contains(item.id), !item.isInstalled(in: folder) else { return report(item) }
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
      if store.missing().isEmpty { return finish(item) }
      fetchNext(of: item)
      report(item)
    }
  }

  /// Stops a download and keeps what is here.
  func pause(_ item: ModelItem) {
    onWork { [self] in
      stop(item)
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

  private func store(_ item: ModelItem) -> PartStore {
    PartStore(item, in: folder.appendingPathComponent(".partial", isDirectory: true).appendingPathComponent(item.id, isDirectory: true))
  }

  /// At launch: takes over the downloads iOS kept going, and finishes the ones that came in whole meanwhile.
  private func pickUp(_ running: [URLSessionTask]) {
    for task in running where task.state == .running || task.state == .suspended {
      guard let (item, part) = Self.parse(task), store(item).isStarted else { task.cancel(); continue }
      tasks[item.id, default: [:]][part] = task
      received[item.id, default: [:]][part] = task.countOfBytesReceived
    }
    for item in ModelItem.all {
      if tasks[item.id] != nil { fetchNext(of: item) }
      settle(item)
    }
    let taps = waiting ?? []
    waiting = nil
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
  }

  private func fail(_ item: ModelItem, _ message: String) {
    stop(item)
    messages[item.id] = message
    report(item)
  }

  private func report(_ item: ModelItem) {
    let state: State
    if finishing.contains(item.id) {
      state = .finishing
    } else if item.isInstalled(in: folder) {
      state = .installed
    } else if tasks[item.id] != nil {
      state = .downloading(store(item).bytesHere() + (received[item.id] ?? [:]).values.reduce(0, +))
    } else if store(item).isStarted || messages[item.id] != nil {
      state = .paused(store(item).bytesHere(), message: messages[item.id])
    } else {
      state = .absent
    }
    lastReport[item.id] = Date()
    DispatchQueue.main.async { if self.states[item.id] != state { self.states[item.id] = state } }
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
    guard tasks[item.id]?[part] === task else {
      // One we stopped, or one that came in while the app was closed: iOS tells of those only after `pickUp`.
      if waiting == nil { settle(item) }
      return
    }
    tasks[item.id]?[part] = nil
    received[item.id]?[part] = nil
    let store = store(item)
    if store.missing().contains(part) {
      let status = (task.response as? HTTPURLResponse)?.statusCode ?? 0
      let tried = retries[item.id, default: 0] + 1
      retries[item.id] = tried
      if tried <= Self.maxRetries, error == nil ? status >= 500 || status == 429 : (error as? URLError)?.code != .cancelled {
        return fetch(part, of: item, after: Double(tried) * 2)
      }
      let why = error?.localizedDescription ?? "Hugging Face answered with error \(status)."
      return fail(item, "The download stopped: \(why)")
    }
    retries[item.id] = nil
    fetchNext(of: item)
    if tasks[item.id]?.isEmpty == true { tasks[item.id] = nil }
    settle(item)
  }
}
