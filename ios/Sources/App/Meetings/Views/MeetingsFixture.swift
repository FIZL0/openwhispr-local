import Foundation

/// `-testMeetings NAME`, in a test build only: the Meetings screens in one of their states, for pictures. The simulator
/// can't record or transcribe a meeting.
@MainActor
enum MeetingsFixture {
  static let page: MeetingsPage? = {
    guard TestInput.isTestBuild, let name = UserDefaults.standard.string(forKey: "testMeetings") else { return nil }
    let all = samples.map(\.meeting)
    switch name {
    case "empty": return MeetingsPage()
    case "problem": return MeetingsPage(problem: "Another app is using the microphone. Try again when it is done.")
    case "recording": return MeetingsPage(recording: .init(seconds: 754), meetings: all, steps: steps)
    case "paused": return MeetingsPage(recording: .init(seconds: 754, isPaused: true), meetings: all, steps: steps)
    case "list": return MeetingsPage(meetings: all, steps: steps)
    default: return nil
    }
  }()

  static func page(of id: UUID) -> MeetingPage? { page == nil ? nil : samples.first { $0.meeting.id == id } }

  private static let steps = Dictionary(uniqueKeysWithValues: samples.compactMap { page in page.step.map { (page.meeting.id, $0) } })

  /// One in each state. The row of the third is `meeting 3`.
  private static let samples: [MeetingPage] = {
    let done = MeetingContent(paragraphs: paragraphs, speakers: speakers, summary: summary)
    let spoken = MeetingContent(paragraphs: paragraphs, speakers: speakers)
    let unnamed = MeetingContent(paragraphs: paragraphs.map { .init(start: $0.start, speaker: nil, text: $0.text, failed: $0.failed) })
    return [
      MeetingPage(meeting: meeting(1, .done, title: "Launch planning"), content: done),
      MeetingPage(meeting: meeting(2, .transcribing), content: .init(paragraphs: Array(unnamed.paragraphs.prefix(2)))),
      MeetingPage(meeting: meeting(3, .failed, wasCutOff: true)),
      MeetingPage(meeting: meeting(4, .waiting)),
      MeetingPage(meeting: meeting(5, .done, title: "Weekly call with the workshop"), content: spoken, step: .summary(1, 2)),
      MeetingPage(meeting: meeting(6, .done), content: spoken, problem: "The summary could not be written."),
      MeetingPage(meeting: meeting(7, .done), content: unnamed, hasSummaryModel: false, hasSpeakerLabels: false),
      MeetingPage(meeting: meeting(8, .done)),
    ]
  }()

  private static func meeting(_ number: Int, _ status: Meeting.Status, title: String? = nil, wasCutOff: Bool = false) -> Meeting {
    var meeting = Meeting(
      id: UUID(uuidString: "00000000-0000-0000-0000-00000000000\(number)")!,
      startedAt: Date(timeIntervalSince1970: 1_798_534_800 - Double(number) * 93_600))
    if let title { meeting.title = title }
    (meeting.duration, meeting.status, meeting.wasCutOff) = (2530 - Double(number) * 211, status, wasCutOff)
    return meeting
  }

  private static let speakers = MeetingSpeakers(
    turns: [
      .init(start: 2, end: 21, speaker: 1), .init(start: 22, end: 40, speaker: 2), .init(start: 41, end: 52, speaker: 1),
      .init(start: 60, end: 71, speaker: 3),
    ], names: [1: "Maya"])

  private static let paragraphs: [MeetingParagraph] = [
    .init(start: 2, speaker: 1, text: "Let's start with the date. The printer needs the final files by the ninth, so the text has to be ready two days before that."),
    .init(start: 22, speaker: 2, text: "That works for me. I can send you the last chapter on Monday, and the pictures the day after."),
    .init(start: 41, speaker: 1, text: "Good. Then we order two hundred copies first and see how it goes."),
    .init(start: 53, speaker: nil, text: "", failed: true),
    .init(start: 60, speaker: 3, text: "I will ask the shop about the window for the first week."),
  ]

  private static let summary = MeetingSummary(
    keyPoints: ["The printer needs the final files by the ninth.", "Speaker 2 sends the last chapter on Monday, and the pictures a day later."],
    decisions: ["Order 200 copies first."], actionItems: ["Speaker 3: ask the shop about the window."],
    writtenBy: "Qwen 3.5 2B")
}
