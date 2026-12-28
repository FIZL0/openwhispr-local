// The audio session's options, the retry of its activation and what an interruption does follow OpenWhispr,
// openwhispr-mobile/modules/app-group-storage/ios/AppGroupStorageModule.swift (commit 41454d8). MIT License,
// Copyright (c) 2026 Gizmo Labs Inc. See NOTICE.
import AVFoundation
import UIKit

/// The microphone of a session. It runs from `open` to `close`, so that iOS keeps the app alive in the background, and
/// keeps sound only from `begin` to `finish`, as 16 kHz mono in memory.
///
/// In a test build with the test input option it plays the wav instead and leaves the microphone alone; silence on the
/// speaker then keeps the app alive.
@MainActor
final class Microphone: Capture {
  var onLevels: (([Float]) -> Void)?
  var onLost: (() -> Void)?
  var onBack: (() -> Void)?

  /// Who else holds the audio session. While meeting mode does, a session that ends does not switch it off.
  static var leases = CaptureLeasePolicy()

  private let sound = SoundKeeper()
  private var engine: AVAudioEngine?
  private var silence: AVAudioPlayerNode?
  private var testInput: Task<Void, Never>?
  private var observers: [NSObjectProtocol] = []

  func open() async throws {
    if TestInput.wav == nil, !(await AVAudioApplication.requestRecordPermission()) { throw CaptureError.denied }
    do {
      try await activate()
      try startEngine()
    } catch {
      // Paused: switching the audio session off now could lose iOS's word that the interruption is over.
      if observers.isEmpty { close() } else { stopEngine() }
      throw CaptureError.busy
    }
    stopObserving()
    observe()
  }

  func begin() {
    sound.start { [weak self] levels in
      Task { @MainActor in self?.onLevels?(levels) }
    }
    guard let wav = TestInput.wav else { return }
    let sound = self.sound
    testInput = Task.detached {
      guard let buffers = try? TestInput.buffers(of: wav) else { return }
      for await buffer in buffers { sound.take(buffer) }
    }
  }

  func finish() async -> DictationAudio {
    // The microphone hands over about a tenth of a second at a time. Without the piece it is filling now, the last
    // word would be cut.
    if TestInput.wav == nil, engine?.isRunning == true {
      let count = sound.count
      for _ in 0..<20 where sound.count == count { try? await Task.sleep(nanoseconds: 10_000_000) }
    }
    testInput?.cancel()
    testInput = nil
    let samples = sound.stop()
    if !samples.isEmpty {
      AppLog.shared.add(String(
        format: "recorded %.1f s, peak %.3f", Double(samples.count) / Double(DictationAudio.sampleRate),
        samples.reduce(0) { max($0, abs($1)) }))
    }
    return DictationAudio(samples: samples)
  }

  func sound(from start: Int) -> [Float] { sound.samples(from: start) }

  /// The audio session is left alone: iOS has switched it off, and says when it can go on only while the app has not
  /// switched it off too.
  func pause() {
    stopEngine()
    if observers.isEmpty { observe() }
  }

  func close() {
    stopObserving()
    testInput?.cancel()
    testInput = nil
    _ = sound.stop()
    stopEngine()
    guard !Self.leases.isHeld else { return }
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
  }

  // MARK: - Audio

  private func activate() async throws {
    let session = AVAudioSession.sharedInstance()
    if TestInput.wav != nil {
      try session.setCategory(.playback, mode: .default, options: .mixWithOthers)
    } else {
      var options: AVAudioSession.CategoryOptions = [
        .defaultToSpeaker, .allowBluetoothHFP, .allowBluetoothA2DP, .mixWithOthers,
      ]
      if #available(iOS 26.0, *) { options.insert(.bluetoothHighQualityRecording) }
      // Not .measurement: it turns the input gain off, and speech then comes in at about -40 dB.
      try session.setCategory(.playAndRecord, mode: .default, options: options)
      // Else iOS mutes the keyboard's haptic, which comes when the recording has begun.
      try? session.setAllowHapticsAndSystemSoundsDuringRecording(true)
    }
    // Just after another app opened this one, the first tries can fail.
    for attempt in 1...5 {
      do { return try session.setActive(true) } catch {
        if attempt == 5 { throw error }
        try await Task.sleep(nanoseconds: 200_000_000)
      }
    }
  }

