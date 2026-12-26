// Follows OpenWhispr, openwhispr-mobile/modules/live-pcm-streaming/ios/LivePCMStreamingModule.swift (commit 41454d8),
// without its live stream. MIT License, Copyright (c) 2026 Gizmo Labs Inc. See NOTICE.
import AVFoundation
import UIKit

/// Records a meeting from the microphone into a WAV file, for hours if need be. When iOS takes the microphone away (a
/// call, Siri, an alarm) it keeps trying to get it back, and goes on in the same file.
///
/// In a test build with the test input option it plays the wav over and over instead, and leaves the microphone alone;
/// silence on the speaker then keeps the app alive.
final class MeetingCapture: @unchecked Sendable {
  /// Called on the main thread, with why.
  var onState: (@MainActor (CaptureHealthState, _ reason: String) -> Void)?
  /// The file can't be written any more, as when the phone is full. What it holds is safe.
  var onFailure: (@MainActor () -> Void)?

  /// Every change of the engine runs here, so that a restart never overlaps another one or the end.
  private let queue = DispatchQueue(label: "com.ryha.openwhisprlocal.meeting-capture")
  // On `queue` only.
  private var watchdog: DispatchSourceTimer?
  private var observers: [NSObjectProtocol] = []
  private var silence: AVAudioPlayerNode?
  private var testInput: Task<Void, Never>?
  private var refusals: Set<String> = []
  private var wait = InterruptionWait()
  private var isOnScreen = true

  private let lock = NSLock()
  // Under `lock`.
  private var engine: AVAudioEngine?
  private var converter: AVAudioConverter?
  private var writer: MeetingRecordingWriter?
  private var isOn = false
  private var samples = 0
  private var health = CaptureHealthPolicy(startedAtMs: 0)
  /// Counts engines and interruptions, so that a late buffer of an engine that was replaced is not taken for new sound.
  private var generation = 0
  /// Why the engine of this generation was started again; nil for the first one, and while there is none.
  private var restartReason: String?
  private var wantsTime = false

  // On the main thread only.
  private var backgroundTask = UIBackgroundTaskIdentifier.invalid

  /// How much sound was recorded.
  var seconds: TimeInterval { lock.withLock { Double(samples) / Double(MeetingRecordingWriter.sampleRate) } }

