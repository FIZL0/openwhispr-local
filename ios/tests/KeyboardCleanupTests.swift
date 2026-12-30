import Foundation
// sources: Sources/Keyboard/DictationRemote.swift Sources/Keyboard/KeyboardDictation.swift Sources/Keyboard/KeyboardTake.swift
// sources: Sources/Keyboard/KeyboardCleanup.swift Sources/Keyboard/KeyboardPrompt.swift Sources/Keyboard/LostWords.swift
// sources: Sources/Keyboard/TextEditCleaner.swift

@main
@MainActor
struct KeyboardCleanupTests {
  final class FakeModel: KeyboardCleanupModel {
    var problem: DictationNote?
    var warmed: [String] = []
    var asked: [(system: String, part: CleanupPrompt.Part)] = []
    var examples: [[KeyboardPrompt.Example]] = []
    var reply: (String) async throws -> String = { $0 }
    func problem(language: String) -> DictationNote? { problem }
    func warm(system: String, examples: [KeyboardPrompt.Example]) {
      warmed.append(system)
      self.examples.append(examples)
    }
    func reply(to part: CleanupPrompt.Part, system: String, examples: [KeyboardPrompt.Example]) async throws -> String {
      asked.append((system, part))
      self.examples.append(examples)
      return try await reply(part.raw)
    }
  }

  static func cleaner(
    _ model: FakeModel?, words: [String] = [], customPrompt: String? = nil, timeout: TimeInterval = 20
  ) -> KeyboardCleaner {
    KeyboardCleaner(model: model, words: { words }, customPrompt: { customPrompt }, timeout: { _ in timeout })
  }

  static let said = "so I think we should meet on Tuesday no wait Wednesday at three"

