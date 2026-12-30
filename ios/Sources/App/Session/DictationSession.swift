import SwiftUI
import UIKit
import FluidAudio

/// The app's one dictation session, with the real microphone and models. Start it at launch: from then on it answers
/// the keyboard.
@MainActor
final class DictationSession: ObservableObject {
  static let shared = DictationSession()

  @Published private(set) var phase = SessionState.Phase.off
  /// Why the last session or dictation gave nothing.
  @Published private(set) var failure: DictationError?
  /// The last dictations' timings, newest first.
  @Published private(set) var timings: [DictationTimings] = []

  private let controller: SessionController
  private var heartbeat: Timer?

  private init() {
    RibbonReadiness.shared.start()
    _ = ReturnToHost.shared  // watches from launch on for the app the keyboard is in
    let settings = AppSettings.shared
    let ribbon = RibbonTranscriber.shared
    let log: @Sendable (String) -> Void = { line in Task { @MainActor in AppLog.shared.add(line) } }
    let residency = CleanupResidency()
    let cleaner = LlamaCleaner(
      fits: { model in
        guard residency.mayLoad(model, now: Date()) else {
          log("\(model.title): too soon after a memory warning")
          return false
        }
        return MemoryBudget.allowsNow(model)
      }, log: log)
    controller = SessionController(.init(
      capture: Microphone(), pipeline: DictationPipeline(transcriber: ribbon, cleaner: cleaner),
      channel: IPCChannel(defaults: AppGroup.defaults ?? .standard, notifier: DarwinNotifier()),
      defaults: AppGroup.defaults ?? .standard, settings: settings, results: .shared,
      canTranscribe: { ModelFiles.hasRibbon || settings.remoteTranscription != nil },
      warmUp: {
        await ribbon.hold("dictation")
        // Beside Ribbon 1, and with a server too: the speech gate needs it either way.
        Task {
          let start = Date()
          guard await ribbon.loadVoiceDetector() else { return }
          log(String(format: "voice detector loaded in %.2f s", -start.timeIntervalSinceNow))
        }
        // With a transcription server Ribbon 1 is only the fallback, and loads when it is needed.
        guard settings.remoteTranscription == nil else { return }
        let start = Date()
        do {
          try await ribbon.load()
          log(String(format: "Ribbon 1 loaded in %.2f s, ", -start.timeIntervalSinceNow) + memory())
        } catch { log("Ribbon 1 not loaded: \(error)") }
      },
      coolDown: { await ribbon.release("dictation") },
      voiceScores: { await ribbon.voiceScores($0) }, voiceFrame: VadManager.chunkSize,
      stayAwake: { stayAwake("dictation") }, residency: residency, recordings: .shared,
      giveUpVoiceDetector: {
        await ribbon.giveUpVoiceDetector()
        log("the voice detector took too long")
      }, silence: SilentSound()))
    controller.onLog = log
    controller.onChange = { [weak self] in self?.changed() }
    controller.onTimings = { [weak self] timings in
      self?.timings.insert(timings, at: 0)
      self?.timings.removeLast(max(0, (self?.timings.count ?? 0) - 20))
      AppLog.shared.add(timings.line + " | " + memory())
    }
    // The person closed the app in the app switcher: the keyboard must not count on it.
    NotificationCenter.default.addObserver(
      forName: UIApplication.willTerminateNotification, object: nil, queue: .main
    ) { [weak self] _ in MainActor.assumeIsolated { self?.controller.end() } }
    NotificationCenter.default.addObserver(
      forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated {
        AppLog.shared.add("memory warning, " + memory())
        Task {  // also without a session: a meeting uses Ribbon 1 too
          await RibbonTranscriber.shared.memoryWarning()
          let isLoading = await RibbonTranscriber.shared.isLoading
          let ribbon = isLoading ? "still loading" : RibbonTranscriber.shared.isLoaded.value ? "still in use" : "not loaded"
          AppLog.shared.add("Ribbon 1 \(ribbon), " + memory())
        }
        guard let self, self.phase != .off else { return }
        self.controller.memoryWarning()
      }
    }
  }

  /// A link opened the app. False when it is not the keyboard's.
  @discardableResult
  func open(_ url: URL) -> Bool {
    guard SessionLink.matches(url) else { return false }
    let purpose = SessionLink.purpose(of: url)
    ReturnToHost.shared.linkOpened(
      from: SessionLink.app(in: url), for: purpose, sessionIsOn: phase == .ready || phase == .recording)
    guard purpose == .cleanUp else {
      start()
      return true
    }
    Task { if await !controller.openForCleanup() { ReturnToHost.shared.nothingToCleanUp() } }
    return true
  }

  func start() { Task { await controller.open() } }
  func end() { controller.end() }

  /// Turns a kept recording into text; returns what went wrong, for the person.
  func retry(_ recording: KeptRecording) async -> String? {
    let owner = "retry " + recording.dictation.uuidString
    await RibbonTranscriber.shared.hold(owner)
    let problem = await controller.retry(recording)
    await RibbonTranscriber.shared.release(owner)
    AppLog.shared.add("tried a recording again: \(problem == nil ? "text" : "no text")")
    return problem
  }

  private func changed() {
    if failure != controller.failure {
      failure = controller.failure
      if let failure {
        AppLog.shared.add("error \(failure.code.rawValue): \(failure.message)")
        ReturnToHost.shared.sessionFailed(failure.message)
      }
    }
    guard phase != controller.phase else { return }
    let wasCleaning = phase == .cleaning
    phase = controller.phase
    AppLog.shared.add("session \(phase.rawValue)")
    if wasCleaning { ReturnToHost.shared.textIsReady() }
    if phase == .ready || phase == .recording { ReturnToHost.shared.sessionIsOn() }
    if phase == .recording, AppSettings.shared.remoteTranscription == nil {
      // A memory warning may have dropped it since the session opened. While the person speaks there is time.
      Task { try? await RibbonTranscriber.shared.reload() }
    }
    keepTime()
  }

  private func keepTime() {
    if phase == .off, !controller.isStayingReady {
      heartbeat?.invalidate()
      heartbeat = nil
    } else if heartbeat == nil {
      let timer = Timer(timeInterval: SessionHeartbeat.interval, repeats: true) { [weak self] _ in
        MainActor.assumeIsolated {
          self?.controller.tick()
          self?.keepTime()
        }
      }
      // .common: it must go on while the person scrolls.
      RunLoop.main.add(timer, forMode: .common)
      heartbeat = timer
    }
  }
}

/// For the log.
func memory() -> String {
  String(
    format: "memory %.0f MB, %.0f MB free", Double(MemoryProbe.footprintBytes()) / 1_048_576,
    Double(MemoryProbe.availableBytes()) / 1_048_576)
}

/// iOS suspends the app soon after the microphone stops. This asks for the time to finish what it is at.
@MainActor
func stayAwake(_ name: String) -> () -> Void {
  let app = UIApplication.shared
  var task = UIBackgroundTaskIdentifier.invalid
  let end = {
    guard task != .invalid else { return }
    app.endBackgroundTask(task)
    task = .invalid
  }
  task = app.beginBackgroundTask(withName: name, expirationHandler: end)
  return end
}
