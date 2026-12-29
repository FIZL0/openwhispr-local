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
    Group {
      SettingsSectionHeader(title: "Not turned into text yet")
      ForEach(recordings, id: \.dictation) { recording in
        RecentCard(date: recording.recordedAt) {
          Text("Recording, \(Duration.seconds(recording.seconds).formatted(.time(pattern: .minuteSecond)))")
            .font(.body).monospacedDigit().foregroundStyle(AppColors.text)
        } buttons: {
          if (trying ?? RecentFixture.trying) == recording.dictation {
            CardProgress(text: "Working…").frame(minHeight: 32)
          } else {
            Button { tryAgain(recording) } label: { Label("Try again", systemImage: "arrow.clockwise") }
              .accessibilityLabel("Try again, \(recording.recordedAt.recentName)")
              .accessibilityInputLabels(["Try again"])
              .accessibilityIdentifier("retryRecording")
              .frame(maxWidth: .infinity, alignment: .leading)
          }
          Button(role: .destructive) { deleting = recording } label: { Label("Delete", systemImage: "trash") }
            .accessibilityLabel("Delete, \(recording.recordedAt.recentName)")
            .accessibilityInputLabels(["Delete"])
            .accessibilityIdentifier("deleteRecording")
        }
        .disabled((trying ?? RecentFixture.trying) != nil)
      }
      CardNote("Try again turns a recording into text, which then shows below. They stay on this iPhone until then.")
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
