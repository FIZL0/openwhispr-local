import Foundation

// Cases marked Hex and Handy come from their own tests (MIT; see NOTICE): HexCore/Tests/HexCoreTests/WordRe*Tests.swift
// and src-tauri/src/audio_toolkit/text.rs. Those marked ThumbFree come from CustomWordsTrapTests.swift (Apache-2.0).

private func pass(_ text: String, _ language: String = "en", words: [String] = []) -> String {
  TextPass(language: language, words: words).apply(text)
}

private func fix(_ text: String, _ words: [String], exactOnly: Bool = false) -> String {
  CustomWords(words, exactOnly: exactOnly).apply(text)
}

private struct Heard: LocalTranscriber {
  let text: String
  func transcribe(_ audio: DictationAudio, language: String) async throws -> String { text }
}

/// A Text Edit model that keeps the prompts it got, and answers "Cleaned." or fails.
private final class Cleaner: LocalCleaner, @unchecked Sendable {
  struct Failed: Error {}
  let fails: Bool
  var prompts: [String] = []
  init(fails: Bool = false) { self.fails = fails }
  func downloaded() async -> Set<CleanupModel> { [.textEdit2B] }
  func load(_ model: CleanupModel) async throws {}
  func complete(_ prompt: String, maxTokens: Int) async throws -> String {
    prompts.append(prompt)
    if fails { throw Failed() }
    return "Cleaned."
  }
  func unload() async {}
}

@main
struct TextPassTests {
  static func main() async {
    await hexAppliers()
    await spokenPunctuation()
    await fillersAndStutters()
    await customWords()
    await wholePass()
    await pipeline()
    Harness.finish("TextPassTests")
  }

  static func hexAppliers() async {
    await Harness.test("replacements (Hex)") {
      func map(_ text: String, _ match: String, _ replacement: String) -> String {
        WordRemappingApplier.apply(text, remappings: [WordRemapping(match: match, replacement: replacement)])
      }
      expectEqual(map("Hello comma world", "COMMA", ","), "Hello , world")
      expectEqual(map("Hello new line world", "new line", "\\n"), "Hello \n world")
      expectEqual(map("Hello tab world", "tab", "\\t"), "Hello \t world")
      expectEqual(map("Hello backslash world", "backslash", "\\\\"), "Hello \\ world")
      expectEqual(map("Hello code world", "code", "\\\\n"), "Hello \\n world")
      expectEqual(map("It costs price today", "price", "$1"), "It costs $1 today")
      expectEqual(map("renewable energy", "new", "\\n"), "renewable energy")
      let off = WordRemapping(isEnabled: false, match: "comma", replacement: ",")
      expectEqual(WordRemappingApplier.apply("Hello comma world", remappings: [off]), "Hello comma world")
    }

    await Harness.test("removals (Hex)") {
      func remove(_ text: String, _ patterns: String...) -> String {
        WordRemovalApplier.apply(text, removals: patterns.map { WordRemoval(pattern: $0) })
      }
      expectEqual(remove("Umm uhhh er hmm", "uh+", "um+", "er+", "hm+"), "")
      expectEqual(remove("Well, um, that's uh fine", "uh+", "um+"), "Well, that's fine")
      expectEqual(remove("thumb", "um+"), "thumb")
      expectEqual(remove("um, hello", "um+"), "hello")
      expectEqual(remove("a [broken pattern", "["), "a [broken pattern")
      // Unlike Hex's, the tidying leaves marks that belong to a word.
      expectEqual(remove("um .NET is built on .NET... ok", "um+"), ".NET is built on .NET... ok")
    }

    await Harness.test("the pass uses both lists") {
      let pass = TextPass(
        language: "en", removals: [WordRemoval(pattern: "basically")],
        remappings: [WordRemapping(match: "my email", replacement: "me@example.com")])
      expectEqual(pass.apply("so basically write to my email"), "so write to me@example.com")
    }
  }

