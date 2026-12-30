import AVFoundation
import UIKit

/// Plays zeros over and over, mixed with whatever else plays: public API, and no microphone. On the test iPhone it keeps
/// the app running (docs/research/cleanup-without-leaving.md).
@MainActor
final class SilentSound: Silence {
  var onLost: (() -> Void)?
  var onBack: (() -> Void)?
  private var player: AVAudioPlayer?
  private var observers: [NSObjectProtocol] = []

  var isAllowed: Bool { !Microphone.leases.isHeld }
  var isPlaying: Bool { player?.isPlaying == true }

  func play() -> Bool {
    if observers.isEmpty { observe() }
    do {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(.playback, mode: .default, options: .mixWithOthers)
      try session.setActive(true)
      let player = try self.player ?? Self.makePlayer()
      self.player = player
      guard player.play() else { throw CaptureError.busy }
      AppLog.shared.add("silence plays")
      return true
    } catch {
      AppLog.shared.add("silence refused: \(error)")
      return false
    }
  }

  func stop() {
    observers.forEach(NotificationCenter.default.removeObserver)
    observers = []
    player?.stop()
    player = nil
    guard isAllowed else { return }
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
  }

  private static func makePlayer() throws -> AVAudioPlayer {
    let rate = 8000, bytes = rate * 2 * 10  // 10 s
    let wav = WavHeader.make(sampleRate: rate, channels: 1, bitsPerSample: 16, dataBytes: UInt32(bytes)) + Data(count: bytes)
    let player = try AVAudioPlayer(data: wav)
    player.numberOfLoops = -1
    return player
  }

  private func observe() {
    func on(_ name: Notification.Name, _ handle: @escaping @MainActor (Notification) -> Void) {
      observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { note in
        MainActor.assumeIsolated { handle(note) }
      })
    }
    on(AVAudioSession.interruptionNotification) { [weak self] note in
      let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init)
      AppLog.shared.add("silence: interruption \(type == .began ? "began" : "ended")")
      // Without a look at `shouldResume`: iOS leaves it out after a recording by the keyboard, and this sound takes
      // nothing from anyone.
      if type == .began { self?.onLost?() } else { self?.onBack?() }
    }
    on(UIApplication.didBecomeActiveNotification) { [weak self] _ in self?.onBack?() }
    on(AVAudioSession.mediaServicesWereResetNotification) { [weak self] _ in
      self?.player = nil  // it is of no use after this
      self?.onBack?()
    }
  }
}
