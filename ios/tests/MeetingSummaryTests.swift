// sources: Sources/App/Meetings/Recording/Meeting.swift Sources/App/Meetings/Recording/MeetingStore.swift
// sources: Sources/App/Meetings/Speakers/MeetingSpeakers.swift Sources/App/Meetings/Speakers/MeetingTranscript.swift
// sources: Sources/App/Meetings/Speakers/MeetingDetails.swift
// sources: Sources/App/Meetings/Summary/MeetingSummary.swift Sources/App/Meetings/Summary/SummaryPrompt.swift
// sources: Sources/App/Meetings/Summary/MeetingSummarizer.swift Sources/App/Meetings/Summary/MeetingExport.swift
// sources: Sources/App/Meetings/Summary/SummaryResidency.swift Sources/App/Meetings/Summary/MeetingFinishWork.swift Sources/App/Session/ModelResidency.swift
import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

private final class Asked: @unchecked Sendable {
  private let lock = NSLock()
  private var stored: [String] = []
  var all: [String] { lock.withLock { stored } }
  func add(_ text: String) { lock.withLock { stored.append(text) } }
}

/// A server that answers each chat request with the next of `replies`; nil breaks the connection.
private final class Server: HTTPTransport, @unchecked Sendable {
  private let lock = NSLock()
  private var replies: [String?]
  let asked = Asked()
  init(_ replies: [String?]) { self.replies = replies }

  func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
    let ok = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
    guard let body = request.httpBody else { return (Data("{}".utf8), ok) }
    asked.add(String(decoding: body, as: UTF8.self))
    guard let reply = lock.withLock({ replies.isEmpty ? nil : replies.removeFirst() }) else {
      throw URLError(.networkConnectionLost)
    }
    let json: [String: Any] = ["choices": [["message": ["content": reply], "finish_reason": "stop"]]]
    return (try JSONSerialization.data(withJSONObject: json), ok)
  }
}

private func notes(_ point: String, decision: String = "None", action: String = "None") -> String {
  "KEY POINTS\n- \(point)\n\nDECISIONS\n- \(decision)\n\nACTION ITEMS\n- \(action)"
}

private func said(_ speaker: Int?, _ text: String, at start: TimeInterval = 0) -> MeetingParagraph {
  MeetingParagraph(start: start, speaker: speaker, text: text)
}

/// A meeting of so many lines of about 30 tokens.
private func long(_ lines: Int) -> [MeetingParagraph] {
  (0..<lines).map { said($0 % 2 + 1, "Line \($0) is about the budget of the next year and what we do with it all.") }
}

private func chunk(_ start: TimeInterval, _ words: [(String, TimeInterval, TimeInterval)]) -> MeetingChunk {
  MeetingChunk(
    start: start, end: start + 15, text: words.map(\.0).joined(separator: " "),
    words: words.map { MeetingWord(text: $0.0, start: $0.1, end: $0.2) })
}

/// A clock that only moves when someone sleeps, a second each time.
private final class Clock: @unchecked Sendable {
  private let lock = NSLock()
  private var seconds: TimeInterval = 0
  var slept: TimeInterval { lock.withLock { seconds } }
  var now: Date { Date(timeIntervalSince1970: 1_800_000_000 + slept) }
  func sleep() { lock.withLock { seconds += 1 } }
}

/// The first this many calls never return, whatever is done to them, as when Core ML or llama.cpp hangs.
private final class Hanging: @unchecked Sendable {
  private let lock = NSLock()
  private var left: Int
  private var count = 0
  init(_ calls: Int) { left = calls }
  var calls: Int { lock.withLock { count } }
  func pass() async {
    let hangs = lock.withLock { count += 1; left -= 1; return left >= 0 }
    if hangs { await withUnsafeContinuation { (_: UnsafeContinuation<Void, Never>) in } }
  }
}

private struct Writer: SummaryWriting {
  let hanging: Hanging
  func ask(_ prompt: CleanupPrompt) async throws -> String {
    await hanging.pass()
    return notes("Fine.")
  }
  func interrupt() {}
}