  static func spokenPunctuation() async {
    await Harness.test("spoken marks and line breaks") {
      expectEqual(pass("hello comma how are you question mark"), "hello, how are you?")
      expectEqual(pass("stop exclamation point he left full stop then it rained"), "stop! He left. Then it rained")
      expectEqual(pass("first point new line second point"), "first point\nSecond point")
      expectEqual(pass("hi Sam new paragraph thanks for the note"), "hi Sam\n\nThanks for the note")
      expectEqual(pass("really question mark new line yes"), "really?\nYes")
      expectEqual(pass("one new line new line two"), "one\n\nTwo")
    }
    await Harness.test("marks speech to text heard as well") {
      expectEqual(pass("How are you, question mark."), "How are you?")
      expectEqual(pass("Dear Sam, new line. Thanks."), "Dear Sam,\nThanks.")
      expectEqual(pass("First point. New line. Second point."), "First point.\nSecond point.")
      expectEqual(pass("Hello, comma, world"), "Hello, world")
      expectEqual(pass("Is it? Question mark."), "Is it?")
    }
    await Harness.test("a line break may stand alone or last") {
      expectEqual(pass("new line"), "\n")
      expectEqual(pass("New paragraph."), "\n\n")
      expectEqual(pass("that is all new line"), "that is all\n")
    }
    await Harness.test("names of marks meant as words stay") {
      for text in [
        "add a new line here", "the Oxford comma", "a comma separated list", "we launch a brand new line of shoes",
        "comma separated values", "put your question mark there", "it came to a full stop", "newline characters",
        "the trial period ended", "remove this comma", "Nike's new line launches Friday", "colon cancer", "a 100 yard dash", "renew lines", "command",
      ] { expectEqual(pass(text), text) }
    }
    await Harness.test("English only, and auto-detect") {
      expectEqual(pass("hallo comma wereld", "nl"), "hallo comma wereld")
      expectEqual(pass("hello comma world", "auto"), "hello, world")
      expectEqual(pass("hello comma world", "en-GB"), "hello, world")
    }
  }

  static func fillersAndStutters() async {
    await Harness.test("fillers (Handy)") {
      expectEqual(pass("So uhm I was thinking uh about this"), "So I was thinking about this")
      expectEqual(pass("UHM this is UH a test"), "This is a test")
      expectEqual(pass("Well, uhm, I think, uh. that's right"), "Well, I think, that's right")
      expectEqual(pass("  Uhm, so I was, uh, thinking about this  "), "So I was, thinking about this")
      expectEqual(pass("Um, so I think we should ship it."), "So I think we should ship it.")
      expectEqual(pass("That works. Um, let me check."), "That works. Let me check.")
      expectEqual(pass("He said, Um, not today."), "He said, not today.")
      expectEqual(pass("This is a completely normal sentence."), "This is a completely normal sentence.")
      expectEqual(pass("the screw is 5 mm long"), "the screw is 5 mm long")
    }
    await Harness.test("words elsewhere need their language (Handy)") {
      expectEqual(pass("um I think um this is good"), "I think this is good")
      expectEqual(pass("um gato bonito", "pt-BR"), "um gato bonito")
      expectEqual(pass("ha sido un buen día", "es"), "ha sido un buen día")
      expectEqual(pass("um I think uhm this works", "auto"), "um I think this works")
      expectEqual(pass("uhh bueno hmm creo que um ha llegado", "auto"), "bueno creo que um ha llegado")
      expectEqual(pass("хм я думаю ммм это работает", "auto"), "я думаю это работает")
      expectEqual(pass("äh ich glaube ähm das passt", "auto"), "äh ich glaube ähm das passt")
      expectEqual(pass("äh ich glaube ähm das passt", "de"), "ich glaube das passt")
      expectEqual(pass("euh je pense que ça marche", "fr"), "je pense que ça marche")
    }
    await Harness.test("what is around a filler stays right") {
      expectEqual(pass("Let's go, um."), "Let's go.")
      expectEqual(pass("I went home um. Then I slept."), "I went home. Then I slept.")
      expectEqual(pass("Is it ready, um?"), "Is it ready?")
      expectEqual(pass("uh-huh and uh-oh"), "uh-huh and uh-oh")
      expectEqual(pass("a battery of 5 Ah"), "a battery of 5 Ah")
      expectEqual(pass("we need 5 uh maybe 6"), "we need 5 maybe 6")
      expectEqual(pass("Bonjour ! euh ça va ?", "fr"), "Bonjour ! ça va ?")
    }
    await Harness.test("stutters (Handy)") {
      expectEqual(pass("w wh wh wh wh wh wh wh wh wh why"), "w wh why")
      expectEqual(pass("I I I I think so so so so"), "I think so")
      expectEqual(pass("Check data doc doc doc doc documentation."), "Check data doc documentation.")
      expectEqual(pass("No NO no NO no"), "No")
      expectEqual(pass("no no is fine"), "no no is fine")
      expectEqual(pass("so so so so."), "so.")
      expectEqual(pass("call nine nine nine"), "call nine nine nine")
    }
  }

