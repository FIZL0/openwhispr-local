// Follows OpenWhispr, openwhispr-mobile/modules/live-activity/ios/LiveActivityController.swift (commit 41454d8). MIT
// License, Copyright (c) 2026 Gizmo Labs Inc. See NOTICE.
import ActivityKit
import UIKit

/// The meeting's Live Activity: the time recorded and an End button, on the Lock Screen and in the Dynamic Island.
@MainActor
final class MeetingActivity {
  typealias State = MeetingActivityAttributes.ContentState
  /// When the app has not been heard from for this long, the Live Activity says that the recording has stopped: an app
  /// that iOS ends can't take it down.
  private static let staleAfter: TimeInterval = 120

  /// Each change waits for the one before, or an older state could land last.
  private var last: Task<Void, Never>?

  /// Shows `state`, or takes the Live Activity away with nil. iOS lets an app start one only while it is on screen, but
  /// change it at any time. Call it again now and then: see `staleAfter`.
  @discardableResult
  func show(_ state: State?) -> Task<Void, Never> {
    let before = last
    let task = Task {
      await before?.value
      await Self.apply(state)
    }
    last = task
    return task
  }

  private static func apply(_ state: State?) async {
    let shown = Activity<MeetingActivityAttributes>.activities
    guard let state else { return await endAll() }
    let content = ActivityContent(state: state, staleDate: Date() + staleAfter)
    if let activity = shown.first(where: { $0.activityState == .active || $0.activityState == .stale }) {
      return await activity.update(content)
    }
    guard state.phase != .finishing, UIApplication.shared.applicationState != .background else { return }
    guard ActivityAuthorizationInfo().areActivitiesEnabled else {
      return AppLog.shared.add("no Live Activity: they are off for this app")
    }
    do {
      _ = try Activity.request(attributes: MeetingActivityAttributes(), content: content)
      AppLog.shared.add("Live Activity started")
    } catch { AppLog.shared.add("no Live Activity: \(error)") }
  }

  nonisolated private static func endAll() async {
    for activity in Activity<MeetingActivityAttributes>.activities { await activity.end(nil, dismissalPolicy: .immediate) }
  }

  /// The app is about to be ended and gets a few seconds. This waits for the Live Activity to go, for 2 at most.
  func endNow() {
    let done = DispatchSemaphore(value: 0)
    Task.detached(priority: .high) {
      await Self.endAll()
      done.signal()
    }
    _ = done.wait(timeout: .now() + 2)
  }
}
