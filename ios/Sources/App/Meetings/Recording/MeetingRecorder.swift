import AVFoundation
import FluidAudio
import SwiftUI
import UIKit

/// Meeting mode: records one meeting at a time, in the background too, and transcribes it as it goes. Start it at
/// launch: it then picks up what the last run of the app left unfinished.
@MainActor
final class MeetingRecorder: ObservableObject {
  static let shared = MeetingRecorder()

  /// Newest first, the running one included.
  @Published private(set) var meetings: [Meeting] = []
  /// The meeting being recorded.
  @Published private(set) var current: UUID?
  /// Seconds recorded so far.
  @Published private(set) var elapsed: TimeInterval = 0
  /// Something else has the microphone. The recording goes on when it is free again.
  @Published private(set) var isPaused = false
  /// Why the last meeting could not start, or ended by itself.
  @Published private(set) var problem: String?
  /// Changes with each new chunk of any transcript.
  @Published private(set) var chunksAdded = 0

  private let store = MeetingStore.shared
  private let activity = MeetingActivity()
  private let signal = DarwinNotifier()
  private var capture: MeetingCapture?
  private var isStarting = false
  private var clock: Timer?
  private var ticks = 0
  private var transcriptions: [UUID: Task<Void, Never>] = [:]
  private static let lease = "meeting"