/// Meetings that are transcribed, and the work that comes after, with a speaker finder and a Summary model that hang.
@MainActor
private final class FinishRig {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent("owl-" + UUID().uuidString)
  let store: MeetingStore
  let finder: Hanging, writer: Hanging
  var problems: [UUID: String] = [:]
  var steps: [UUID: MeetingFinishWork.Step] = [:]
  private(set) var work: MeetingFinishWork!

  init(finderHangs: Int = 0, finderSeconds: Double = 0, writerHangs: Int = 0) {
    store = MeetingStore(directory: directory)
    (finder, writer) = (Hanging(finderHangs), Hanging(writerHangs))
    let store = store, finder = finder, writer = writer
    work = MeetingFinishWork(.init(
      store: store,
      findSpeakers: { _ in
        await finder.pass()
        // Not to be stopped, like Core ML.
        await Task.detached { try? await Task.sleep(nanoseconds: UInt64(finderSeconds * 1_000_000_000)) }.value
        return MeetingSpeakers(turns: [SpeakerTurn(start: 0, end: 5, speaker: 1)])
      },
      server: { nil }, writer: { _ in ("Phone", Writer(hanging: writer)) },
      needsSpeakers: { store.speakers($0) == nil }, needsSummary: { store.summary($0) == nil },
      language: { _ in nil }, untilFree: {}, memoryMB: { 0 },
      onStep: { [unowned self] in steps[$0] = $1 }, onProblem: { [unowned self] in problems[$0] = $1 },
      onSaved: {}, log: { _, _ in }, limits: FinishLimits(speakers: 0.2, summary: 0.2)))
  }

  deinit { try? FileManager.default.removeItem(at: directory) }

  func meeting() throws -> UUID {
    let meeting = Meeting(startedAt: Date())
    try store.add(meeting)
    try store.append(MeetingChunk(start: 0, end: 5, text: "We start on Monday."), to: meeting.id)
    return meeting.id
  }

  /// One after the other, as `MeetingFinisher` does. False when that is still not done after 5 s.
  func finish(_ ids: UUID...) async -> Bool {
    let work = work!
    let all = Task { for id in ids { await work.finish(id) } }
    return (try? await withDeadline(5) { await all.value }) != nil
  }
}

@main
struct MeetingSummaryTests {
  static func main() async {
    await prompts()
    await replies()
    await summarizing()
    await speakers()
    await exporting()
    await files()
    await memoryWarnings()
    await hanging()
    Harness.finish("MeetingSummaryTests")
  }

  @MainActor
  static func hanging() async {
    await Harness.test("a speaker finder that never returns: the summary still follows, and the next meeting") {
      let rig = FinishRig(finderHangs: 1)
      let first = try rig.meeting(), second = try rig.meeting()
      expect(await rig.finish(first, second), "an end; it is still at \(rig.steps)")
      expect(rig.store.speakers(first) == nil)
      expectEqual(rig.store.summary(first)?.keyPoints, ["Fine."])
      expectEqual(rig.store.tries(first), MeetingTries(speakers: 1, summary: 0))
      expect(rig.store.speakers(second) != nil && rig.store.summary(second) != nil, "the next meeting to be finished")
    }
    await Harness.test("a Summary model that never returns: the meeting says so, the next goes on, and it can be tried again") {
      let rig = FinishRig(writerHangs: 1)
      let first = try rig.meeting(), second = try rig.meeting()
      expect(await rig.finish(first, second), "an end; it is still at \(rig.steps)")
      expect(rig.store.speakers(first) != nil && rig.store.summary(first) == nil)
      expectEqual(rig.problems, [first: "The summary could not be written."])
      expectEqual(rig.store.tries(first), MeetingTries(speakers: 0, summary: 1))
      expectEqual(rig.store.summary(second)?.keyPoints, ["Fine."])
      expect(await rig.finish(first), "an end of the second try")
      expectEqual(rig.store.summary(first)?.keyPoints, ["Fine."])
      expectEqual(rig.problems, [:])
    }
    await Harness.test("a speaker finder that always hangs is not started again and again") {
      let rig = FinishRig(finderHangs: 9)
      let ids = try (0..<4).map { _ in try rig.meeting() }
      expect(await rig.finish(ids[0], ids[1], ids[2], ids[3]), "an end; it is still at \(rig.steps)")
      expectEqual(rig.finder.calls, MeetingFinishWork.mostHungSearches)
      expectEqual(ids.map { rig.store.tries($0).speakers }, [1, 1, 0, 0])
      expect(ids.allSatisfy { rig.store.summary($0) != nil }, "every summary")
    }
    await Harness.test("a meeting deleted while its speakers are looked for in vain ends it") {
      let rig = FinishRig(finderHangs: 1), id = try rig.meeting(), work = rig.work!
      let task = Task { await work.finish(id) }
      while rig.finder.calls == 0 { try await Task.sleep(nanoseconds: 5_000_000) }
      task.cancel()
      expect((try? await withDeadline(5) { await task.value }) != nil, "an end")
      expectEqual(rig.writer.calls, 0)
      expect(rig.work.maySearchSpeakers, "one more search to be allowed")
    }
    await Harness.test("a speaker search that is only slow holds back no later one") {
      let rig = FinishRig(finderSeconds: 0.5)
      let first = try rig.meeting(), second = try rig.meeting()
      expect(await rig.finish(first, second), "an end")
      expect(rig.store.speakers(first) == nil && rig.store.speakers(second) == nil, "both to be over the limit")
      let end = Date() + 5
      while !rig.work.maySearchSpeakers, Date() < end { try await Task.sleep(nanoseconds: 20_000_000) }
      expect(rig.work.maySearchSpeakers, "a new search once they have returned")
    }
  }