  private func startEngine() throws {
    stopEngine()
    let engine = AVAudioEngine()
    if TestInput.wav != nil {
      let player = AVAudioPlayerNode()
      engine.attach(player)
      let format = engine.mainMixerNode.outputFormat(forBus: 0)
      engine.connect(player, to: engine.mainMixerNode, format: format)
      guard let quiet = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 48_000) else { throw CaptureError.busy }
      quiet.frameLength = 48_000  // new buffers are all zeros
      try engine.start()
      player.scheduleBuffer(quiet, at: nil, options: .loops)
      player.play()
      silence = player
    } else {
      let input = engine.inputNode
      let format = input.inputFormat(forBus: 0)
      guard format.channelCount > 0, format.sampleRate > 0 else { throw CaptureError.busy }
      let sound = self.sound
      input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in sound.take(buffer) }
      engine.prepare()
      do { try engine.start() } catch {
        input.removeTap(onBus: 0)
        throw error
      }
    }
    self.engine = engine
  }

  private func stopEngine() {
    silence?.stop()
    silence = nil
    if TestInput.wav == nil { engine?.inputNode.removeTap(onBus: 0) }
    engine?.stop()
    engine = nil
  }

  private func stopObserving() {
    observers.forEach(NotificationCenter.default.removeObserver)
    observers = []
  }

  private func observe() {
    let center = NotificationCenter.default
    func on(_ name: Notification.Name, _ handle: @escaping @MainActor (Notification) -> Void) {
      observers.append(center.addObserver(forName: name, object: nil, queue: .main) { note in
        MainActor.assumeIsolated { handle(note) }
      })
    }
    on(AVAudioSession.interruptionNotification) { [weak self] note in
      let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init)
      if type == .began {
        AppLog.shared.add("interruption began")
        self?.onLost?()
      } else if type == .ended {
        let options = AVAudioSession.InterruptionOptions(
          rawValue: note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
        AppLog.shared.add("interruption ended, should resume: \(options.contains(.shouldResume))")
        // Without it another app still has the microphone. The session then waits until this app is opened.
        if options.contains(.shouldResume) { self?.onBack?() }
      }
    }
    on(UIApplication.didBecomeActiveNotification) { [weak self] _ in self?.onBack?() }
    // Nothing says when these end: start again at once.
    on(AVAudioSession.mediaServicesWereResetNotification) { [weak self] _ in
      AppLog.shared.add("audio service restarted")
      self?.onLost?()
      self?.onBack?()
    }
    // Another microphone: headphones came or went. The engine has stopped; what was recorded stays.
    on(.AVAudioEngineConfigurationChange) { [weak self] note in
      guard let self, let engine = self.engine, note.object as? AVAudioEngine === engine, !engine.isRunning else { return }
      do { try self.startEngine() } catch {
        self.onLost?()
        self.onBack?()
      }
    }
  }
}

/// Turns the microphone's buffers into 16 kHz mono samples and loudness bars. Buffers come on the audio thread.
private final class SoundKeeper: @unchecked Sendable {
  /// One bar of the waveform.
  private static let bar = DictationAudio.sampleRate / 20
  /// How many bars go out at once: ten messages a second.
  private static let barsPerMessage = 2

  private let lock = NSLock()
  private var isKeeping = false
  private var taken = 0
  private var samples: [Float] = []
  private var measured = 0
  private var bars: [Float] = []
  private var converter: AVAudioConverter?
  private var onLevels: (([Float]) -> Void)?
  private let format = AVAudioFormat(
    commonFormat: .pcmFormatFloat32, sampleRate: Double(DictationAudio.sampleRate), channels: 1, interleaved: false)!

  func start(onLevels: @escaping ([Float]) -> Void) {
    lock.withLock {
      samples = []
      bars = []
      measured = 0
      converter = nil
      self.onLevels = onLevels
      isKeeping = true
    }
  }

  /// How many buffers have come.
  var count: Int { lock.withLock { taken } }

  func samples(from start: Int) -> [Float] {
    lock.withLock { start < samples.count ? Array(samples[start...]) : [] }
  }

  func stop() -> [Float] {
    lock.withLock {
      isKeeping = false
      onLevels = nil
      defer { samples = [] }
      return samples
    }
  }

  func take(_ buffer: AVAudioPCMBuffer) {
    lock.lock()
    guard isKeeping else { return lock.unlock() }
    append(buffer)
    taken += 1
    while samples.count - measured >= Self.bar {
      bars.append(Self.level(samples[measured..<measured + Self.bar]))
      measured += Self.bar
    }
    var ready: [Float] = []
    if bars.count >= Self.barsPerMessage { swap(&ready, &bars) }
    let send = onLevels
    lock.unlock()
    if !ready.isEmpty { send?(ready) }
  }

  private func append(_ buffer: AVAudioPCMBuffer) {
    if converter?.inputFormat != buffer.format { converter = AVAudioConverter(from: buffer.format, to: format) }
    let ratio = format.sampleRate / buffer.format.sampleRate
    guard let converter,
      let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32)
    else { return }
    var given = false
    converter.convert(to: out, error: nil) { _, status in
      status.pointee = given ? .noDataNow : .haveData
      defer { given = true }
      return given ? nil : buffer
    }
    guard out.frameLength > 0, let data = out.floatChannelData?[0] else { return }
    samples.append(contentsOf: UnsafeBufferPointer(start: data, count: Int(out.frameLength)))
  }

  /// 0 for -50 dB and quieter, 1 for -10 dB and louder.
  private static func level(_ samples: ArraySlice<Float>) -> Float {
    let power = samples.reduce(Float(0)) { $0 + $1 * $1 } / Float(max(1, samples.count))
    return max(0, min(1, (10 * log10(max(power, 1e-10)) + 50) / 40))
  }
}
