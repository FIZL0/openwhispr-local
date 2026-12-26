// Follows OpenWhispr, openwhispr-mobile/modules/live-activity/ios/EndMeetingIntent.swift (commit 41454d8). MIT License,
// Copyright (c) 2026 Gizmo Labs Inc. See NOTICE.
import AppIntents
import Foundation

/// The End button of the Live Activity. It only sends a signal, so it works in whichever process iOS runs it; the app is
/// alive to hear it, because it is recording.
///
/// iOS finds it through Metadata.appintents, which ios/intent_metadata.py writes: change both together.
struct EndMeetingIntent: LiveActivityIntent {
  static let title: LocalizedStringResource = "End meeting"
  static let isDiscoverable = false

  func perform() async throws -> some IntentResult {
    CFNotificationCenterPostNotification(
      CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(EndMeetingSignal.name as CFString), nil, nil, true)
    return .result()
  }
}