  static func main() async {
    await Harness.test("the model gets the prompt and examples made for it, with the word list and the language, and is warmed with it") {
      let model = FakeModel(), cleaner = cleaner(model, words: ["Gizmo"])
      model.reply = { _ in "I think we should meet on Wednesday at three." }
      cleaner.warm(language: "de")
      let (text, notes) = await cleaner.clean(said, language: "de")
      expectEqual(text, "I think we should meet on Wednesday at three.")
      expectEqual(notes, [])
      let whole = CleanupPrompt.plain(said, system: KeyboardPrompt.system, language: "de", words: ["Gizmo"])
      expect(whole.system.contains("Gizmo") && whole.system.contains("German"))
      expectEqual(model.asked.map(\.system), [whole.system])
      expectEqual(model.asked.map(\.part), whole.parts)
      expectEqual(model.warmed, [whole.system])
      expectEqual(model.examples, [KeyboardPrompt.examples, KeyboardPrompt.examples])
    }
    await Harness.test("no example of the prompt is in the self-correction set") {
      let set = try String(contentsOfFile: "../docs/research/self-corrections.tsv", encoding: .utf8).lowercased()
      expect(set.contains("report-actually"))
      for example in KeyboardPrompt.examples {
        expect(!set.contains(example.said.lowercased()) && !set.contains(example.cleaned.lowercased()), example.said)
      }
    }
    await Harness.test("words the model left out are put back when nothing was said for them") {
      for (raw, reply, wanted) in [
        ("The film was actually great. Go and see it.", "The film was great. Go and see it.", "The film was actually great. Go and see it."),
        ("Actually, the soup is good.", "The soup is good.", "Actually, the soup is good."),
        ("Das Haus ist eigentlich schön.", "Das Haus ist schön.", "Das Haus ist eigentlich schön."),
        ("I had rice instead of bread today.", "I had rice today.", "I had rice instead of bread today."),
        ("Stop at the bank at two, then the shop at three.", "Stop at the shop at 3.", "Stop at the bank at two, then the shop at 3."),
        ("No, we can't leave today. We can leave soon.", "We can leave soon.", "No, we can't leave today. We can leave soon."),
        (
          "We eat at three. Okay so, um, someone, uh, has to bring a second table. First of all, the music must be quiet.",
          "We eat at 3. The music must be quiet.",
          "We eat at 3. Okay so someone has to bring a second table. First of all, the music must be quiet."
        ),
        ("Sorry, um, can you call me?", "Can you call me?", "Sorry, can you call me?"),
        ("Sorry I was late. The bus broke down.", "The bus broke down.", "Sorry I was late. The bus broke down."),
        ("No, the big one is fine. I don't want the small box.", "No, the big one is fine.", "No, the big one is fine. I don't want the small box."),
      ] {
        let model = FakeModel()
        model.reply = { _ in reply }
        expectEqual(await cleaner(model).clean(raw, language: "en").text, wanted)
      }
    }
    await Harness.test("what the speaker took back, fillers and stutters stay out") {
      for (raw, reply) in [
        ("Get me from the pier at 2 PM. Actually, let's do the tower at 3 PM.", "Get me from the tower at 3 PM."),
        ("Get me from the pier at 2 PM. Let's do the tower at 3 PM.", "Get me from the tower at 3 PM."),
        ("The call is at 10 AM. Actually, 11 AM.", "The call is at 11 AM."),
        ("We eat at the pier tonight. Let's do the tower instead.", "We eat at the tower tonight."),
        ("The shop opens at ten, at ten fifteen.", "The shop opens at 10:15."),
        ("We eat at the pier tonight. Let's do Rosa's.", "We eat at Rosa's tonight."),
        ("Der Termin ist am Montag um acht. Nein, lieber Dienstag.", "Der Termin ist am Dienstag um acht."),
        ("I'll take the bus on Friday. I'll take the train on Sunday.", "I'll take the train on Sunday."),
        ("Let's eat at the pier. Scratch that. Let's eat at home.", "Let's eat at home."),
        ("We go to the lake on Monday. No wait, come to my house.", "Come to my house."),
        ("Buy bread and milk. Ignore that last bit.", "Buy bread and milk."),
        ("Let's do Monday then. Let's do Tuesday then.", "Let's do Tuesday then."),
        ("Sorry, meet me at the bank. Meet me at the shop.", "Meet me at the shop."),
        ("um so it was it was actually actually good you know", "It was actually good."),
        ("See you at the lake tomorrow, see you at the lake.", "See you at the lake tomorrow."),
        ("Buy bread and milk. Never mind the last part.", "Buy bread and milk."),
        ("milk new line bread new line actually eggs", "Milk\nbread\neggs"),
      ] {
        let model = FakeModel()
        model.reply = { _ in reply }
        expectEqual(await cleaner(model).clean(raw, language: "en").text, reply)
      }
    }
    await Harness.test("the person's own prompt is used, and may change the words") {
      let model = FakeModel()
      model.reply = { _ in "Besprechung." }
      let text = await cleaner(model, customPrompt: "Summarize in German.").clean(said, language: "en").text
      expectEqual(text, "Besprechung.")
      let whole = CleanupPrompt.remote(said, model: nil, language: "en", words: [], customPrompt: "Summarize in German.")
      expectEqual(model.asked.map(\.system), [whole.system])
      expectEqual(model.asked.map(\.part), whole.parts)
      expectEqual(model.examples, [[]])
    }
    await Harness.test("a long take goes in parts that fit the model, and none of it is lost") {
      let model = FakeModel()
      let long = (1...150).map { "This is sentence number \($0) of a long dictation." }.joined(separator: " ")
      let (text, notes) = await cleaner(model).clean(long, language: "en")
      expectEqual(text, long)
      expectEqual(notes, [])
      expectEqual(model.asked.count, 10)  // 1,500 words, at most 150 in each
      let examples = CleanupPrompt.estimatedTokens(KeyboardPrompt.examples.map { CleanupPrompt.wrapped($0.said) + $0.cleaned }.joined())
      for (system, part) in model.asked {
        expect(
          CleanupPrompt.estimatedTokens(system) + examples + 2 * CleanupPrompt.estimatedTokens(part.raw) <= CleanupPrompt.contextSize)
      }
    }
    await Harness.test("tags around the reply do not land in the text") {
      let model = FakeModel()
      for reply in ["<transcript>\n\(said)\n</transcript>", "<transcript> \(said)", "\(said)\n</transcript>\n"] {
        model.reply = { _ in reply }
        expectEqual(await cleaner(model).clean(said, language: "en").text, said)
      }
      model.reply = { _ in "<transcript></transcript>" }
      expectEqual(await cleaner(model).clean(said, language: "en").notes, [.cleanupFailed])
    }
    await Harness.test("whatever goes wrong gives no text and says why") {
      struct Refused: Error {}
      @MainActor func notes(_ reply: @escaping (String) async throws -> String) async -> [DictationNote] {
        let model = FakeModel()
        model.reply = reply
        let (text, notes) = await cleaner(model).clean(said, language: "en")
        expectEqual(text, nil)
        return notes
      }
      expectEqual(await notes { _ in throw Refused() }, [.cleanupFailed])
      expectEqual(await notes { _ in "" }, [.cleanupFailed])
      expectEqual(await notes { "\($0) \($0) \($0)" }, [.cleanupFailed])
      expectEqual(await notes { _ in "Sorry, I can't help with that." }, [.cleanupFailed])
    }
    await Harness.test("a model that hangs is not waited for") {
      let model = FakeModel()
      model.reply = { try await Task.sleep(nanoseconds: 60_000_000_000); return $0 }
      let (text, notes) = await cleaner(model, timeout: 0.05).clean(said, language: "en")
      expectEqual(text, nil)
      expectEqual(notes, [.cleanupTimedOut])
    }
    await Harness.test("without a model, or for a language it does not know, it is not asked") {
      let (text, notes) = await cleaner(nil).clean(said, language: "en")
      expectEqual(text, nil)
      expectEqual(notes, [.noAppleIntelligence])
      let model = FakeModel(), cleaner = cleaner(model)
      model.problem = .languageNotCleanedUp
      cleaner.warm(language: "bg")
      expectEqual(await cleaner.clean(said, language: "bg").notes, [.languageNotCleanedUp])
      expect(model.warmed.isEmpty && model.asked.isEmpty)
    }
    await textEdit()
    Harness.finish("KeyboardCleanupTests")
  }

