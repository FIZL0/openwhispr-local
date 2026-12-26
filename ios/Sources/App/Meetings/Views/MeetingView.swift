import SwiftUI
import UIKit

/// One meeting: its title, summary, speakers and transcript, as far as they go.
struct MeetingView: View {
  let id: UUID
  @ObservedObject private var recorder = MeetingRecorder.shared
  @ObservedObject private var finisher = MeetingFinisher.shared
  @ObservedObject private var downloads = ModelDownloads.shared
  @Environment(\.dismiss) private var dismiss

  @ViewState private var content = Content()
  @ViewState private var title = ""
  @FocusState private var editsTitle: Bool
  @ViewState private var renamed: Int?
  @ViewState private var name = ""
  @ViewState private var shared: SharedFile?
  @ViewState private var exportFailed = false
  @ViewState private var toDelete: Meeting?

  /// What the files say. Read when they change, not each time the view is drawn: a long transcript takes a while.
  private struct Content {
    var paragraphs: [MeetingParagraph] = []
    var speakers: MeetingSpeakers?
    var summary: MeetingSummary?
    /// How long each speaker spoke, the first one heard first.
    var times: [(speaker: Int, seconds: TimeInterval)] = []
    /// Some of it came without word times, from a server.
    var isGuessed = false
  }

