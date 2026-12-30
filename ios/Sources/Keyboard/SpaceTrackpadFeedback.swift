import UIKit
import os

/// The space bar trackpad's haptics, in both keyboards (build.sh compiles this file into both): Hex's
/// `TrackpadHapticFeedback` on the iPhone, silent without Full Access. A test build logs each one.
@MainActor
final class SpaceTrackpadFeedback {
  private let feedback = TrackpadHapticFeedback(
    driver: UIKitTrackpadHapticDriver(selectionGenerator: UISelectionFeedbackGenerator()))
  private static let log = Logger(subsystem: "OpenWhisprLocal", category: "trackpad")
  private static let isTestBuild = Bundle.main.object(forInfoDictionaryKey: "OWLTestBuild") as? Bool == true

  init(allows: @escaping () -> Bool) {
    feedback.allowsHaptics = allows
    feedback.boundaryHapticsEnabled = { true }
  }

  func handle(_ event: TrackpadHapticEvent) {
    if Self.isTestBuild {
      let isSilent = !feedback.allowsHaptics()
      Self.log.notice("trackpad haptic: \(String(describing: event.kind), privacy: .public)\(isSilent ? ", silent" : "", privacy: .public)")
    }
    feedback.handle(event)
  }

  func quietMove(at time: TimeInterval) { feedback.keepWarmDuringMovement(at: time) }
  func end() { feedback.tearDown() }
}