  static func customWords() async {
    await Harness.test("custom words (Handy)") {
      expectEqual(fix("il cui nome è Charge B, che permette", ["ChargeBee"]), "il cui nome è ChargeBee, che permette")
      expectEqual(fix("use Chat G P T for this", ["ChatGPT"]), "use ChatGPT for this")
      expectEqual(fix("Open AI GPT model", ["OpenAI", "GPT"]), "OpenAI GPT model")
      expectEqual(fix("using Mac Book Pro", ["MacBook Pro"]), "using MacBook Pro")
      expectEqual(fix("use GPT4 for this", ["GPT-4"]), "use GPT-4 for this")
      expectEqual(fix("send it to RD for review", ["R&D"]), "send it to R&D for review")
      expectEqual(fix("send it to R and D for review", ["R&D"]), "send it to R&D for review")
      expectEqual(fix("send it to R&D for review", ["R&D"]), "send it to R&D for review")
      expectEqual(fix("你好。", ["你号"]), "你好。")
      expectEqual(fix("hello world", []), "hello world")
    }
    await Harness.test("near misses (ThumbFree)") {
      expectEqual(fix("deploy kubernetis now", ["Kubernetes"]), "deploy Kubernetes now")
      expectEqual(fix("code in kotlen", ["Kotlin"]), "code in Kotlin")
      expectEqual(fix("ask ameena", ["Amina"]), "ask Amina")
      expectEqual(fix("run gradel", ["Gradle"]), "run Gradle")
      expectEqual(fix("「zendsk。」", ["Zendesk"]), "「Zendesk。」")
      expectEqual(fix("two gpus and chat gpts", ["GPU", "ChatGPT"]), "two GPUs and ChatGPTs")
      expectEqual(fix("kubernetis's api, github’s actions", ["Kubernetes", "GitHub"]), "Kubernetes's api, GitHub’s actions")
    }
    await Harness.test("ordinary words are left alone") {
      let traps: [(String, String)] = [
        ("save seven sieve serve", "SEV"), ("let's chat later", "CTA"), ("it rained all day", "R&D"),
        ("add a div here", "diff"), ("it got dark early", "Derek"), ("an installation guide", "Instagram"),
        ("pick a timeframe", "ThumbFree"), ("two hawks", "Haiku"), ("can I phone you later", "iPhone"),
        ("one plus two", "OnePlus"), ("I went to get her", "Together"), ("chat, gpt", "ChatGPT"),
        ("chat\ngpt", "ChatGPT"), ("is it github.com?", "GitHub"), ("the cloud got a good grade", "Claude"),
        ("the cloud got a good grade", "Gradle"), ("give it to us", "US"), ("fix it", "IT"), ("a safety net", ".NET"),
        ("plan c", "C#"), ("my iphone 14", "iPhone 15"), ("open kafka.io", "Kafka"),
      ]
      for (text, word) in traps { expectEqual(fix(text, [word]), text) }
      expectEqual(fix("open a Zendesk ticket for 7 zendesk", ["Zendesk"]), "open a Zendesk ticket for 7 Zendesk")
    }
    await Harness.test("the spelling and the shape of the words") {
      expectEqual(fix("GITHUB is down. Iphone too", ["GitHub", "iPhone"]), "GitHub is down. iPhone too")
      expectEqual(fix("Kubectl or KUBECTL or kubectl", ["kubectl"]), "Kubectl or KUBECTL or kubectl")
      expectEqual(fix("Kubektl works", ["kubectl"]), "Kubectl works")
      expectEqual(fix("(github) rocks, «github»!", ["GitHub"]), "(GitHub) rocks, «GitHub»!")
      expectEqual(fix("built on (.net)", [".NET"]), "built on (.NET)")
      expectEqual(fix("tag it hashtagz, tag it #hashtagz.", ["#hashtagz"]), "tag it #hashtagz, tag it #hashtagz.")
      expectEqual(fix("line one\ngithub  two ", ["GitHub"]), "line one\nGitHub  two ")
      expectEqual(fix("my re\u{301}sume\u{301}", ["R\u{E9}sum\u{E9}"]), "my R\u{E9}sum\u{E9}")
    }
    await Harness.test("other languages match exactly only") {
      expectEqual(pass("grazie mille github", "it", words: ["Grazia", "GitHub"]), "grazie mille GitHub")
    }
    await Harness.test("distance and sound") {
      func edits(_ a: String, _ b: String) -> Int { CustomWords.levenshtein(Array(a.utf8), Array(b.utf8)) }
      expectEqual([edits("kitten", "sitting"), edits("", "abc"), edits("abc", ""), edits("same", "same")], [3, 3, 3, 0])
      func sound(_ word: String) -> String? { CustomWords.soundex(Array(word.utf8)) }
      expectEqual(sound("robert"), "r163")
      expectEqual(sound("rupert"), "r163")
      expectEqual(sound("ashcraft"), "a261")
      expectEqual(sound("tymczak"), "t522")
      expectEqual(sound("honeyman"), "h555")
      expectEqual(sound("ned"), nil)
    }
    await Harness.test("a long dictation and a long list stay quick") {
      let letters = Array("abcdefghij")
      let words = (0..<500).map { "Nam\(letters[$0 % 10])b\(letters[$0 / 10 % 10])l\(letters[$0 / 100])son" }
      let text = Array(repeating: "the namibson ticket went to grafanna yesterday evening", count: 125).joined(separator: " ")
      let start = Date()
      _ = fix(text, words)
      expect(Date().timeIntervalSince(start) < 20, "1,000 words against 500 entries, unoptimised, in 20 s")
      print("  1,000 words, 500 entries: \(Int(Date().timeIntervalSince(start) * 1000)) ms (debug build)")
    }
  }