  static func memoryWarnings() async {
    await Harness.test("without a memory warning the Summary model loads at once") {
      let clock = Clock(), residency = SummaryResidency()
      expect(residency.mayLoad(now: clock.now))
      try await residency.untilCooledDown(now: { clock.now }, sleep: { clock.sleep() })
      expectEqual(clock.slept, 0)
    }
    await Harness.test("after a memory warning the Summary model waits for the cool-down, from the last warning on") {
      let clock = Clock(), residency = SummaryResidency()
      residency.memoryWarning(now: clock.now)
      expect(!residency.mayLoad(now: clock.now))
      try await residency.untilCooledDown(now: { clock.now }, sleep: {
        clock.sleep()
        if clock.slept == 20 { residency.memoryWarning(now: clock.now) }
      })
      expectEqual(clock.slept, 20 + ModelResidency.coolDown)
      expect(residency.mayLoad(now: clock.now))
    }
    await Harness.test("a meeting deleted during the wait ends it") {
      let clock = Clock(), residency = SummaryResidency()
      residency.memoryWarning(now: clock.now)
      do {
        try await residency.untilCooledDown(now: { clock.now }, sleep: { throw CancellationError() })
        expect(false, "it went on")
      } catch { expect(error is CancellationError) }
    }
  }

  static func prompts() async {
    await Harness.test("the prompt has the transcript with its speakers, and thinking is off") {
      let prompts = SummaryPrompt.transcript([said(1, "Hello."), said(2, "Hi.")], language: nil, isCombined: false)
      expectEqual(prompts.count, 1)
      expectEqual(prompts[0].parts[0].user, "<transcript>\nSpeaker 1: Hello.\nSpeaker 2: Hi.\n</transcript>")
      expect(prompts[0].system.contains("KEY POINTS\n- ...\nDECISIONS\n- ...\nACTION ITEMS\n- ..."))
      expect(prompts[0].system.contains("\"Speaker 1\", exactly as given"))
      expect(prompts[0].rendered(prompts[0].parts[0]).hasSuffix("<|im_start|>assistant\n<think>\n\n</think>\n\n"))
    }
    await Harness.test("without speakers the prompt names none") {
      let prompt = SummaryPrompt.transcript([said(nil, "Hello.")], language: nil, isCombined: false)[0]
      expectEqual(prompt.parts[0].raw, "Hello.")
      expect(!prompt.system.contains("Speaker 1"))
    }
    await Harness.test("another language than English is named") {
      func system(_ language: String?) -> String {
        SummaryPrompt.transcript([said(nil, "Hallo.")], language: language, isCombined: false)[0].system
      }
      expect(system("German").contains("Write the points in German, but"))
      expectEqual(system("English"), system(nil))
    }
    await Harness.test("a long meeting goes in parts that fit and are about equally long") {
      let paragraphs = long(300)
      let prompts = SummaryPrompt.transcript(paragraphs, language: nil, isCombined: false)
      expect(prompts.count > 2, "several parts, got \(prompts.count)")
      for prompt in prompts {
        let tokens = CleanupPrompt.estimatedTokens(prompt.rendered(prompt.parts[0])) + SummaryPrompt.maxReplyTokens
        expect(tokens <= CleanupPrompt.contextSize, "\(tokens) tokens to fit")
      }
      let sizes = prompts.map { $0.parts[0].raw.count }
      expect(sizes.min()! * 10 > sizes.max()! * 9, "equal parts, got \(sizes)")
      let lines = prompts.flatMap { $0.parts[0].raw.components(separatedBy: "\n") }
      expectEqual(lines, paragraphs.map { "Speaker \($0.speaker!): \($0.text)" })
    }
    await Harness.test("one endless paragraph is cut") {
      let text = Array(repeating: "We talked about it for a long time.", count: 900).joined(separator: " ")
      let prompts = SummaryPrompt.transcript([said(1, text)], language: nil, isCombined: false)
      expect(prompts.count > 2)
      for prompt in prompts {
        expect(CleanupPrompt.estimatedTokens(prompt.parts[0].raw) <= SummaryPrompt.room(system: prompt.system))
      }
    }
    await Harness.test("a reply that goes round in circles is seen") {
      expect(!SummaryPrompt.isRepeating("KEY POINTS\n- One thing.\n- Another thing.\n"))
      expect(SummaryPrompt.isRepeating("KEY POINTS\n- One thing.\n- Another thing.\n- One thing.\n"))
      expect(!SummaryPrompt.isRepeating("KEY POINTS\n- We move in May.\nDECISIONS\n- We move in May.\n"), "another list")
      expect(!SummaryPrompt.isRepeating("DECISIONS\n- None\n\nACTION ITEMS\n- None\n"))
      expect(SummaryPrompt.isRepeating("DECISIONS\n- None\nDECISIONS\n"))
      expect(!SummaryPrompt.isRepeating("KEY POINTS\n- One thing.\n- One thing."), "a line that is not whole yet")
      expectEqual(SummaryPrompt.wholeLines("KEY POINTS\n- One.\n- Tw"), "KEY POINTS\n- One.")
    }
  }

