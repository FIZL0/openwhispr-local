import Foundation

/// A sound nobody hears, which keeps the app running in the background (SilentSound.swift).
@MainActor
protocol Silence: AnyObject {
  /// False while something else in the app, such as a meeting, has the audio session.
  var isAllowed: Bool { get }
  var isPlaying: Bool { get }
  /// Also after an interruption. False when iOS refused it.
  func play() -> Bool
  func stop()
  /// iOS stopped it: a recording by the keyboard, a call, Siri.
  var onLost: (() -> Void)? { get set }
  /// After `onLost`: it may play again.
  var onBack: (() -> Void)? { get set }
}

/// Keeps the app running after the keyboard opened it for a cleanup, so that it cleans up the next ones in the
/// background. The microphone stays off, and the session counts as off. Each cleanup starts the time anew.
///
/// It holds no iOS calls, so ios/tests/StayReadyTests.swift runs it on Linux.
@MainActor
final class StayReady {
  private let sound: Silence
  private let defaults: UserDefaults
  /// The setting, read afresh: 0 is off.
  private let duration: () -> TimeInterval
  private let stayAwake: () -> () -> Void
  private var lastUse: Date?
  /// What the keyboard was told.
  private var told: Date?
  private var isInterrupted = false
  /// Ends the extra running time asked for during an interruption.
  private var release: (() -> Void)?
  var onLog: ((String) -> Void)?

  init(
    sound: Silence, defaults: UserDefaults, duration: @escaping () -> TimeInterval,
    stayAwake: @escaping () -> () -> Void
  ) {
    (self.sound, self.defaults, self.duration, self.stayAwake) = (sound, defaults, duration, stayAwake)
    // What an app that was killed left behind.
    ReadyUntil.clear(in: defaults)
    sound.onLost = { [weak self] in self?.lost() }
    sound.onBack = { [weak self] in self?.goOn() }
  }

  var isOn: Bool { lastUse != nil }

  /// A cleanup begins or has ended.
  func use(at now: Date) {
    guard duration() > 0, sound.isAllowed else { return end() }
    if !isOn { onLog?(String(format: "staying ready for %.0f min", duration() / 60)) }
    lastUse = now
    // The keyboard has stopped recording by now, whether or not iOS has said so.
    goOn()
  }

  /// Once a second. Just after another app opened this one, iOS can refuse the sound at first, and a change of
  /// headphones can stop it.
  func tick(now: Date) {
    guard let lastUse else { return }
    guard sound.isAllowed, now.timeIntervalSince(lastUse) < duration() else { return end() }
    if !isInterrupted { play() }
  }

  func end() {
    guard isOn else { return }
    (lastUse, told) = (nil, nil)
    isInterrupted = false
    ReadyUntil.clear(in: defaults)
    sound.stop()
    letGo()
    onLog?("no longer staying ready")
  }

  private func lost() {
    guard isOn, !isInterrupted else { return }
    isInterrupted = true
    // A short interruption then never pauses the app. After a longer one iOS wakes it.
    if release == nil { release = stayAwake() }
  }

  private func goOn() {
    guard isOn, sound.isAllowed else { return }
    isInterrupted = false
    play()
  }

  private func play() {
    guard let lastUse, sound.isPlaying || sound.play() else { return }
    letGo()
    let until = lastUse.addingTimeInterval(duration())
    if until != told { ReadyUntil.set(until, in: defaults) }
    told = until
  }

  private func letGo() {
    release?()
    release = nil
  }
}
