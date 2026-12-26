import ActivityKit
import Foundation

/// What the Live Activity of a meeting shows. The app and the Live Activity's extension both compile it in.
struct MeetingActivityAttributes: ActivityAttributes {
  struct ContentState: Codable, Hashable {
    enum Phase: String, Codable {
      case recording
      /// Something else has the microphone; the recording goes on when it is free.
      case paused
      /// The recording has ended and the rest of it is being transcribed.
      case finishing
    }
    var phase: Phase
    /// Seconds of sound recorded so far.
    var seconds: TimeInterval
    /// When the recording would have begun without its interruptions: the clock counts from here.
    var countsFrom: Date
  }
}

/// What the End button tells the app. A fixed name: whoever signs the app may change the bundle IDs.
enum EndMeetingSignal {
  static let name = "com.ryha.openwhisprlocal.endMeeting"
}
