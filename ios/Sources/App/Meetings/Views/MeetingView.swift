import SwiftUI
import UIKit

/// One meeting: its title, summary, speakers and transcript, as far as they go.
struct MeetingView: View {
  let id: UUID
  @ObservedObject private var recorder = MeetingRecorder.shared
  @ObservedObject private var finisher = MeetingFinisher.shared
  @ObservedObject private var downloads = ModelDownloads.shared
  @Environment(\.dismiss) private var dismiss

  @ViewState private var content = MeetingContent()
  @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 24
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @ViewState private var title = ""
  @FocusState private var editsTitle: Bool
  @ViewState private var renamed: Int?
  @ViewState private var name = ""
  @ViewState private var shared: SharedFile?
  @ViewState private var exportFailed = false
  @ViewState private var toDelete: Meeting?

  var body: some View {
    let page = MeetingsFixture.page(of: id) ?? now
    SettingsPageScaffold(title: "Meeting") {
      if let page {
        heading(page.meeting)
        summary(page)
        speakers(page.content)
        transcript(page)
      }
    }
    .tint(AppColors.text)
    .toolbar {
      ToolbarItemGroup(placement: .topBarTrailing) {
        if let page, case let meeting = page.meeting {
          Menu {
            Button("Markdown") { export(meeting, .markdown) }
            Button("Plain text") { export(meeting, .plainText) }
          } label: { Label("Export", systemImage: "square.and.arrow.up") }
            .disabled(page.content.paragraphs.isEmpty)
            .accessibilityIdentifier("exportMeeting")
          Menu {
            Button("Write the summary again", systemImage: "arrow.clockwise") { finisher.summarizeAgain(id) }
              .disabled(meeting.status != .done || page.step != nil || page.content.paragraphs.isEmpty)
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
      title = (MeetingsFixture.page(of: id)?.meeting ?? meeting)?.title ?? ""
      read()
    }
    .onDisappear(perform: saveTitle)
    .onChange(of: recorder.chunksAdded) { read() }
    .onChange(of: finisher.changes) { read() }
    .onChange(of: meeting?.status) { read() }
  }

  private var meeting: Meeting? { recorder.meetings.first { $0.id == id } }

  private var now: MeetingPage? {
    meeting.map {
      MeetingPage(
        meeting: $0, content: content, step: finisher.steps[id], problem: finisher.problems[id],
        hasSummaryModel: finisher.hasSummaryModel, hasSpeakerLabels: downloads.isInstalled(.speakers))
    }
  }

  /// When the files change, not each time the view is drawn: a long transcript takes a while.
  private func read() { content = MeetingContent(of: id, in: .shared) }

  // MARK: - The parts

  @ViewBuilder
  private func heading(_ meeting: Meeting) -> some View {
    SettingsCard {
      VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 12) {
          TextField("Title", text: $title, axis: .vertical)
            .font(.title3.weight(.semibold))
            .foregroundStyle(AppColors.text)
            .submitLabel(.done)
            .focused($editsTitle)
            // A field that grows takes Return as a new line.
            .onChange(of: title) { old, new in
              guard new.contains(where: \.isNewline) else { return }
              if new.count == old.count + 1 {
                title = old
                editsTitle = false
              } else {  // pasted
                title = String(new.map { $0.isNewline ? " " : $0 })
              }
            }
            .onChange(of: editsTitle) { if !editsTitle { saveTitle() } }
            .accessibilityLabel("Title")
            .accessibilityIdentifier("meetingTitle")
          if !editsTitle, !dynamicTypeSize.isAccessibilitySize { pencil }
        }
        // The field itself is one line high; the pencil opens it too.
        .contentShape(Rectangle().inset(by: -10))
        .onTapGesture { editsTitle = true }
        Text(meeting.facts).font(.subheadline).monospacedDigit().foregroundStyle(AppColors.textMuted)
      }
      .padding(16)
    }
    if meeting.wasCutOff {
      CardNote("The app was closed during this meeting. The last seconds may be missing.")
    }
  }

  private var pencil: some View {
    Image(systemName: "pencil").font(.subheadline.weight(.medium)).foregroundStyle(AppColors.textMuted).accessibilityHidden(true)
  }

  @ViewBuilder
  private func summary(_ page: MeetingPage) -> some View {
    if let summary = page.content.summary {
      // An older one stays until the new one is written.
      if let step = page.step {
        card { CardProgress(text: step.text) }
      } else if let problem = page.problem {
        card { CardProblem(text: problem) }
      }
      if summary.isEmpty {
        SettingsSectionHeader(title: "Summary")
        card { muted("There was nothing to sum up.") }
      }
      ForEach(summary.sections, id: \.title) { section in
        SettingsSectionHeader(title: LocalizedStringKey(section.title))
        SettingsCard {
          ForEach(Array(section.items.enumerated()), id: \.offset) { at, item in
            if at > 0 { SettingsDivider() }
            Text(page.content.speakers?.naming(item) ?? item)
              .font(.body).foregroundStyle(AppColors.text).textSelection(.enabled)
              .fixedSize(horizontal: false, vertical: true)
              .frame(maxWidth: .infinity, alignment: .leading)
              .padding(.horizontal, 16)
              .padding(.vertical, 12)
          }
        }
      }
      if !summary.isEmpty { CardNote("Written by \(summary.writtenBy). It can be wrong: check what matters.") }
    } else if page.meeting.status == .done, !page.content.paragraphs.isEmpty {
      SettingsSectionHeader(title: "Summary")
      if let step = page.step {
        card { CardProgress(text: step.text) }
      } else if !page.hasSummaryModel {
        SettingsCard {
          muted("Download a summary model, or set up a cleanup server in Settings, to get a summary.").padding(16)
          SettingsDivider()
          models
        }
      } else {
        card {
          if let problem = page.problem { CardProblem(text: problem) } else { muted("The summary is not written yet.") }
          Button("Write the summary") { finisher.summarizeAgain(id) }.buttonStyle(CardSmallButtonStyle())
        }
      }
    }
  }

  /// Something said in a card of its own.
  private func card(@ViewBuilder _ content: () -> some View) -> some View {
    SettingsCard {
      VStack(alignment: .leading, spacing: 12) { content() }.frame(maxWidth: .infinity, alignment: .leading).padding(16)
    }
  }

  private func muted(_ text: String) -> some View {
    Text(text).font(.subheadline).foregroundStyle(AppColors.textMuted).fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
  }

  private var models: some View {
    NavigationLink { ModelsView() } label: { SettingsLinkLabel(title: "Models", icon: "arrow.down.circle") }
      .buttonStyle(.plain)
  }

  @ViewBuilder
  private func speakers(_ content: MeetingContent) -> some View {
    if !content.times.isEmpty {
      SettingsSectionHeader(title: "Speakers")
      SettingsCard {
        ForEach(content.times, id: \.speaker) { speaker, seconds in
          if speaker != content.times.first?.speaker { SettingsIconDivider() }
          Button {
            name = content.speakers?.names[speaker] ?? ""
            renamed = speaker
          } label: {
            HStack(spacing: 12) {
              if !dynamicTypeSize.isAccessibilitySize {
                Image(systemName: "person.crop.circle.fill").foregroundStyle(SpeakerColors.color(speaker)).frame(width: iconWidth)
              }
              Text(content.speakers?.name(speaker) ?? "").foregroundStyle(AppColors.text).multilineTextAlignment(.leading)
              Spacer(minLength: 8)
              Text(meetingClock(seconds)).monospacedDigit().foregroundStyle(AppColors.textMuted)
              pencil
            }
            .font(.body)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(minHeight: 54)
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("speaker \(speaker)")
          .accessibilityHint("Gives this speaker a name")
        }
      }
      CardNote("Tap a speaker to give them a name.")
      if content.isGuessed {
        CardNote("Your transcription server does not say when each word was said, so who said what is partly a guess.")
      }
    }
  }

  @ViewBuilder
  private func transcript(_ page: MeetingPage) -> some View {
    let paragraphs = page.content.paragraphs
    SettingsSectionHeader(title: "Transcript")
    switch page.meeting.status {
    case .waiting:
      SettingsCard {
        muted("Download the speech model to transcribe this meeting.").padding(16)
        SettingsDivider()
        models
      }
    case .failed:
      card {
        CardProblem(text: "The meeting could not be transcribed. Its recording is kept.")
        Button("Transcribe again") { recorder.retry(id) }.buttonStyle(CardSmallButtonStyle())
      }
    case .transcribing: card { CardProgress(text: "Transcribing…") }
    case .done: if paragraphs.isEmpty { card { muted("No speech was heard.") } }
    case .recording: EmptyView()
    }
    if !paragraphs.isEmpty {
      SettingsCard {
        // Lazy: a long meeting has hundreds of them.
        LazyVStack(alignment: .leading, spacing: 16) {
          ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, paragraph in
            self.paragraph(paragraph, speakers: page.content.speakers)
          }
        }
        .padding(16)
      }
    }
    if page.meeting.status == .done, !paragraphs.isEmpty, page.content.speakers == nil, !page.hasSpeakerLabels {
      CardNote("To see who said what, download Speaker labels in Settings › Models.")
    }
  }

  private func paragraph(_ paragraph: MeetingParagraph, speakers: MeetingSpeakers?) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        if let speaker = paragraph.speaker {
          Text(speakers?.name(speaker) ?? "").fontWeight(.semibold).foregroundStyle(SpeakerColors.color(speaker))
        }
        Text(meetingClock(paragraph.start)).monospacedDigit().foregroundStyle(AppColors.textMuted)
      }
      .font(.footnote)
      Text(paragraph.failed ? "This part could not be transcribed." : paragraph.text)
        .font(.body)
        .foregroundStyle(paragraph.failed ? AppColors.textMuted : AppColors.text)
        .textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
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
