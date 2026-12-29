import Foundation

/// What the Meetings screen shows.
struct MeetingsPage {
  struct Recording {
    var seconds: TimeInterval
    var isPaused = false
  }

  var recording: Recording?
  /// Why the last meeting could not start, or ended by itself.
  var problem: String?
  /// The ones that have ended, newest first.
  var meetings: [Meeting] = []
  /// What is still being done after the transcript, by meeting.
  var steps: [UUID: MeetingFinisher.Step] = [:]
}

/// What the screen of one meeting shows.
struct MeetingPage {
  var meeting: Meeting
  var content = MeetingContent()
  var step: MeetingFinisher.Step?
  /// Why the last summary was not written.
  var problem: String?
  var hasSummaryModel = true
  var hasSpeakerLabels = true
}

/// What a meeting's files say.
struct MeetingContent {
  var paragraphs: [MeetingParagraph] = []
  var speakers: MeetingSpeakers?
  var summary: MeetingSummary?
  /// Some of it came without word times, from a server.
  var isGuessed = false

  /// How long each speaker spoke, the first one heard first.
  var times: [(speaker: Int, seconds: TimeInterval)] = []

  init(
    paragraphs: [MeetingParagraph] = [], speakers: MeetingSpeakers? = nil, summary: MeetingSummary? = nil,
    isGuessed: Bool = false
  ) {
    (self.paragraphs, self.speakers, self.summary, self.isGuessed) = (paragraphs, speakers, summary, isGuessed)
    let spoken = Dictionary(grouping: speakers?.turns ?? [], by: \.speaker)
    times = spoken.keys.sorted().map { speaker in
      (speaker, (spoken[speaker] ?? []).reduce(0) { $0 + $1.end - $1.start })
    }
  }

  init(of id: UUID, in store: MeetingStore) {
    self.init(
      paragraphs: store.paragraphs(id), speakers: store.speakers(id), summary: store.summary(id),
      isGuessed: store.chunks(id).contains { $0.words.isEmpty && !$0.text.isEmpty })
  }
}

extension MeetingFinisher.Step {
  var text: String {
    switch self {
    case .waiting: return "Waiting for its turn…"
    case .speakers: return "Finding speakers…"
    case .summary(let part, let all): return all > 1 ? "Writing summary, part \(part) of \(all)…" : "Writing summary…"
    }
  }
}