  var body: some View {
    List {
      if let meeting {
        heading(meeting)
        summary(meeting)
        speakers
        transcript(meeting)
      }
    }
    .navigationTitle("Meeting")
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItemGroup(placement: .topBarTrailing) {
        if let meeting {
          Menu {
            Button("Markdown") { export(meeting, .markdown) }
            Button("Plain text") { export(meeting, .plainText) }
          } label: { Label("Export", systemImage: "square.and.arrow.up") }
            .disabled(content.paragraphs.isEmpty)
            .accessibilityIdentifier("exportMeeting")
          Menu {
            Button("Write the summary again", systemImage: "arrow.clockwise") { finisher.summarizeAgain(id) }
              .disabled(meeting.status != .done || finisher.steps[id] != nil || content.paragraphs.isEmpty)
            Button("Delete meeting", systemImage: "trash", role: .destructive) { toDelete = meeting }
          } label: { Label("More", systemImage: "ellipsis.circle") }
            .accessibilityIdentifier("moreMeeting")
        }
      }
    }
    .deletesMeeting($toDelete) { meeting in
      recorder.delete(meeting.id)
      dismiss()
    }
    .alert("Name this speaker", isPresented: Binding(get: { renamed != nil }, set: { if !$0 { renamed = nil } })) {
      TextField("Name", text: $name).accessibilityIdentifier("speakerName")
      Button("Save") { if let renamed { finisher.rename(renamed, of: id, to: name) } }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text("The name is used in this meeting only.")
    }
    .alert("The file could not be made. Is this iPhone full?", isPresented: $exportFailed) {}
    .sheet(item: $shared) { ShareSheet(file: $0.url).ignoresSafeArea() }
    .onAppear {
      title = meeting?.title ?? ""
      read()
    }
    .onDisappear(perform: saveTitle)
    .onChange(of: recorder.chunksAdded) { read() }
    .onChange(of: finisher.changes) { read() }
    .onChange(of: meeting?.status) { read() }
  }

  private var meeting: Meeting? { recorder.meetings.first { $0.id == id } }

  private func read() {
    let store = MeetingStore.shared
    var new = Content(paragraphs: store.paragraphs(id), speakers: store.speakers(id), summary: store.summary(id))
    let spoken = Dictionary(grouping: new.speakers?.turns ?? [], by: \.speaker)
    new.times = spoken.keys.sorted().map { speaker in
      (speaker, (spoken[speaker] ?? []).reduce(0) { $0 + $1.end - $1.start })
    }
    new.isGuessed = store.chunks(id).contains { $0.words.isEmpty && !$0.text.isEmpty }
    content = new
  }

  // MARK: - The parts

  private func heading(_ meeting: Meeting) -> some View {
    Section {
      TextField("Title", text: $title)
        .font(.headline)
        .submitLabel(.done)
        .focused($editsTitle)
        .onSubmit(saveTitle)
        .onChange(of: editsTitle) { if !editsTitle { saveTitle() } }
        .accessibilityIdentifier("meetingTitle")
      LabeledContent("Date", value: Meeting.title(for: meeting.startedAt))
      LabeledContent("Length", value: meetingClock(meeting.duration))
      if meeting.wasCutOff {
        Text("The app was closed during this meeting. The last seconds may be missing.")
          .font(.footnote).foregroundStyle(.secondary)
      }
    }
  }

  @ViewBuilder
  private func summary(_ meeting: Meeting) -> some View {
    if let summary = content.summary {
      // An older one stays until the new one is written.
      if let step = finisher.steps[id] {
        Section { progress(step) }
      } else if let problem = finisher.problems[id] {
        Section { Text(problem).foregroundStyle(.secondary) }
      }
      if summary.isEmpty {
        Section("Summary") { Text("There was nothing to sum up.").foregroundStyle(.secondary) }
      }
      ForEach(summary.sections, id: \.title) { section in
        Section {
          ForEach(Array(section.items.enumerated()), id: \.offset) { _, item in
            Text(content.speakers?.naming(item) ?? item).textSelection(.enabled)
          }
        } header: { Text(section.title) } footer: {
          if section.title == summary.sections.last?.title {
            Text("Written by \(summary.writtenBy). It can be wrong: check what matters.")
          }
        }
      }
    } else if meeting.status == .done, !content.paragraphs.isEmpty {
      Section("Summary") {
        if let step = finisher.steps[id] {
          progress(step)
        } else if !finisher.hasSummaryModel {
          Text("Download a summary model, or set up a cleanup server in Settings, to get a summary.")
            .foregroundStyle(.secondary)
          NavigationLink("Models") { ModelsView() }
        } else {
          Text(finisher.problems[id] ?? "The summary is not written yet.").foregroundStyle(.secondary)
          Button("Write the summary") { finisher.summarizeAgain(id) }
        }
      }
    }
  }

  private func progress(_ step: MeetingFinisher.Step) -> some View {
    HStack(spacing: 10) {
      ProgressView()
      Text(step.text.prefix(1).uppercased() + step.text.dropFirst() + "…").foregroundStyle(.secondary)
    }
    .accessibilityElement(children: .combine)
  }

  @ViewBuilder
  private var speakers: some View {
    if !content.times.isEmpty {
      Section {
        ForEach(content.times, id: \.speaker) { speaker, seconds in
          Button {
            name = content.speakers?.names[speaker] ?? ""
            renamed = speaker
          } label: {
            HStack {
              Image(systemName: "person.crop.circle.fill").foregroundStyle(Self.color(speaker))
              Text(content.speakers?.name(speaker) ?? "").foregroundStyle(Color.primary)
              Spacer()
              Text(meetingClock(seconds)).monospacedDigit().foregroundStyle(.secondary)
              Image(systemName: "pencil").foregroundStyle(.secondary)
            }
          }
          .accessibilityIdentifier("speaker \(speaker)")
          .accessibilityHint("Gives this speaker a name")
        }
      } header: { Text("Speakers") } footer: {
        Text("Tap a speaker to give them a name." + (content.isGuessed ? "\n\nYour transcription server does not say when each word was said, so who said what is partly a guess." : ""))
      }
    }
  }

  @ViewBuilder
  private func transcript(_ meeting: Meeting) -> some View {
    Section {
      switch meeting.status {
      case .waiting:
        Text("Download the speech model to transcribe this meeting.")
        NavigationLink("Models") { ModelsView() }
      case .failed: Button("Transcribe again") { recorder.retry(id) }
      case .transcribing: Text("Transcribing…").foregroundStyle(.secondary)
      case .recording, .done: EmptyView()
      }
      if meeting.status == .done, content.paragraphs.isEmpty {
        Text("No speech was heard.").foregroundStyle(.secondary)
      }
      ForEach(Array(content.paragraphs.enumerated()), id: \.offset) { _, paragraph in
        VStack(alignment: .leading, spacing: 2) {
          HStack(spacing: 6) {
            if let speaker = paragraph.speaker {
              Text(content.speakers?.name(speaker) ?? "").fontWeight(.semibold).foregroundStyle(Self.color(speaker))
            }
            Text(meetingClock(paragraph.start)).monospacedDigit().foregroundStyle(.secondary)
          }
          .font(.caption)
          Text(paragraph.failed ? "This part could not be transcribed." : paragraph.text).textSelection(.enabled)
        }
      }
    } header: { Text("Transcript") } footer: {
      if meeting.status == .done, !content.paragraphs.isEmpty, content.speakers == nil,
        !downloads.isInstalled(.speakers)
      {
        Text("To see who said what, download Speaker labels in Settings › Models.")
      }
    }
  }

  private static func color(_ speaker: Int) -> Color {
    let colors: [Color] = [.blue, .orange, .green, .purple, .pink, .teal, .indigo, .brown]
    return colors[(speaker - 1) % colors.count]
  }

  // MARK: - Changing and sharing

  private func saveTitle() {
    guard let meeting, title != meeting.title else { return }
    recorder.rename(id, to: title)
    title = self.meeting?.title ?? title
  }

  private func export(_ meeting: Meeting, _ format: MeetingExport.Format) {
    let export = MeetingExport(
      meeting: meeting, paragraphs: content.paragraphs, speakers: content.speakers, summary: content.summary)
    // A folder of its own, so that the file can have the meeting's name. `ShareSheet` deletes it.
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("export-" + UUID().uuidString)
    let file = folder.appendingPathComponent(export.fileName(format))
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      try Data(export.text(format).utf8).write(to: file)
      shared = SharedFile(url: file)
      AppLog.shared.add("meeting \(id.uuidString.prefix(4)): exported as \(format.rawValue)")
    } catch { exportFailed = true }
  }
}

private struct SharedFile: Identifiable {
  let url: URL
  var id: URL { url }
}

/// iOS's share sheet with a file, which is deleted when the sheet goes away.
private struct ShareSheet: UIViewControllerRepresentable {
  let file: URL

  func makeUIViewController(context: Context) -> UIActivityViewController {
    UIActivityViewController(activityItems: [file], applicationActivities: nil)
  }

  func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}

  static func dismantleUIViewController(_ controller: UIActivityViewController, coordinator: Coordinator) {
    try? FileManager.default.removeItem(at: coordinator.file.deletingLastPathComponent())
  }

  func makeCoordinator() -> Coordinator { Coordinator(file: file) }

  final class Coordinator {
    let file: URL
    init(file: URL) { self.file = file }
  }
}
