import Foundation
// sources: Sources/FullKeyboard/KeysLanguages.swift

@main
struct KeysLanguagesTests {
  static func make(_ dictation: String, _ choices: [String] = [], iPhone: [String] = ["en-US"], last: String? = nil)
    -> KeysLanguages
  { KeysLanguages(dictation: dictation, choices: choices, iPhone: iPhone, last: last) }

  static func main() async {
    await Harness.test("the keys follow the dictation language") {
      let keys = make("de", ["de", "en-GB"], last: "fr")
      expectEqual(keys.current, "de")
      expect(keys.followsDictation)
      expectEqual(keys.codes, ["en", "de"])
      expectEqual(make("no").current, "nb")
      expectEqual(make("en-GB").current, "en")
    }
    await Harness.test("with Auto-detect they keep the last language, else the iPhone's first one") {
      expectEqual(make("auto", ["en-US", "fr"], last: "fr").current, "fr")
      expect(!make("auto", ["en-US", "fr"], last: "fr").followsDictation)
      expectEqual(make("auto", ["en-US"], last: "fr").current, "en")
      expectEqual(make("auto", iPhone: ["sv-SE", "de-CH", "en-US"]).current, "de")
      expectEqual(make("auto", iPhone: ["ja-JP"]).codes, ["en"])
    }
    await Harness.test("a dictation language without words leaves the keys as they are") {
      let keys = make("sv", ["sv", "pl"], last: "pl")
      expectEqual(keys.current, "pl")
      expect(!keys.followsDictation)
    }
    await Harness.test("a slide goes round all of them, though a picked language moves to the front of the choices") {
      var choices = ["en-US", "de", "fr"], seen: [String] = []
      for _ in 0..<3 {
        let next = make(choices[0], choices).switched(by: 1)
        let code = KeysLanguages.dictation(for: next, choices: choices)
        choices = [code] + choices.filter { $0 != code }
        seen.append(code)
      }
      expectEqual(seen, ["de", "fr", "en-US"])
      expectEqual(make("en-US", ["en-US", "de", "fr"]).switched(by: -1), "fr")
      expect(!make("en-US", ["en-US", "en-GB"]).switches)
    }
    await Harness.test("each language of the keys is a dictation language") {
      for code in KeysLanguages.withWords {
        let dictation = KeysLanguages.dictation(for: code, choices: [])
        expect(DictationLanguage.find(dictation) != nil)
        expectEqual(KeysLanguages.code(for: dictation), code)
      }
      expectEqual(KeysLanguages.dictation(for: "en", choices: ["de", "en-GB"]), "en-GB")
      expectEqual(KeysLanguages.code(for: "nn_NO"), "nb")
      expectEqual(KeysLanguages.code(for: "auto"), nil)
    }
    Harness.finish("KeysLanguagesTests")
  }
}
