import SwiftUI

/// Starts and ends a meeting, and lists the recorded ones.
struct MeetingRecorderView: View {
  @ObservedObject private var recorder = MeetingRecorder.shared
  @ViewState private var toDelete: Meeting?

  var body: some View {
    List {
      Section {
        if recorder.current != nil {
          VStack(spacing: 6) {
            Text(clock(recorder.elapsed)).font(.largeTitle.monospacedDigit()).accessibilityIdentifier("meetingElapsed")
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
          NavigationLink { MeetingTextView(id: meeting.id) } label: { MeetingRow(meeting: meeting) }
            .swipeActions { Button("Delete", role: .destructive) { toDelete = meeting } }
        }
      }
    }
    .navigationTitle("Meetings")
    .confirmationDialog(
      "Delete this meeting?", isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }),
      titleVisibility: .visible, presenting: toDelete
    ) { meeting in
      Button("Delete recording and transcript", role: .destructive) { recorder.delete(meeting.id) }
    }
  }

  private var ended: [Meeting] { recorder.meetings.filter { $0.id != recorder.current } }
}

private struct MeetingRow: View {
  let meeting: Meeting

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(meeting.title)
      Text(clock(meeting.duration) + status).font(.footnote).foregroundStyle(.secondary)
    }
    .accessibilityElement(children: .combine)
  }

  private var status: String {
    let cutOff = meeting.wasCutOff ? " · recovered" : ""
    switch meeting.status {
    case .recording: return " · recording"
    case .transcribing: return cutOff + " · transcribing"
    case .waiting: return cutOff + " · waiting for a speech model"
    case .done: return cutOff
    case .failed: return cutOff + " · transcription failed"
    }
  }
}

/// A meeting's transcript, as far as it goes.
private struct MeetingTextView: View {
  let id: UUID
  @ObservedObject private var recorder = MeetingRecorder.shared
  @ViewState private var chunks: [MeetingChunk] = []

  var body: some View {
    List {
      if let meeting {
        switch meeting.status {
        case .waiting: Text("Download the speech model in Settings to transcribe this meeting.")
        case .failed: Button("Transcribe again") { recorder.retry(id) }
        case .transcribing: Text("Transcribing…").foregroundStyle(.secondary)
        case .recording, .done: EmptyView()
        }
        if meeting.wasCutOff {
          Text("The app was closed during this meeting. The last seconds may be missing.").foregroundStyle(.secondary)
        }
        if meeting.status == .done, spoken.isEmpty { Text("No speech was heard.").foregroundStyle(.secondary) }
      }
      ForEach(spoken, id: \.start) { chunk in
        VStack(alignment: .leading, spacing: 2) {
          Text(clock(chunk.start)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
          Text(chunk.failed ? "This part could not be transcribed." : chunk.text).textSelection(.enabled)
        }
      }
    }
    .navigationTitle(meeting?.title ?? "")
    .onAppear { chunks = recorder.chunks(id) }
    .onChange(of: recorder.chunksAdded) { chunks = recorder.chunks(id) }
  }

  private var meeting: Meeting? { recorder.meetings.first { $0.id == id } }
  private var spoken: [MeetingChunk] { chunks.filter { $0.failed || !$0.text.isEmpty } }
}

private func clock(_ seconds: TimeInterval) -> String {
  Duration.seconds(seconds.rounded(.down))
    .formatted(.time(pattern: seconds < 3600 ? .minuteSecond : .hourMinuteSecond))
}
