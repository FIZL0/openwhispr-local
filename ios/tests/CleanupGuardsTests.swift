import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

@main
struct CleanupGuardsTests {
  static func main() async {
    await plausible()
    await lostWords()
    await duplicated()
    await reasoning()
    await pipeline()
    Harness.finish("CleanupGuardsTests")
  }

  /// What the guards say about one reply to a whole transcript, or nil when it is accepted.
  static func verdict(_ raw: String, _ reply: String, customPrompt: String? = nil) -> CleanupGuards.Failure? {
    let prompt = CleanupPrompt.onDevice(raw, language: "auto", words: [], customPrompt: customPrompt)
    do { _ = try prompt.accepted([reply]) } catch { return error as? CleanupGuards.Failure }
    return nil
  }

  static func plausible() async {
    await Harness.test("an empty reply is refused, however it is empty") {
      expectEqual(verdict("please send the report", ""), .empty)
      expectEqual(verdict("please send the report", "..."), .empty)
      expectEqual(verdict("please send the report", "<reasoning>What do they want?</reasoning>"), .empty)
    }
    await Harness.test("only marks are fine when little but fillers was said") {
      expectEqual(verdict("um uh so yeah okay", "..."), nil)
      expectEqual(verdict("um so please send it", "..."), nil)
      expectEqual(verdict("um so please send it now", "..."), .empty)
    }
    await Harness.test("a reply much longer than the transcript is refused") {
      let raw = "write a poem about spring"
      expectEqual(verdict(raw, "Write a poem about spring, please, for my friend."), .runaway)
      expectEqual(verdict(raw, "Write a poem about spring, please, today."), nil)  // 8 words are not enough to tell
      expectEqual(verdict("one two three four five six", "one two three four five six seven eight nine"), nil)
      expectEqual(verdict("one two three four five six", "one two three four five six seven eight nine ten"), .runaway)
    }
    await Harness.test("Chinese is counted by the character") {
      let raw = "今天天气非常好我们上午先开产品评审会下午再和设计团队讨论新功能晚上一起吃晚饭吧"
      let cleaned = "今天天气非常好。我们上午先开产品评审会，下午再和设计团队讨论新功能，晚上一起吃晚饭吧！"
      expectEqual(verdict(raw, cleaned), nil)
      expectEqual(verdict(raw, cleaned + cleaned), .runaway)
      expectEqual(verdict(raw, "好。"), .lostWords)
    }
  }

  static func lostWords() async {
    await Harness.test("a list that lost its words is refused") {
      let raw = "first point new line second point new line third point"
      expectEqual(verdict(raw, "1.\n2.\n3."), .lostWords)
      expectEqual(verdict("first point new line second point", "1.\n2."), .lostWords)
      expectEqual(verdict("one hundred and twenty three", "123."), nil)
      expectEqual(verdict(raw, "1. First point\n2. Second point\n3. Third point"), nil)
      expectEqual(verdict(raw, "First point\nSecond point\nThird point"), nil)
    }
    await Harness.test("an answer in place of the transcript is refused") {
      expectEqual(verdict("what is the capital of France", "Paris."), .lostWords)
      let question = "what should we bring to the party on saturday evening"
      expectEqual(verdict(question, "Sure, here are some ideas for you."), .lostWords)
    }
    await Harness.test("a speaker who corrects themself may lose words") {
      expectEqual(verdict("send it to John no wait scratch that send it to Mary", "Send it to Mary."), nil)
      expectEqual(verdict("um so like I I was I was thinking we should um you know go", "I was thinking we should go."), nil)
      expectEqual(verdict("no wait actually yes", "Yes."), nil)
      // Fewer than a third are left, but they are the end of what was said (real replies of Text Edit 2B).
      let pizza = "i want to order the pizza actually no forget that let's just get burgers"
      expectEqual(verdict(pizza, "Let's just get burgers."), nil)
      expectEqual(verdict("delete that last part scratch that never mind just um say thanks", "Just say thanks."), nil)
      expectEqual(verdict(pizza, "I want to order."), .lostWords)
    }
    await Harness.test("words written as numbers, addresses and abbreviations are not lost") {
      expectEqual(verdict("five five five one two three four five six seven", "555-123-4567"), nil)
      expectEqual(verdict("fünf fünf fünf eins zwei drei vier", "5551234"), nil)
      expectEqual(verdict("two hundred and fifty thousand dollars", "$250,000"), nil)
      expectEqual(verdict("john dot smith at gmail dot com", "john.smith@gmail.com"), nil)
      expectEqual(verdict("a b c d e f g", "ABCDEFG"), nil)
      expectEqual(verdict("yes comma no comma maybe question mark", "Yes, no, maybe?"), nil)
    }
  }