  static func replies() async {
    await Harness.test("the form that was asked for") {
      let summary = MeetingSummary(reply: notes("We move.", decision: "In May.", action: "Speaker 1 calls."))
      expectEqual(summary, MeetingSummary(keyPoints: ["We move."], decisions: ["In May."], actionItems: ["Speaker 1 calls."]))
    }
    await Harness.test("other marks for the same") {
      let reply = """
        <think>Let me see.</think>Here is the summary:

        ## **Key Points:**
        1. We **move**.
        2) The rent is 3.5 percent higher.
        ### Decisions
        * In May.
        ---
        **Action items**
        - [ ] Speaker 1: calls the landlord.
        • Speaker 2 packs.
        """
      expectEqual(MeetingSummary(reply: reply), MeetingSummary(
        keyPoints: ["We move.", "The rent is 3.5 percent higher."], decisions: ["In May."],
        actionItems: ["Speaker 1: calls the landlord.", "Speaker 2 packs."]))
    }
    await Harness.test("a point that starts with a heading's word is a point") {
      let summary = MeetingSummary(reply: "DECISIONS\n- Decisions about the roof wait until June.\n")
      expectEqual(summary?.decisions, ["Decisions about the roof wait until June."])
    }
    await Harness.test("nothing to sum up is a summary, no summary is none") {
      expectEqual(MeetingSummary(reply: "KEY POINTS\n- None\nDECISIONS: None.\nACTION ITEMS\n- None")?.isEmpty, true)
      expect(MeetingSummary(reply: "") == nil)
      expect(MeetingSummary(reply: "<think>Hm") == nil)
    }
    await Harness.test("a point is there once") {
      expectEqual(MeetingSummary(reply: "KEY POINTS\n- A thing.\n- A thing.")?.keyPoints, ["A thing."])
    }
  }

