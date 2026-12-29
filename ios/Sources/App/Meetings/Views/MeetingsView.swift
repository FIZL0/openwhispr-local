import SwiftUI

/// Starts and ends a meeting, and lists the recorded ones.
struct MeetingsView: View {
  @ObservedObject private var recorder = MeetingRecorder.shared
  @ObservedObject private var finisher = MeetingFinisher.shared
  @Environment(\.horizontalSizeClass) private var sizeClass
  @ViewState private var opened: UUID?
  @ViewState private var toDelete: Meeting?

  var body: some View {
    let page = MeetingsFixture.page ?? now
    // A list, not `SettingsPageScaffold`: only a list's rows can be swiped to delete. Its rows draw the cards.
    List {
      Group {
        // As `SettingsPageScaffold`: in a wide window the title goes in the column.
        if sizeClass == .regular {
          Text("Meetings").font(.headline).foregroundStyle(AppColors.text).padding(.bottom, 12)
        }
        RecordingCard(recording: page.recording, problem: page.problem)
        SettingsSectionHeader(title: "Recorded").padding(.top, 12).padding(.bottom, 8)
        if page.meetings.isEmpty {
          EmptyCard(icon: "person.2", title: "No meetings yet", note: "A meeting you record is listed here, with its transcript and summary.")
        }
        ForEach(page.meetings) { meeting in row(meeting, in: page) }
      }
      .frame(maxWidth: HexLayout.column(for: sizeClass), alignment: .leading)
      .padding(.horizontal, HexTheme.pageMargin)
      .frame(maxWidth: .infinity)
      .listRowInsets(EdgeInsets())
      .listRowSeparator(.hidden)
      .listRowBackground(Color.clear)
    }
    .listStyle(.plain)
    .environment(\.defaultMinListRowHeight, 0)
    .contentMargins(.top, 8, for: .scrollContent)
    .contentMargins(.bottom, 28, for: .scrollContent)
    .scrollContentBackground(.hidden)
    .background(AppColors.page.ignoresSafeArea())
    .navigationTitle(sizeClass == .regular ? "" : "Meetings")
    .navigationBarTitleDisplayMode(.inline)
    .toolbarBackground(AppColors.page, for: .navigationBar)
    .navigationDestination(item: $opened) { MeetingView(id: $0) }
    .deletesMeeting($toDelete) { recorder.delete($0.id) }
  }

  private var now: MeetingsPage {
    MeetingsPage(
      recording: recorder.current == nil ? nil : .init(seconds: recorder.elapsed, isPaused: recorder.isPaused),
      problem: recorder.problem, meetings: recorder.meetings.filter { $0.id != recorder.current }, steps: finisher.steps)
  }

  private func row(_ meeting: Meeting, in page: MeetingsPage) -> some View {
    let isFirst = meeting.id == page.meetings.first?.id, isLast = meeting.id == page.meetings.last?.id
    let top = isFirst ? HexTheme.cardRadius : 0, bottom = isLast ? HexTheme.cardRadius : 0
    return Button { opened = meeting.id } label: { MeetingRow(meeting: meeting, step: page.steps[meeting.id]) }
      .buttonStyle(.plain)
      .overlay(alignment: .bottom) { if !isLast { SettingsDivider() } }
      .background(
        AppColors.card,
        in: UnevenRoundedRectangle(
          topLeadingRadius: top, bottomLeadingRadius: bottom, bottomTrailingRadius: bottom, topTrailingRadius: top,
          style: .continuous))
      .swipeActions { Button("Delete", role: .destructive) { toDelete = meeting } }
      .accessibilityIdentifier("meeting \((page.meetings.firstIndex { $0.id == meeting.id } ?? 0) + 1)")
  }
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

/// Start meeting, or the running one with its clock and End meeting.
private struct RecordingCard: View {
  @ScaledMetric(relativeTo: .subheadline) private var dotSize: CGFloat = 6.5
  let recording: MeetingsPage.Recording?
  let problem: String?

  var body: some View {
    SettingsCard {
      VStack(spacing: 14) {
        if let recording {
          VStack(spacing: 8) {
            state(recording)
            Text(meetingClock(recording.seconds))
              .font(.largeTitle.weight(.semibold)).monospacedDigit().foregroundStyle(AppColors.text)
              .accessibilityIdentifier("meetingElapsed")
            if recording.isPaused {
              Text("It goes on when the microphone is free.")
                .font(.subheadline).foregroundStyle(AppColors.textMuted).multilineTextAlignment(.center)
            }
          }
          .padding(.vertical, 6)
          Button("End meeting") { MeetingRecorder.shared.end() }
            .buttonStyle(CardPrimaryButtonStyle(isEnding: true))
            .accessibilityIdentifier("endMeeting")
        } else {
          Button("Start meeting") { MeetingRecorder.shared.start() }
            .buttonStyle(CardPrimaryButtonStyle())
            .accessibilityIdentifier("startMeeting")
        }
        if let problem { CardProblem(text: problem) }
        Text("Recording goes on with the screen off and in other apps. Tell everyone that you record.")
          .font(.footnote).foregroundStyle(AppColors.textMuted)
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      .padding(16)
    }
  }

  private func state(_ recording: MeetingsPage.Recording) -> some View {
    HStack(spacing: 6) {
      HexStatusDot(color: recording.isPaused ? AppColors.microphone : AppColors.recording, size: dotSize)
      Text(recording.isPaused ? "Paused" : "Recording").font(.subheadline.weight(.medium)).foregroundStyle(AppColors.text)
        .accessibilityIdentifier("meetingState")
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 4)
    .frame(minHeight: 28)
    .background(AppColors.pill, in: Capsule())
  }
}

private struct MeetingRow: View {
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  let meeting: Meeting
  let step: MeetingFinisher.Step?

  var body: some View {
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 3) {
        Text(meeting.title).font(.body).foregroundStyle(AppColors.text).lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
        Text(meeting.facts).font(.footnote).monospacedDigit().foregroundStyle(AppColors.textMuted)
        status.padding(.top, 2)
      }
      .multilineTextAlignment(.leading)
      .frame(maxWidth: .infinity, alignment: .leading)
      Image(systemName: "chevron.right").font(.subheadline.weight(.medium)).foregroundStyle(AppColors.textMuted)
        .accessibilityHidden(true)
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
  }

  @ViewBuilder
  private var status: some View {
    switch meeting.status {
    case .recording: CardProgress(text: "Recording…")
    case .transcribing: CardProgress(text: "Transcribing…")
    case .waiting: CardProblem(text: "Waiting for a speech model", icon: "arrow.down.circle")
    case .failed: CardProblem(text: "Transcription failed")
    case .done: if let step { CardProgress(text: step.text) }
    }
  }
}

extension Meeting {
  /// When it was, unless the title says so, how long it is, and whether it was cut off.
  var facts: String {
    let date = Self.title(for: startedAt)
    return [title == date ? nil : date, meetingClock(duration), wasCutOff ? "recovered" : nil]
      .compactMap { $0 }.joined(separator: " · ")
  }
}
