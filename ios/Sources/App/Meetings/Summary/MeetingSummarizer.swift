import Foundation

/// There is nothing to write a summary with: no server that could, and no summary model on the phone.
struct NoSummaryModel: Error, Equatable {}

/// Writes a meeting's summary: on the person's cleanup server when they set one up, else with the summary model on the
/// phone. It holds no iOS calls, so ios/tests/MeetingSummaryTests.swift runs it on Linux.
struct MeetingSummarizer: Sendable {
  enum Failure: Error, Equatable {
    /// The model answered, but not with a summary.
    case noSummary
  }

  let server: RemoteServer?
  var client = RemoteClient()
  /// A model on the person's desktop may first have to be loaded.
  var timeout: TimeInterval = 300
  /// The summary model on the phone, by name, and how to ask it; nil when none is downloaded.
  let onPhone: (name: String, ask: @Sendable (CleanupPrompt) async throws -> String)?

  /// The language of the meeting, in English ("German"); nil when it is not known.
  var language: String?

  /// The server, unless its model only cleans up text.
  static func usable(_ server: RemoteServer?) -> RemoteServer? {
    server.flatMap { CleanupPrompt.isTextEdit($0.model) ? nil : $0 }
  }

  /// `onPart` hears which part is being worked on, of how many so far known.
  func summarize(_ paragraphs: [MeetingParagraph], onPart: @Sendable (Int, Int) async -> Void = { _, _ in }) async throws
    -> MeetingSummary
  {
    var problem: Error = NoSummaryModel()
    if let server = Self.usable(server) {
      do {
        var summary = try await write(paragraphs, isCombined: true, onPart: onPart) { try await ask(server, $0) }
        summary.writtenBy = server.model ?? "your server"
        return summary
      } catch {
        try Task.checkCancellation()
        problem = error
      }
    }
    guard let onPhone else { throw problem }
    var summary = try await write(paragraphs, isCombined: false, onPart: onPart, ask: onPhone.ask)
    summary.writtenBy = onPhone.name
    return summary
  }

  private func ask(_ server: RemoteServer, _ prompt: CleanupPrompt) async throws -> String {
    do { return try await client.complete(prompt, on: server, timeout: timeout).joined() } catch RemoteError.unreachable {
      // iOS breaks a connection when it suspends the app: once more, before the smaller model on the phone has to do it.
      try Task.checkCancellation()
      return try await client.complete(prompt, on: server, timeout: timeout).joined()
    }
  }

  /// The notes of the parts, made into one summary: by the server's model, or for the phone by putting them one after
  /// the other. The models that fit a phone copy the first part's notes and drop the rest.
  private func write(
    _ paragraphs: [MeetingParagraph], isCombined: Bool, onPart: @Sendable (Int, Int) async -> Void,
    ask: @Sendable (CleanupPrompt) async throws -> String
  ) async throws -> MeetingSummary {
    var prompts = SummaryPrompt.transcript(paragraphs, language: language, isCombined: isCombined)
    var done = 0
    while true {
      var notes: [MeetingSummary] = []
      let all = done + prompts.count + (isCombined && prompts.count > 1 ? 1 : 0)
      for prompt in prompts {
        try Task.checkCancellation()
        await onPart(done + 1, all)
        guard let part = MeetingSummary(reply: try await ask(prompt)) else { throw Failure.noSummary }
        if !part.isEmpty { notes.append(part) }
        done += 1
      }
      if notes.count <= 1 { return notes.first ?? MeetingSummary() }
      let next = SummaryPrompt.combining(
        notes, .init(hasSpeakers: paragraphs.contains { $0.speaker != nil }, language: language))
      // Also for notes so long that they do not get fewer.
      if !isCombined || next.count >= prompts.count { return .joined(notes) }
      prompts = next
    }
  }
}