  static func summarizing() async {
    let desk = RemoteServer(address: "desk:11434", model: "qwen2.5:14b")

    await Harness.test("no server and no model: no summary") {
      await expectThrows(NoSummaryModel()) {
        _ = try await MeetingSummarizer(server: nil, onPhone: nil).summarize([said(1, "Hello.")])
      }
    }
    await Harness.test("the server writes it, in parts, and makes the notes into one") {
      let parts = SummaryPrompt.transcript(long(300), language: nil, isCombined: true).count
      let server = Server((0..<parts).map { notes("Point \($0).") } + [notes("All of it.")])
      let steps = Asked()
      let summary = try await MeetingSummarizer(
        server: desk, client: RemoteClient(transport: server), onPhone: ("Phone", { _ in fatalError("not asked") })
      ).summarize(long(300)) { steps.add("\($0)/\($1)") }
      expectEqual(summary, MeetingSummary(keyPoints: ["All of it."], writtenBy: "qwen2.5:14b"))
      expectEqual(steps.all, (1...parts + 1).map { "\($0)/\(parts + 1)" })
      expect(server.asked.all.last!.contains("- Point 0."), "the notes in the last request")
      expect(server.asked.all[0].contains("\"enable_thinking\":false"))
    }
    await Harness.test("a server that breaks off is asked once more") {
      let server = Server([nil, notes("Fine.")])
      let summary = try await MeetingSummarizer(server: desk, client: RemoteClient(transport: server), onPhone: nil)
        .summarize([said(1, "Hello.")])
      expectEqual(summary.keyPoints, ["Fine."])
    }
    await Harness.test("a server that fails leaves it to the phone, or says why") {
      let summary = try await MeetingSummarizer(
        server: desk, client: RemoteClient(transport: Server([])), onPhone: ("Phone", { _ in notes("Fine.") })
      ).summarize([said(1, "Hello.")])
      expectEqual(summary, MeetingSummary(keyPoints: ["Fine."], writtenBy: "Phone"))
      do {
        _ = try await MeetingSummarizer(server: desk, client: RemoteClient(transport: Server([])), onPhone: nil)
          .summarize([said(1, "Hello.")])
        expect(false, "to throw")
      } catch { expect(error is RemoteError, "the server's error, got \(error)") }
    }
    await Harness.test("a cleanup model on the server is not asked for a summary") {
      let server = Server([notes("Wrong.")])
      let summary = try await MeetingSummarizer(
        server: RemoteServer(address: "desk", model: "openwhispr-text-edit-2b"), client: RemoteClient(transport: server),
        onPhone: ("Phone", { _ in notes("Fine.") })
      ).summarize([said(1, "Hello.")])
      expectEqual(summary.writtenBy, "Phone")
      expectEqual(server.asked.all, [])
    }
    await Harness.test("on the phone the notes of the parts are put together") {
      let count = Asked()
      let summary = try await MeetingSummarizer(
        server: nil,
        onPhone: ("Phone", { _ in
          count.add("")
          return notes("Point \(count.all.count).", decision: "The same.", action: count.all.count == 2 ? "Call." : "None")
        })
      ).summarize(long(300))
      expectEqual(count.all.count, SummaryPrompt.transcript(long(300), language: nil, isCombined: false).count)
      expectEqual(summary.keyPoints, (1...count.all.count).map { "Point \($0)." })
      expectEqual(summary.decisions, ["The same."])
      expectEqual(summary.actionItems, ["Call."])
    }
    await Harness.test("a reply that is no summary is an error") {
      await expectThrows(MeetingSummarizer.Failure.noSummary) {
        _ = try await MeetingSummarizer(server: nil, onPhone: ("Phone", { _ in "" })).summarize([said(1, "Hello.")])
      }
    }
  }