  func start(_ file: URL) async throws {
    if TestInput.wav == nil, !(await AVAudioApplication.requestRecordPermission()) { throw CaptureError.denied }
    try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
      queue.async { done.resume(with: Result { try self.begin(file) }) }
    }
  }

  /// Returns when the file is complete. The audio session stays on: dictation may be using it.
  func stop() { queue.sync { end() } }

  // MARK: - On the queue

  private func begin(_ file: URL) throws {
    let writer = try MeetingRecordingWriter(url: file)
    writer.onFailure = { [weak self] in
      DispatchQueue.main.async { MainActor.assumeIsolated { self?.onFailure?() } }
    }
    lock.withLock {
      self.writer = writer
      samples = 0
      health = CaptureHealthPolicy(startedAtMs: Self.now())
      isOn = true
    }
    do { try startEngine(reason: nil) } catch {
      end()
      throw error is CaptureError ? error : CaptureError.busy
    }
    isOnScreen = true  // only the app's own button starts a meeting
    wait.ended()
    observe()
    if let wav = TestInput.wav { play(wav) }
  }

  private func end() {
    watchdog?.cancel()
    watchdog = nil
    observers.forEach(NotificationCenter.default.removeObserver)
    observers = []
    testInput?.cancel()
    testInput = nil
    let (engine, writer) = lock.withLock {
      defer { (self.engine, self.converter, self.writer, isOn) = (nil, nil, nil, false) }
      return (self.engine, self.writer)
    }
    requestBackgroundTime()
    dispose(engine)
    writer?.finish()
  }

  private func dispose(_ engine: AVAudioEngine?) {
    silence?.stop()
    silence = nil
    if TestInput.wav == nil { engine?.inputNode.removeTap(onBus: 0) }
    engine?.stop()
  }

  /// Once for each kind of error in an interruption: there can be a try every second.
  private func logRefusal(_ error: Error) {
    let line = "microphone refused: \((error as NSError).domain) \((error as NSError).code)"
    guard refusals.insert(line).inserted else { return }
    Task { @MainActor in AppLog.shared.add(line) }
  }

  private func startEngine(reason: String?) throws {
    let session = AVAudioSession.sharedInstance()
    if TestInput.wav != nil {
      try session.setCategory(.playback, mode: .default, options: .mixWithOthers)
    } else {
      // The phone's own microphone, also with a headset on: that one hears only its wearer. Not .measurement, which
      // turns the input gain off: people across the table would be too quiet. Mixing lets other apps play sound
      // without ending the recording.
      let options: AVAudioSession.CategoryOptions = [.defaultToSpeaker, .allowBluetoothA2DP, .mixWithOthers]
      // A restart takes any session that records and mixes, also as dictation has set it: set again in the background,
      // iOS takes it for one that does not mix, and refuses it.
      let isUsable = session.category == .playAndRecord && session.categoryOptions.contains(.mixWithOthers)
      if reason == nil || !isUsable {
        try session.setCategory(.playAndRecord, mode: .default, options: options)
      }
    }
    try session.setActive(true)

    let engine = AVAudioEngine()
    let format: AVAudioFormat
    var player: AVAudioPlayerNode?
    if TestInput.wav != nil {
      let node = AVAudioPlayerNode()
      engine.attach(node)
      format = engine.mainMixerNode.outputFormat(forBus: 0)
      engine.connect(node, to: engine.mainMixerNode, format: format)
      player = node
    } else {
      format = engine.inputNode.inputFormat(forBus: 0)
    }
    guard format.channelCount > 0, format.sampleRate > 0 else { throw CaptureError.busy }

    let generation = lock.withLock {
      self.engine = engine
      converter = nil  // the format may have changed with the microphone
      self.generation += 1
      restartReason = reason
      return self.generation
    }
    if TestInput.wav == nil {
      engine.inputNode.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, _ in
        self?.take(buffer, generation: generation)
      }
    }
    engine.prepare()
    do { try engine.start() } catch {
      if TestInput.wav == nil { engine.inputNode.removeTap(onBus: 0) }
      lock.withLock { if self.engine === engine { (self.engine, restartReason) = (nil, nil) } }
      throw error
    }
    if let player, let quiet = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 48_000) {
      quiet.frameLength = 48_000  // new buffers are all zeros
      player.scheduleBuffer(quiet, at: nil, options: .loops)
      player.play()
      silence = player
    }
  }

  private func restart(_ reason: String) {
    guard let old = lock.withLock({ () -> AVAudioEngine?? in
      guard isOn else { return nil }
      health.restartAttempted(atMs: Self.now())
      generation += 1
      defer { (engine, converter, restartReason) = (nil, nil, nil) }
      return .some(engine)
    }) else { return }
    dispose(old)
    do { try startEngine(reason: reason) } catch {
      // Expected during a phone call. The watchdog tries again.
      lock.withLock { health.restartFailed(atMs: Self.now()) }
      logRefusal(error)
    }
  }

  private func observe() {
    func on(_ name: Notification.Name, _ handle: @escaping (MeetingCapture, Notification) -> Void) {
      observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { [weak self] note in
        self?.queue.async { if let self { handle(self, note) } }
      })
    }
    on(AVAudioSession.interruptionNotification) { capture, note in
      let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init)
      switch type {
      case .began: capture.interrupted()
      case .ended: capture.interruptionEnded()
      default: break
      }
    }
    on(.AVAudioEngineConfigurationChange) { capture, note in
      let isOurs = capture.lock.withLock { capture.engine != nil && note.object as? AVAudioEngine === capture.engine }
      // In an interruption this would be a try too early: its end, or the watchdog, starts the engine again.
      if isOurs, capture.wait.mayTry(atMs: Self.now(), isOnScreen: capture.isOnScreen) {
        capture.restart("another microphone")
      }
    }
    on(AVAudioSession.mediaServicesWereResetNotification) { capture, _ in
      capture.wait.ended()  // the services that would have sent the end are gone
      capture.restart("audio services reset")
    }

    on(UIApplication.didBecomeActiveNotification) { capture, _ in capture.isOnScreen = true }
    on(UIApplication.didEnterBackgroundNotification) { capture, _ in capture.isOnScreen = false }

    let timer = DispatchSource.makeTimerSource(queue: queue)
    timer.schedule(deadline: .now() + 1, repeating: 1)
    timer.setEventHandler { [weak self] in self?.tick() }
    watchdog = timer
    timer.resume()
  }

  private func interrupted() {
    wait.began(atMs: Self.now())
    let changed = lock.withLock {
      guard isOn, health.interrupted(atMs: Self.now()) else { return false }
      generation += 1
      restartReason = nil
      return true
    }
    guard changed else { return }
    refusals = []
    requestBackgroundTime(afresh: true)
    tell(.interrupted, "interruption")
  }

  /// Goes on whether or not iOS says the app should resume: a meeting is always worth it.
  private func interruptionEnded() {
    wait.ended()
    guard lock.withLock({ isOn && health.interruptionEnded(atMs: Self.now()) == .restart }) else { return }
    requestBackgroundTime(afresh: true)
    restart("interruption ended")
  }

  /// Once a second. Some interruptions come with no notification: then the sound just stops.
  private func tick() {
    let (action, stalled) = lock.withLock { () -> (CaptureHealthAction, Bool) in
      guard isOn else { return (.none, false) }
      let before = health.state
      let action = health.tick(atMs: Self.now())
      return (action, before == .capturing && health.state == .interrupted)
    }
    requestBackgroundTime(afresh: stalled)
    if stalled {
      wait.ended()  // iOS announced nothing, so there is no end to wait for
      refusals = []
      tell(.interrupted, "no sound")
    }
    if action == .restart, wait.mayTry(atMs: Self.now(), isOnScreen: isOnScreen) { restart("try again") }
  }

  private func tell(_ state: CaptureHealthState, _ reason: String) {
    DispatchQueue.main.async { MainActor.assumeIsolated { self.onState?(state, reason) } }
  }

  private static func now() -> Int64 { Int64(DispatchTime.now().uptimeNanoseconds / 1_000_000) }

  // MARK: - Sound

  /// On the audio thread. The writer only queues the sound here.
  private func take(_ buffer: AVAudioPCMBuffer, generation: Int) {
    lock.lock()
    guard isOn, generation == self.generation, health.state == .capturing || restartReason != nil,
      let pcm = convert(buffer), let writer
    else { return lock.unlock() }
    samples += pcm.count / 2
    let resumed = health.frameArrived(atMs: Self.now())
    let reason = restartReason
    // Under the lock, so that `end` cannot finish the file between the count and the sound.
    writer.append(pcm)
    lock.unlock()
    guard resumed else { return }
    requestBackgroundTime()
    tell(.capturing, reason ?? "")
  }

  /// To 16 kHz mono, 16 bits. One converter for all of an engine's buffers: a new one for each would click.
  private func convert(_ buffer: AVAudioPCMBuffer) -> Data? {
    if converter?.inputFormat != buffer.format {
      converter = AVAudioFormat(
        commonFormat: .pcmFormatInt16, sampleRate: Double(MeetingRecordingWriter.sampleRate), channels: 1,
        interleaved: true
      ).flatMap { AVAudioConverter(from: buffer.format, to: $0) }
    }
    guard let converter else { return nil }
    let ratio = converter.outputFormat.sampleRate / buffer.format.sampleRate
    let room = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 64
    guard let out = AVAudioPCMBuffer(pcmFormat: converter.outputFormat, frameCapacity: room) else { return nil }
    var given = false
    converter.convert(to: out, error: nil) { _, status in
      status.pointee = given ? .noDataNow : .haveData
      defer { given = true }
      return given ? nil : buffer
    }
    guard out.frameLength > 0, let data = out.int16ChannelData?[0] else { return nil }
    return Data(bytes: data, count: Int(out.frameLength) * 2)
  }

  /// The wav, over and over, into whichever engine is running: what comes during an interruption is lost, as it would
  /// be with the microphone.
  private func play(_ wav: URL) {
    testInput = Task.detached { [weak self] in
      while !Task.isCancelled, let buffers = try? TestInput.buffers(of: wav) {
        for await buffer in buffers {
          guard let self else { return }
          let (generation, isRunning) = self.lock.withLock { (self.generation, self.engine?.isRunning == true) }
          if isRunning { self.take(buffer, generation: generation) }
        }
      }
    }
  }

  // MARK: - Background time

  /// While another app has the microphone nothing keeps this app running. This asks iOS for the time to get it back.
  /// `afresh` when an interruption begins or ends: each starts a new stretch of quick tries.
  private func requestBackgroundTime(afresh: Bool = false) {
    lock.withLock {
      let wanted = isOn && health.wantsBackgroundTime(atMs: Self.now())
      guard wanted != wantsTime || (wanted && afresh) else { return }
      wantsTime = wanted
      // Queued under the lock, so that requests arrive in the order they were made.
      DispatchQueue.main.async { MainActor.assumeIsolated { self.applyBackgroundTime(wanted) } }
    }
  }

  /// Takes the new task before it gives the old one back, so that there is no moment without one.
  @MainActor
  private func applyBackgroundTime(_ wanted: Bool) {
    let held = backgroundTask
    guard wanted else { return endBackgroundTask(held) }
    var task = UIBackgroundTaskIdentifier.invalid
    task = UIApplication.shared.beginBackgroundTask(withName: "meeting interruption") {
      MainActor.assumeIsolated { self.endBackgroundTask(task) }
    }
    guard task != .invalid else { return }
    backgroundTask = task
    if held != .invalid { UIApplication.shared.endBackgroundTask(held) }
  }

  @MainActor
  private func endBackgroundTask(_ task: UIBackgroundTaskIdentifier) {
    guard task != .invalid, task == backgroundTask else { return }
    UIApplication.shared.endBackgroundTask(task)
    backgroundTask = .invalid
  }
}
