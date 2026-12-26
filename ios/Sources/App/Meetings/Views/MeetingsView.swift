import SwiftUI

/// Starts and ends a meeting, and lists the recorded ones.
struct MeetingsView: View {
  @ObservedObject private var recorder = MeetingRecorder.shared
  @ObservedObject private var finisher = MeetingFinisher.shared
  @ViewState private var toDelete: Meeting?

  var body: some View {
    List {
      Section {
        if recorder.current != nil {
          VStack(spacing: 6) {
            Text(meetingClock(recorder.elapsed)).font(.largeTitle.monospacedDigit())
              .accessibilityIdentifier("meetingElapsed")
            Text(recorder.isPaused ? "Paused. It goes on when the microphone is free." : "Recording")
              .font(.subheadline).foregroundStyle(.secondary).accessibilityIdentifier("meetingState")
          }
          .frame(maxWidth: .infinity)
          Button("End meeting", role: .destructive) { recorder.end() }.accessibilityIdentifier("endMeeting")
        } else {
          Button { recorder.start() } label: { Label("Start meeting", systemImage: "record.circle") }
            .accessibilityIdentifier("startMeeting")
        }
        if let problem = recorder.problem { Text(problem).foregroundStyle(.red) }
      } footer: {
        Text("Recording goes on with the screen off and in other apps. Tell everyone that you record.")
      }
      Section("Meetings") {
        if ended.isEmpty { Text("None yet.").foregroundStyle(.secondary) }
        ForEach(ended) { meeting in
          NavigationLink { MeetingView(id: meeting.id) } label: {
            MeetingRow(meeting: meeting, step: finisher.steps[meeting.id])
          }
          .swipeActions { Button("Delete", role: .destructive) { toDelete = meeting } }
        }
      }
    }
    .navigationTitle("Meetings")
    .deletesMeeting($toDelete) { recorder.delete($0.id) }
  }

  private var ended: [Meeting] { recorder.meetings.filter { $0.id != recorder.current } }
}

extension View {
  /// Asks before a meeting is deleted for good.
  func deletesMeeting(_ meeting: Binding<Meeting?>, _ delete: @escaping (Meeting) -> Void) -> some View {
    confirmationDialog(
      "Delete this meeting?",
      isPresented: Binding(get: { meeting.wrappedValue != nil }, set: { if !$0 { meeting.wrappedValue = nil } }),
      titleVisibility: .visible, presenting: meeting.wrappedValue
    ) { meeting in
      Button("Delete meeting", role: .destructive) { delete(meeting) }
    } message: { _ in
      Text("Its recording, transcript and summary are deleted from this iPhone.")
    }
  }
}

private struct MeetingRow: View {
  let meeting: Meeting
  let step: MeetingFinisher.Step?

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(meeting.title).lineLimit(2)
      Text(facts.joined(separator: " · ")).font(.footnote).foregroundStyle(.secondary)
    }
    .accessibilityElement(children: .combine)
  }

  private var facts: [String] {
    // The title says when it was, until the person gives it another.
    let date = Meeting.title(for: meeting.startedAt)
    return [
      meeting.title == date ? nil : date, meetingClock(meeting.duration), meeting.wasCutOff ? "recovered" : nil, status,
    ].compactMap { $0 }
  }

  private var status: String? {
    switch meeting.status {
    case .recording: return "recording"
    case .transcribing: return "transcribing"
    case .waiting: return "waiting for a speech model"
    case .failed: return "transcription failed"
    case .done: return step.map(\.text)
    }
  }
}

extension MeetingFinisher.Step {
  var text: String {
    switch self {
    case .waiting: return "waiting for its turn"
    case .speakers: return "finding speakers"
    case .summary(let part, let all): return all > 1 ? "writing summary, part \(part) of \(all)" : "writing summary"
    }
  }
}