  // MARK: - Text Edit 0.8B in the keyboard

  final class FakeTextEdit: TextEditModel {
    var isUsable = true
    var isReady = true
    var asked: [(prompt: String, raw: String, maxTokens: Int)] = []
    var reply: (String) async throws -> String = { $0 }
    var log: [String] = []
    func reply(to prompt: String, raw: String, maxTokens: Int) async throws -> String {
      asked.append((prompt, raw, maxTokens))
      return try await reply(raw)
    }
    func memoryWarning() { log.append("warning") }
    func disappear() { log.append("disappear") }
  }

  static func textEdit(
    _ model: FakeTextEdit, _ apple: FakeModel, words: [String] = [], customPrompt: String? = nil, timeout: TimeInterval = 20,
    readyWait: TimeInterval = 20
  ) -> TextEditCleaner {
    TextEditCleaner(
      model: model, other: cleaner(apple), words: { words }, customPrompt: { customPrompt }, timeout: { _ in timeout },
      readyWait: { readyWait })
  }

  static func textEdit() async {
    await Harness.test("Text Edit gets the prompt it has in the app, and Apple's model is not asked or warmed") {
      let model = FakeTextEdit(), apple = FakeModel(), cleaner = textEdit(model, apple, words: ["Gizmo"])
      model.reply = { _ in "I think we should meet on Wednesday at three." }
      cleaner.warm(language: "de")
      let (text, notes) = await cleaner.clean(said, language: "de")
      expectEqual(text, "I think we should meet on Wednesday at three.")
      expectEqual(notes, [])
      let whole = CleanupPrompt.onDevice(said, language: "de", words: ["Gizmo"], customPrompt: nil)
      expectEqual(model.asked.map(\.prompt), [whole.rendered(whole.parts[0])])
      expectEqual(model.asked.map(\.raw), [said])
      expect(apple.warmed.isEmpty && apple.asked.isEmpty)
    }
    await Harness.test("where Text Edit is not downloaded, or not usable, Apple's model does it") {
      let model = FakeTextEdit(), apple = FakeModel(), cleaner = textEdit(model, apple)
      model.isUsable = false
      cleaner.warm(language: "en")
      expectEqual(await cleaner.clean(said, language: "en").text, said)
      expectEqual(apple.warmed.count, 1)
      expectEqual(apple.asked.count, 1)
      expect(model.asked.isEmpty)
    }
    await Harness.test("while Ribbon 1 loads, a take waits for Text Edit, and after that wait Apple's model does it") {
      let model = FakeTextEdit(), apple = FakeModel()
      model.isReady = false
      let waiting = Task { await textEdit(model, apple).clean(said, language: "en") }
      try? await Task.sleep(nanoseconds: 100_000_000)
      expect(model.asked.isEmpty)
      model.isReady = true
      _ = await waiting.value
      expectEqual(model.asked.count, 1)
      expect(apple.asked.isEmpty)

      model.isReady = false
      let late = textEdit(model, apple, readyWait: 0.05)
      late.warm(language: "en")
      expectEqual(await late.clean(said, language: "en").text, said)
      expectEqual(apple.warmed.count, 1)
      expectEqual(apple.asked.count, 1)
      expectEqual(model.asked.count, 1)
    }
    await Harness.test("too little free memory: Text Edit is not loaded, and the raw text stays") {
      let model = FakeTextEdit(), apple = FakeModel()
      model.reply = { _ in throw TextEditProblem.noMemory }
      let (text, notes) = await textEdit(model, apple).clean(said, language: "en")
      expectEqual(text, nil)
      expectEqual(notes, [.noMemoryForCleanup])
      expect(apple.asked.isEmpty)
    }
    await Harness.test("a take too long for the context stays raw") {
      let model = FakeTextEdit()
      model.reply = { _ in throw TextEditProblem.tooLong }
      expectEqual(await textEdit(model, FakeModel()).clean(said, language: "en").notes, [.tooLongForKeyboard])
      let parts = FakeTextEdit(), long = (1...150).map { "This is sentence number \($0) of a long dictation." }.joined(separator: " ")
      expectEqual(await textEdit(parts, FakeModel()).clean(long, language: "en").notes, [.tooLongForKeyboard])
      expect(parts.asked.isEmpty)
    }
    await Harness.test("whatever goes wrong with Text Edit gives no text and says why") {
      struct Refused: Error {}
      @MainActor func notes(_ timeout: TimeInterval = 20, _ reply: @escaping (String) async throws -> String) async -> [DictationNote] {
        let model = FakeTextEdit()
        model.reply = reply
        let (text, notes) = await textEdit(model, FakeModel(), timeout: timeout).clean(said, language: "en")
        expectEqual(text, nil)
        return notes
      }
      expectEqual(await notes { _ in throw Refused() }, [.cleanupFailed])
      expectEqual(await notes { _ in "" }, [.cleanupFailed])
      expectEqual(await notes { "\($0) \($0) \($0)" }, [.cleanupFailed])
      expectEqual(await notes(0.05) { try await Task.sleep(nanoseconds: 60_000_000_000); return $0 }, [.cleanupTimedOut])
    }
    await Harness.test("the person's own prompt goes to Text Edit too") {
      let model = FakeTextEdit()
      model.reply = { _ in "Besprechung." }
      let text = await textEdit(model, FakeModel(), customPrompt: "Summarize in German.").clean(said, language: "en").text
      expectEqual(text, "Besprechung.")
      expect(model.asked[0].prompt.contains("Summarize in German."))
    }
    await Harness.test("Text Edit hears of memory warnings and of the keyboard closing") {
      let model = FakeTextEdit(), cleaner = textEdit(model, FakeModel())
      cleaner.memoryWarning()
      cleaner.disappear()
      expectEqual(model.log, ["warning", "disappear"])
    }
  }
}