  static func speakers() async {
    let turns = [SpeakerTurn(start: 0, end: 3.1, speaker: 1), SpeakerTurn(start: 3.4, end: 6, speaker: 2)]

    await Harness.test("speakers are numbered as they are heard") {
      let speakers = MeetingSpeakers(voices: [("S7", 5, 9), ("S2", 0, 4), ("S7", 9, 9), ("S2", 10, 12)])
      expectEqual(speakers.turns.map(\.speaker), [1, 2, 1])
      expectEqual(speakers.turns.map(\.start), [0, 5, 10])
    }
    await Harness.test("a chunk with two speakers becomes two paragraphs") {
      let chunks = [chunk(0, [("Shall", 0.5, 1), ("we?", 1, 1.6), ("Yes,", 3.5, 4), ("let's.", 4, 4.6)])]
      expectEqual(MeetingTranscript.paragraphs(chunks, turns: turns), [said(1, "Shall we?", at: 0.5), said(2, "Yes, let's.", at: 3.5)])
    }
    await Harness.test("the last word of a sentence stays with it") {
      // The other voice is said to begin a little too early.
      let early = [SpeakerTurn(start: 0, end: 2, speaker: 1), SpeakerTurn(start: 2, end: 6, speaker: 2)]
      let chunks = [chunk(0, [("We", 0, 0.5), ("start", 0.5, 1), ("on", 1, 1.4), ("Monday.", 2.1, 2.6), ("Good.", 3, 3.5)])]
      expectEqual(MeetingTranscript.paragraphs(chunks, turns: early).map(\.text), ["We start on Monday.", "Good."])
    }
    await Harness.test("one speaker over two chunks is one paragraph, until it gets long") {
      let one = [SpeakerTurn(start: 0, end: 200, speaker: 1)]
      let chunks = (0..<10).map { chunk(Double($0) * 15, [("Word", Double($0) * 15, Double($0) * 15 + 5), ("end.", Double($0) * 15 + 5, Double($0) * 15 + 14)]) }
      let paragraphs = MeetingTranscript.paragraphs(chunks, turns: one)
      expectEqual(paragraphs.map(\.start), [0, 75])
    }
    await Harness.test("a server's words are spread over the time somebody speaks") {
      let chunks = [MeetingChunk(start: 0, end: 6, text: "Shall we go now? Yes, let us go.")]
      expectEqual(MeetingTranscript.paragraphs(chunks, turns: turns).map(\.text), ["Shall we go now?", "Yes, let us go."])
    }
    await Harness.test("without speakers each chunk is a paragraph, and a failed one is kept") {
      let chunks = [
        MeetingChunk(start: 0, end: 6, text: "Hello."), MeetingChunk(start: 6, end: 12, text: ""),
        MeetingChunk(start: 12, end: 18, text: "", failed: true),
      ]
      let failed = MeetingParagraph(start: 12, speaker: nil, text: "", failed: true)
      expectEqual(MeetingTranscript.paragraphs(chunks, turns: []), [said(nil, "Hello."), failed])
      expectEqual(MeetingTranscript.paragraphs(chunks, turns: turns).last, failed)
    }
    await Harness.test("a name takes the number's place everywhere, and can be taken back") {
      var speakers = MeetingSpeakers(turns: turns)
      speakers.rename(1, to: "  Anna \n Berg ")
      expectEqual(speakers.name(1), "Anna Berg")
      expectEqual(speakers.name(2), "Speaker 2")
      expectEqual(speakers.naming("Speaker 1's plan, not Speaker 12's: Speaker 2 calls Speaker 1."), "Anna Berg's plan, not Speaker 12's: Speaker 2 calls Anna Berg.")
      speakers.rename(1, to: " ")
      expectEqual(speakers.names, [:])
    }
  }