  static func wholePass() async {
    await Harness.test("all rules together, in order") {
      expectEqual(
        pass(
          "Um, so I I I pushed it to git hub comma and uh chat gpt liked it full stop new line iphone next",
          words: ["GitHub", "ChatGPT", "iPhone"]),
        "So I pushed it to GitHub, and ChatGPT liked it.\niPhone next")
    }
    await Harness.test("nothing is lost") {
      expectEqual(pass("Hmm."), "Hmm.")
      expectEqual(pass(""), "")
      expectEqual(pass("..."), "...")
      expectEqual(pass("send it to HM", words: ["H&M"]), "send it to H&M")
    }
    await Harness.test("spaces close up, line breaks stay") {
      expectEqual(pass("  Hello    world \n\n next   line "), "Hello world\n\n next line")
    }
  }

  static func pipeline() async {
    let audio = DictationAudio(samples: [Float](repeating: 0, count: 16_000))
    let heard = "uh I pushed it to git hub"
    let done = "I pushed it to GitHub"

    await Harness.test("Raw inserts the text after the pass, and keeps what was heard") {
      let out = try await DictationPipeline(transcriber: Heard(text: heard), cleaner: Cleaner())
        .run(audio, options: DictationOptions(mode: .raw, words: ["GitHub"]))
      expectEqual(out, DictationOutcome(text: done, raw: heard, notes: []))
    }
    await Harness.test("Polished cleans up the text after the pass, and its prompt keeps the word list") {
      let cleaner = Cleaner()
      let out = try await DictationPipeline(transcriber: Heard(text: heard), cleaner: cleaner, memoryBytes: 8 << 30)
        .run(audio, options: DictationOptions(mode: .polished, words: ["GitHub"]))
      expectEqual(out, DictationOutcome(text: "Cleaned.", raw: heard, notes: []))
      expect(cleaner.prompts.first?.contains("<transcript>\n\(done)\n</transcript>") == true, "the text after the pass")
      expect(cleaner.prompts.first?.contains("appear in the text): GitHub") == true, "upstream's word list hint")
    }
    await Harness.test("a failed cleanup inserts the text after the pass") {
      let out = try await DictationPipeline(
        transcriber: Heard(text: heard), cleaner: Cleaner(fails: true), memoryBytes: 8 << 30
      ).run(audio, options: DictationOptions(mode: .polished, words: ["GitHub"]))
      expectEqual(out, DictationOutcome(text: done, raw: heard, notes: [.cleanupFailed]))
    }
    await Harness.test("the cleanup model gets spoken marks as words; a failed cleanup reads them itself") {
      let said = "uh thanks new line see you"
      let options = DictationOptions(mode: .polished)
      let cleaner = Cleaner()
      _ = try await DictationPipeline(transcriber: Heard(text: said), cleaner: cleaner, memoryBytes: 8 << 30)
        .run(audio, options: options)
      expect(cleaner.prompts.first?.contains("\nthanks new line see you\n") == true, "the words new line")
      let out = try await DictationPipeline(
        transcriber: Heard(text: said), cleaner: Cleaner(fails: true), memoryBytes: 8 << 30
      ).run(audio, options: options)
      expectEqual(out.text, "thanks\nSee you")
    }
    await Harness.test("a spoken line break alone needs no cleanup") {
      let cleaner = Cleaner()
      let out = try await DictationPipeline(transcriber: Heard(text: "New line."), cleaner: cleaner)
        .run(audio, options: DictationOptions(mode: .polished))
      expectEqual(out.text, "\n")
      expect(cleaner.prompts.isEmpty, "no cleanup")
    }
  }
}