  private init() {
    let unfinished = MeetingRecovery.recover(store)
    refresh()
    activity.show(nil)  // one that the last run of the app left behind
    for id in unfinished {
      if let meeting = store.meeting(id) {
        log(id, String(format: "picked up after a restart, %.1f s recorded", meeting.duration)
          + (meeting.wasCutOff ? ", cut off" : ""))
      }
      transcribe(id)
    }
    signal.observe(EndMeetingSignal.name) { [weak self] in
      MainActor.assumeIsolated {
        guard let self, self.current != nil else { return }
        AppLog.shared.add("End tapped in the Live Activity")
        self.end()
      }
    }
    let center = NotificationCenter.default
    center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
      MainActor.assumeIsolated { self?.becameActive() }
    }
    center.addObserver(forName: UIApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
      MainActor.assumeIsolated { self?.willTerminate() }
    }
  }

  // MARK: - Recording

  func start() {
    guard current == nil, !isStarting else { return }
    isStarting = true
    problem = nil
    let meeting = Meeting(startedAt: Date())
    let capture = MeetingCapture()
    capture.onState = { [weak self] state, reason in self?.captureChanged(state, reason) }
    capture.onFailure = { [weak self] in
      guard let self, self.capture === capture else { return }
      self.problem = "The recording could not be written any more. Is this iPhone full? What was recorded is kept."
      self.end()
    }
    // Held from here on, so that a dictation session that ends meanwhile leaves the microphone on.
    _ = Microphone.leases.acquire(Self.lease)
    Task { [self] in
      defer { isStarting = false }
      do {
        try store.add(meeting)
        try await capture.start(store.audio(meeting.id))
      } catch {
        try? store.delete(meeting.id)
        releaseMicrophone()
        switch error as? CaptureError {
        case .denied: problem = "Allow the microphone for OpenWhispr Local in Settings."
        case .busy: problem = "Another app is using the microphone. Try again when it is done."
        case nil: problem = "The recording could not start: \(error.localizedDescription)"
        }
        return AppLog.shared.add("meeting not started: \(error)")
      }
      self.capture = capture
      current = meeting.id
      elapsed = 0
      isPaused = false
      refresh()
      log(meeting.id, "recording")
      let clock = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
        MainActor.assumeIsolated { self?.tick() }
      }
      RunLoop.main.add(clock, forMode: .common)
      self.clock = clock
      ticks = 0
      showActivity()
      transcribe(meeting.id)
    }
  }

  /// Ends the recording. What is not transcribed yet follows, also when the app is in the background.
  func end() {
    guard let id = current, let capture else { return }
    // Before the microphone stops, which is what keeps the app running.
    let release = stayAwake("meeting transcription")
    finishRecording(id, capture)
    showActivity(finishing: id)
    let work = transcriptions[id]
    Task {
      await work?.value
      if current == nil { await activity.show(nil).value }
      release()
    }
  }

  private func finishRecording(_ id: UUID, _ capture: MeetingCapture) {
    clock?.invalidate()
    clock = nil
    capture.stop()
    self.capture = nil
    elapsed = capture.seconds
    current = nil
    isPaused = false
    store.update(id) {
      $0.duration = MeetingAudio.seconds(of: store.audio(id))
      $0.status = .transcribing
    }
    log(id, String(format: "ended, %.1f s recorded", elapsed))
    releaseMicrophone()
    refresh()
  }

  private func releaseMicrophone() {
    _ = Microphone.leases.release(Self.lease)
    guard !Microphone.leases.isHeld, DictationSession.shared.phase == .off else { return }
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
  }

  private func tick() {
    guard let id = current, let capture else { return }
    elapsed = capture.seconds
    ticks += 1
    if ticks % 30 == 0 {
      store.update(id) { $0.duration = elapsed }
      showActivity()
    }
    if ticks % 60 == 0 {
      log(id, String(
        format: "%.0f s recorded, transcribed up to %.0f s, memory %.0f MB", elapsed, transcribedUpTo[id] ?? 0,
        Double(MemoryProbe.footprintBytes()) / 1_048_576))
    }
  }

  private func captureChanged(_ state: CaptureHealthState, _ reason: String) {
    guard let id = current else { return }
    isPaused = state == .interrupted
    elapsed = capture?.seconds ?? elapsed
    log(id, String(format: "%@ at %.1f s (%@)", isPaused ? "paused" : "goes on", elapsed, reason))
    showActivity()
  }

  private func showActivity(finishing: UUID? = nil) {
    activity.show(.init(
      phase: finishing != nil ? .finishing : isPaused ? .paused : .recording, seconds: elapsed,
      countsFrom: Date() - elapsed))
  }

  // MARK: - The app comes and goes

  private func becameActive() {
    // iOS ends a Live Activity after 8 hours, and starts none for an app that is not on screen.
    if current != nil { showActivity() }
    // A model may have been downloaded, or the server may be back.
    for meeting in store.all where meeting.status == .waiting { transcribe(meeting.id) }
  }

  /// The person closed the app in the app switcher.
  private func willTerminate() {
    if let id = current, let capture { finishRecording(id, capture) }
    activity.endNow()
  }

  // MARK: - Transcribing

  private var transcribedUpTo: [UUID: TimeInterval] = [:]

  func retry(_ id: UUID) {
    store.update(id) { ($0.status, $0.resumes) = (.transcribing, 0) }
    transcribe(id)
  }

  private func transcribe(_ id: UUID) {
    guard transcriptions[id] == nil else { return }
    transcriptions[id] = Task {
      await RibbonTranscriber.shared.hold(id.uuidString)
      await work(on: id)
      transcriptions[id] = nil
      await RibbonTranscriber.shared.release(id.uuidString)
      refresh()
      MeetingFinisher.shared.add(id)
    }
  }

  private func work(on id: UUID) async {
    var skipsFailures = false, hungRuns = 0
    while !Task.isCancelled {
      let wasRecording = current == id
      do {
        try await transcriber().run(
          id, skipsFailures: skipsFailures, isRecording: { await self.current == id }, onChunk: { await self.added($0, to: id) })
        store.update(id) { ($0.status, $0.resumes) = (.done, 0) }
        return log(id, "transcribed")
      } catch is CancellationError { return } catch {
        // Once more, past what fails: a few bad chunks must not hold up the rest of the meeting.
        if !wasRecording, !skipsFailures, !(error is NoSpeechModel) {
          skipsFailures = true
          continue
        }
        guard wasRecording else {
          store.update(id) { $0.status = error is NoSpeechModel ? .waiting : .failed }
          return log(id, "not transcribed: \(error)")
        }
        // The recording is what matters now: try again in a while, and once more when it has ended. Each hang keeps
        // memory that the recording needs, so after two runs that hung only once it has ended.
        log(id, "transcription stopped for now: \(error)")
        if error is DeadlineExceeded { hungRuns += 1 }
        var seconds = 0
        while current == id, !Task.isCancelled, seconds < 30 || hungRuns >= 2 {
          try? await Task.sleep(nanoseconds: 1_000_000_000)
          seconds += 1
        }
      }
    }
  }

  /// Made afresh for each run: the language and the server come from Settings.
  private func transcriber() -> MeetingTranscriber {
    let settings = AppSettings.shared, ribbon = RibbonTranscriber.shared
    return MeetingTranscriber(
      store: store,
      onPhone: { audio, language in
        let result = try await ribbon.hear(audio, language: language)
        let words = buildWordTimings(from: result.tokenTimings ?? []).map {
          MeetingWord(text: $0.word, start: $0.startTime, end: $0.endTime)
        }
        return .init(text: result.text, words: words)
      },
      voiceScores: { await ribbon.voiceScores($0) }, voiceFrame: VadManager.chunkSize, language: settings.language,
      server: settings.remoteTranscription, isReady: { ribbon.isReady },
      giveUp: {
        await ribbon.giveUp()
        await AppLog.shared.add("meeting: Ribbon 1 took too long")
      },
      giveUpVoiceDetector: {
        await ribbon.giveUpVoiceDetector()
        await AppLog.shared.add("meeting: the voice detector took too long")
      })
  }

  private func added(_ chunk: MeetingChunk, to id: UUID) {
    transcribedUpTo[id] = chunk.end
    chunksAdded += 1
    if chunk.failed { log(id, String(format: "could not transcribe %.1f to %.1f s", chunk.start, chunk.end)) }
  }

  // MARK: - The list

  func chunks(_ id: UUID) -> [MeetingChunk] { store.chunks(id) }

  /// With nothing in it, the title is the date again.
  func rename(_ id: UUID, to title: String) {
    let title = title.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    store.update(id) { $0.title = title.isEmpty ? Meeting.title(for: $0.startedAt) : title }
    refresh()
  }

  /// Deletes a meeting with its recording. Not the running one.
  func delete(_ id: UUID) {
    guard id != current else { return }
    transcriptions[id]?.cancel()
    MeetingFinisher.shared.cancel(id)
    do { try store.delete(id) } catch { problem = "Could not delete the meeting: \(error.localizedDescription)" }
    log(id, FileManager.default.fileExists(atPath: store.folder(id).path) ? "not deleted" : "deleted with its recording")
    refresh()
  }

  private func refresh() { meetings = store.all }

  /// Never what was said, nor the title.
  private func log(_ id: UUID, _ line: String) { AppLog.shared.add("meeting \(id.uuidString.prefix(4)): \(line)") }
}