  static func exporting() async {
    var meeting = Meeting(startedAt: Date(timeIntervalSince1970: 1_800_000_000))
    meeting.duration = 3725
    let date = Meeting.title(for: meeting.startedAt)
    meeting.title = "Launch / budget: *plan*"
    let export = MeetingExport(
      meeting: meeting,
      paragraphs: [
        said(1, "Shall we?", at: 0.5), said(2, "- [x] Yes.", at: 65),
        MeetingParagraph(start: 70, speaker: nil, text: "", failed: true),
      ],
      speakers: MeetingSpeakers(turns: [], names: [2: "Anna"]),
      summary: MeetingSummary(keyPoints: ["We start."], actionItems: ["Speaker 2 calls."], writtenBy: "Phone"))

    await Harness.test("Markdown") {
      expectEqual(export.text(.markdown), """
        # Launch / budget: \\*plan\\*

        \(date)  \nLength 1:02:05

        ## Summary

        ### Key points

        - We start.

        ### Action items

        - [ ] Anna calls.

        ## Transcript

        **Speaker 1** (0:00)  \nShall we?

        **Anna** (1:05)  \n\\- \\[x\\] Yes.

        **1:10**  \n\\[This part could not be transcribed.\\]

        """)
    }
    await Harness.test("plain text") {
      expectEqual(export.text(.plainText), """
        Launch / budget: *plan*

        \(date)
        Length 1:02:05

        SUMMARY

        Key points:
        - We start.

        Action items:
        - Anna calls.

        TRANSCRIPT

        Speaker 1 (0:00)
        Shall we?

        Anna (1:05)
        - [x] Yes.

        1:10
        [This part could not be transcribed.]

        """)
    }
    await Harness.test("without a summary or speakers there is the transcript") {
      let plain = MeetingExport(meeting: Meeting(startedAt: meeting.startedAt), paragraphs: [said(nil, "Hello.")], speakers: nil, summary: nil)
      expectEqual(plain.text(.markdown), "# \(date)\n\nLength 0:00\n\n## Transcript\n\n**0:00**  \nHello.\n")
    }
    await Harness.test("the file's name is one every system takes") {
      expectEqual(export.fileName(.markdown), "Launch - budget- -plan.md")
      var nameless = meeting
      nameless.title = "../"
      expectEqual(MeetingExport(meeting: nameless, paragraphs: [], speakers: nil, summary: nil).fileName(.plainText), "Meeting.txt")
    }
    await Harness.test("Markdown's marks are made plain, words are left alone") {
      expectEqual(MeetingExport.escaped("# one"), "\\# one")
      expectEqual(MeetingExport.escaped("12. May"), "12\\. May")
      expectEqual(MeetingExport.escaped("3.5 percent of snake_case"), "3.5 percent of snake_case")
      expectEqual(MeetingExport.escaped("_so_ *so*"), "\\_so\\_ \\*so\\*")
    }
    await Harness.test("times") {
      expectEqual([0, 59.9, 65, 3600, 3725].map(meetingClock), ["0:00", "0:59", "1:05", "1:00:00", "1:02:05"])
    }
  }

  static func files() async {
    await Harness.test("speakers and summary are kept with the meeting and go with it") {
      let directory = FileManager.default.temporaryDirectory.appendingPathComponent("owl-" + UUID().uuidString)
      defer { try? FileManager.default.removeItem(at: directory) }
      let store = MeetingStore(directory: directory), meeting = Meeting(startedAt: Date())
      try store.add(meeting)
      try Data([1]).write(to: store.audio(meeting.id))
      expect(store.speakers(meeting.id) == nil && store.summary(meeting.id) == nil)
      expectEqual(store.tries(meeting.id), MeetingTries())
      let speakers = MeetingSpeakers(turns: [SpeakerTurn(start: 0, end: 1, speaker: 1)], names: [1: "Anna"])
      let summary = MeetingSummary(keyPoints: ["We start."], writtenBy: "Phone")
      try store.save(speakers, for: meeting.id)
      try store.save(summary, for: meeting.id)
      let again = MeetingStore(directory: directory)
      expectEqual(again.speakers(meeting.id), speakers)
      expectEqual(again.summary(meeting.id), summary)
      try again.delete(meeting.id)
      expect(!FileManager.default.fileExists(atPath: again.folder(meeting.id).path), "the folder, audio too, to be gone")
      expect((try? again.save(summary, for: meeting.id)) == nil, "nothing to be written for a deleted meeting")
    }
  }
}