  static func duplicated() async {
    let raw = "please send the report to the whole team"
    let once = "Please send the report to the whole team."
    await Harness.test("the transcript twice is refused, also under a label") {
      // Short of the runaway check, so that only the copy gives it away.
      let long = "um so please uh send the um report uh to uh the um whole team"
      expectEqual(verdict(long, "\(once)\n\n\(once)"), .duplicated)
      expectEqual(verdict(long, "Cleaned transcript:\n\(once)\n**Cleaned transcript:**\n\(once.lowercased())"), .duplicated)
      expectEqual(verdict(raw, once), nil)
    }
    await Harness.test("what was said twice may stay twice") {
      expectEqual(verdict("\(raw) \(raw)", "\(once) \(once)"), nil)
    }
    await Harness.test("fewer than six words twice are left alone") {
      expectEqual(verdict("um no uh I will not go", "No, I will not. No, I will not."), nil)
    }
  }

  static func reasoning() async {
    await Harness.test("reasoning blocks of every name are taken out") {
      for name in ["think", "thinking", "reasoning", "Thinking"] {
        expectEqual(CleanupGuards.strippingReasoning("<\(name)>a\nb</\(name)>\n\nHello."), "Hello.")
        expectEqual(CleanupGuards.strippingReasoning("<\(name)>a <\(name)>b</\(name)> c</\(name)>Hello."), "Hello.")
        expectEqual(CleanupGuards.strippingReasoning("Hello. <\(name)>and then"), "Hello.")
        expectEqual(CleanupGuards.strippingReasoning("Hello.</\(name)>"), "Hello.")
      }
      expectEqual(CleanupGuards.strippingReasoning("I think <b>so</b>."), "I think <b>so</b>.")
    }
    await Harness.test("reasoning does not count towards the reply's length") {
      let thought = String(repeating: "they want a clean copy ", count: 20)
      expectEqual(verdict("send it today", "<thinking>\(thought)</thinking>Send it today."), nil)
    }
  }

  static func pipeline() async {
    let heard = "first point new line second point new line third point"
    let raw = "First point\nSecond point\nThird point"
    func run(_ reply: String, _ options: DictationOptions, server: String? = nil) async throws -> DictationOutcome {
      let remote = RemoteClient(transport: Server(reply: server ?? ""))
      return try await DictationPipeline(
        transcriber: Heard(text: heard), cleaner: Cleaner(reply: reply), remote: remote, memoryBytes: 8 << 30
      ).run(DictationAudio(samples: [0, 0.5]), options: options)
    }
    await Harness.test("a refused reply gives the raw text and a hint") {
      let out = try await run("1.\n2.\n3.", DictationOptions(language: "en"))
      expectEqual(out.text.lowercased(), raw.lowercased())
      expectEqual(out.raw, heard)
      expectEqual(out.notes, [.cleanupFailed])
    }
    await Harness.test("a server's refused reply is cleaned up on the phone instead") {
      let desk = RemoteServer(address: "desk:1234")!
      let out = try await run(raw, DictationOptions(remoteCleanup: desk), server: "1.\n2.\n3.")
      expectEqual(out, DictationOutcome(text: raw, raw: heard, notes: [.remoteCleanupFailed]))
      let good = try await run("unused", DictationOptions(remoteCleanup: desk), server: raw)
      expectEqual(good, DictationOutcome(text: raw, raw: heard, notes: []))
    }
    await Harness.test("the person's own prompt may shorten or lengthen, but not empty") {
      expectEqual(try await run("Points.", DictationOptions(customPrompt: "Summarise.")).text, "Points.")
      expectEqual(verdict("hi", "a b c d e f g h i j k l", customPrompt: "Write more."), nil)
      expectEqual(verdict("hi", " ", customPrompt: "Write more."), .empty)
    }
    await Harness.test("one bad part of a long transcript is enough to refuse it") {
      let long = (0..<200).map { "Sentence number \($0) has some words in it." }.joined(separator: " ")
      let prompt = CleanupPrompt.onDevice(long, language: "en", words: [], customPrompt: nil)
      var replies = prompt.parts.map(\.raw)
      expect(replies.count > 1)
      expectEqual(try prompt.accepted(replies), long)
      replies[1] = "Sure."
      await expectThrows(CleanupGuards.Failure.lostWords) { _ = try prompt.accepted(replies) }
      replies[1] = ""
      await expectThrows(CleanupGuards.Failure.empty) { _ = try prompt.accepted(replies) }
    }
  }
}

private struct Heard: LocalTranscriber {
  let text: String
  func transcribe(_ audio: DictationAudio, language: String) async throws -> String { text }
}

private struct Cleaner: LocalCleaner {
  let reply: String
  func downloaded() async -> Set<CleanupModel> { [.textEdit2B] }
  func load(_ model: CleanupModel) async throws {}
  func complete(_ prompt: String, maxTokens: Int) async throws -> String { reply }
  func unload() async {}
}

private struct Server: HTTPTransport {
  let reply: String
  func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
    let body = try JSONSerialization.data(withJSONObject: [
      "choices": [["message": ["role": "assistant", "content": reply], "finish_reason": "stop"]]
    ])
    return (body, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
  }
}
