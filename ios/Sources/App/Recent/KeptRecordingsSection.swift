import SwiftUI

/// In Recent: the recordings that gave no text, each to try again or delete.
struct KeptRecordingsSection: View {
  let recordings: [KeptRecording]
  /// Something changed: read the lists again.
  let changed: () -> Void
  @ViewState private var trying: UUID?
  @ViewState private var problem: String?
  @ViewState private var deleting: KeptRecording?

  var body: some View {
    Section {
      ForEach(recordings, id: \.dictation) { recording in
        VStack(alignment: .leading, spacing: 8) {
          Text(recording.recordedAt.formatted(date: .abbreviated, time: .shortened))
            .font(.footnote).foregroundStyle(.secondary)
          Text("Recording, \(Duration.seconds(recording.seconds).formatted(.time(pattern: .minuteSecond)))")
          HStack {
            Button { tryAgain(recording) } label: {
              if trying == recording.dictation {
                HStack(spacing: 6) { ProgressView(); Text("Working…") }
              } else {
                Label("Try again", systemImage: "arrow.clockwise")
              }
            }
            .accessibilityIdentifier("retryRecording")
            Spacer()
            Button(role: .destructive) { deleting = recording } label: { Label("Delete", systemImage: "trash") }
              .accessibilityIdentifier("deleteRecording")
          }
          .font(.subheadline)
          // Without it a tap anywhere in the row presses both.
          .buttonStyle(.borderless)
          .padding(.top, 4)
          .disabled(trying != nil)
        }
        .padding(.vertical, 4)
      }
    } header: {
      Text("Not turned into text yet")
    } footer: {
      Text("Try again turns a recording into text, which then shows below. They stay on this iPhone until then.")
    }
    .alert(problem ?? "", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {}
    .alert(
      "Delete this recording?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
      presenting: deleting
    ) { recording in
      Button("Delete", role: .destructive) { delete(recording) }
      Button("Cancel", role: .cancel) {}
    } message: { _ in
      Text("What you said can't be brought back.")
    }
  }

  private func tryAgain(_ recording: KeptRecording) {
    trying = recording.dictation
    Task {
      problem = await DictationSession.shared.retry(recording)
      trying = nil
      changed()
    }
  }

  private func delete(_ recording: KeptRecording) {
    do { try KeptRecordings.shared.delete(recording.dictation) } catch { problem = "Could not delete the recording. Try again." }
    changed()
  }
}
