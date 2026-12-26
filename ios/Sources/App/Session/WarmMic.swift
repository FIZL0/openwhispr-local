/// Where the session's microphone is when iOS takes it away (a call, Siri, a restart of the audio service), so that the
/// session can start again by itself once the microphone can be had again.
///
/// Meanwhile the session counts as off: the keyboard then opens the app instead of waiting for an answer.
@MainActor
final class WarmMic {
  /// Right after a call the microphone can still be refused.
  static let tries = 3

  private enum Place { case here, away, back }

  private var place = Place.here
  /// Ends the extra running time asked for while the microphone is away.
  private var release: (() -> Void)?

  /// The session waits for its microphone.
  var isAway: Bool { place != .here }
  /// iOS says it can be had again.
  var isBack: Bool { place == .back }

  /// iOS took it. `stayAwake` keeps the app running for as long as iOS allows, so a short interruption never
  /// suspends it.
  func lost(stayAwake: () -> () -> Void) {
    place = .away
    if release == nil { release = stayAwake() }
  }

  /// It can be had again. Does nothing when no session waits for it.
  func cameBack() {
    if place == .away { place = .back }
  }

  /// It was refused after all: wait for the next sign.
  func refused() {
    if place == .back { place = .away }
    letGo()
  }

  /// The session has it again, or no longer wants it.
  func settled() {
    place = .here
    letGo()
  }

  private func letGo() {
    release?()
    release = nil
  }
}
