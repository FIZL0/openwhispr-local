// The layout follows OpenWhispr, openwhispr-mobile/plugins/activity-extension/ios/OpenWhisprActivity.swift (commit
// 41454d8). MIT License, Copyright (c) 2026 Gizmo Labs Inc. See NOTICE.
import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct MeetingActivityBundle: WidgetBundle {
  var body: some Widget { MeetingActivityWidget() }
}

/// A meeting's Live Activity, on the Lock Screen and in the Dynamic Island.
struct MeetingActivityWidget: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: MeetingActivityAttributes.self) { context in
      HStack(spacing: 12) {
        MeetingIcon(size: 36)
        MeetingStatus(state: context.state, isStale: context.isStale)
        Spacer(minLength: 8)
        if canEnd(context) { EndButton() }
      }
      .padding(16)
      .activityBackgroundTint(.black.opacity(0.6))
      .activitySystemActionForegroundColor(.white)
    } dynamicIsland: { context in
      DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          HStack(spacing: 10) {
            MeetingIcon(size: 32)
            MeetingStatus(state: context.state, isStale: context.isStale)
          }
        }
        DynamicIslandExpandedRegion(.trailing) {
          if canEnd(context) { EndButton() }
        }
      } compactLeading: {
        MeetingIcon(size: 22)
      } compactTrailing: {
        Elapsed(state: context.state, isStale: context.isStale)
          .font(.subheadline.weight(.semibold)).minimumScaleFactor(0.6).frame(maxWidth: 48)
      } minimal: {
        MeetingIcon(size: 22)
      }
      .keylineTint(.red)
    }
  }

  private func canEnd(_ context: ActivityViewContext<MeetingActivityAttributes>) -> Bool {
    context.state.phase != .finishing && !context.isStale
  }
}

private struct MeetingIcon: View {
  let size: CGFloat
  var body: some View {
    Image(systemName: "waveform.circle.fill").resizable().foregroundStyle(.white, .red).frame(width: size, height: size)
      .accessibilityHidden(true)
  }
}

private struct MeetingStatus: View {
  let state: MeetingActivityAttributes.ContentState
  /// The app has not been heard from: it was closed, or iOS suspended it.
  let isStale: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(headline).font(.headline).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
      if isStale {
        Text(advice).font(.subheadline).foregroundStyle(.white.opacity(0.7))
      } else {
        Elapsed(state: state, isStale: isStale).font(.subheadline).foregroundStyle(.white.opacity(0.7))
      }
    }
  }

  private var headline: String {
    switch state.phase {
    case .recording: return isStale ? "Recording stopped" : "Recording meeting"
    case .paused: return "Recording paused"
    case .finishing: return isStale ? "Meeting recorded" : "Transcribing meeting"
    }
  }

  /// For a Live Activity the app no longer changes. In a long call iOS only suspends the app: it may still go on.
  private var advice: String {
    switch state.phase {
    case .recording: return "Open the app to keep it"
    case .paused: return "Open the app to go on"
    case .finishing: return "Open the app to transcribe it"
    }
  }
}

private struct Elapsed: View {
  let state: MeetingActivityAttributes.ContentState
  let isStale: Bool

  var body: some View {
    if state.phase == .recording, !isStale {
      // iOS keeps this clock going by itself. It ends a Live Activity after 8 hours, so it never needs more room.
      Text(timerInterval: state.countsFrom...state.countsFrom.addingTimeInterval(8 * 3600), countsDown: false)
        .monospacedDigit()
    } else {
      Text(Duration.seconds(state.seconds), format: .time(pattern: state.seconds < 3600 ? .minuteSecond : .hourMinuteSecond))
        .monospacedDigit()
    }
  }
}

private struct EndButton: View {
  var body: some View {
    Button(intent: EndMeetingIntent()) {
      Text("End").font(.headline).foregroundStyle(.white).padding(.horizontal, 18).padding(.vertical, 9)
        .background(Capsule().fill(.white.opacity(0.2)))
    }
    .buttonStyle(.plain)
    .accessibilityLabel("End meeting")
  }
}
