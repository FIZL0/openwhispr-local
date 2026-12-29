import Foundation
// sources: Sources/Keyboard/DictationRemote.swift Sources/Keyboard/KeyboardDictation.swift Sources/Keyboard/KeyboardTake.swift
// sources: Sources/Keyboard/KeyboardCleanup.swift

@main
@MainActor
struct KeyboardCleanupTests {
  final class FakeModel: KeyboardCleanupModel {
    var problem: DictationNote?
    var warmed: [String] = []
    var asked: [(system: String, part: CleanupPrompt.Part)] = []
    var reply: (String) async throws -> String = { $0 }
    func problem(language: String) -> DictationNote? { problem }
    func warm(system: String) { warmed.append(system) }
    func reply(to part: CleanupPrompt.Part, system: String) async throws -> String {
      asked.append((system, part))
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
    await Harness.test("the model gets the app's full prompt, with the word list and the language, and is warmed with it") {
      let model = FakeModel(), cleaner = cleaner(model, words: ["Gizmo"])
      model.reply = { _ in "I think we should meet on Wednesday at three." }
      cleaner.warm(language: "de")
      let (text, notes) = await cleaner.clean(said, language: "de")
      expectEqual(text, "I think we should meet on Wednesday at three.")
      expectEqual(notes, [])
      let whole = CleanupPrompt.remote(said, model: nil, language: "de", words: ["Gizmo"], customPrompt: nil)
      expect(whole.system.contains("Gizmo") && whole.system.contains("German"))
      expectEqual(model.asked.map(\.system), [whole.system])
      expectEqual(model.asked.map(\.part), whole.parts)
      expectEqual(model.warmed, [whole.system])
    }
    await Harness.test("the person's own prompt is used, and may change the words") {
      let model = FakeModel()
      model.reply = { _ in "Besprechung." }
      let text = await cleaner(model, customPrompt: "Summarize in German.").clean(said, language: "en").text
      expectEqual(text, "Besprechung.")
      expect(model.asked[0].system.hasPrefix("Summarize in German."))
    }
    await Harness.test("a long take goes in parts that fit the model, and none of it is lost") {
      let model = FakeModel()
      let long = (1...150).map { "This is sentence number \($0) of a long dictation." }.joined(separator: " ")
      let (text, notes) = await cleaner(model).clean(long, language: "en")
      expectEqual(text, long)
      expectEqual(notes, [])
      expectEqual(model.asked.count, 10)  // 1,500 words, at most 150 in each
      for (system, part) in model.asked {
        expect(
          CleanupPrompt.estimatedTokens(system) + 2 * CleanupPrompt.estimatedTokens(part.raw) <= CleanupPrompt.contextSize)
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
    Harness.finish("KeyboardCleanupTests")
  }
}
