import Foundation
// sources: Sources/Keyboard/KeyboardLanguages.swift

@main
struct KeyboardLanguagesTests {
  /// New settings of its own, and the languages an iPhone set to `preferred` offers.
  static func make(_ preferred: [String] = ["en-US", "de-CH"]) -> (KeyboardLanguages, AppSettings, UserDefaults) {
    let defaults = UserDefaults(suiteName: "owl-languages-\(UUID().uuidString)")!
    let settings = AppSettings(defaults: defaults)
    return (KeyboardLanguages(settings: settings, defaults: defaults, preferred: preferred), settings, defaults)
  }

  static func main() async {
    await Harness.test("at first it detects the language, and offers the iPhone's own") {
      let (languages, _, _) = make(["en-US", "de-CH", "xx", "en-AU"])
      expectEqual(languages.current, nil)
      expectEqual(languages.choices, ["en-US", "de"])
      expect(languages.more.contains("fr"))
      expect(!languages.more.contains("de"))
      expect(!languages.more.contains("auto"))
    }
    await Harness.test("a picked language comes first and stays at hand, five at most") {
      var (languages, settings, defaults) = make()
      for code in ["fr", "it", "nl", "pl", "fr"] { languages.pick(code) }
      expectEqual(settings.language, "fr")
      expectEqual(languages.choices, ["fr", "pl", "nl", "it", "en-US"])
      languages.pick(nil)
      expectEqual(settings.language, "auto")
      expectEqual(languages.current, nil)
      expectEqual(languages.choices, ["fr", "pl", "nl", "it", "en-US"])
      let next = KeyboardLanguages(settings: settings, defaults: defaults, preferred: [])
      expectEqual(next.choices, ["fr", "pl", "nl", "it"])
    }
    await Harness.test("a removed language goes under More languages until it is picked again") {
      var (languages, settings, _) = make()
      languages.pick("de")
      languages.remove("de")
      expectEqual(settings.language, "auto")
      expectEqual(languages.choices, ["en-US"])
      expect(languages.more.contains("de"))
      languages.pick("de")
      expectEqual(languages.choices, ["de", "en-US"])
    }
    await Harness.test("a language Ribbon 1 does not know needs a transcription server, unless it is the one set") {
      var (languages, settings, _) = make(["ja"])
      expectEqual(languages.choices, [])
      expect(!languages.more.contains("ja"))
      settings.language = "ja"
      languages.reload()
      expectEqual(languages.choices, ["ja"])
      settings.language = "auto"
      settings.remoteTranscriptionURL = "http://desktop:8000"
      languages.reload()
      expectEqual(languages.choices, ["ja"])
      expect(languages.more.contains("ko"))
    }
    Harness.finish("KeyboardLanguagesTests")
  }
}
