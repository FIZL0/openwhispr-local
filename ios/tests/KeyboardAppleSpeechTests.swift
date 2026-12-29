// sources: Sources/Keyboard/KeyboardAppleSpeech.swift
import Foundation

@main
struct KeyboardAppleSpeechTests {
  static func main() async {
    let installed = ["de-DE", "en-GB", "en-US"]
    func pick(_ language: String, _ preferred: [String], _ installed: [String] = installed) -> String? {
      KeyboardAppleSpeech.pick(language, preferred: preferred, installed: installed)
    }

    await Harness.test("Auto-detect is the iPhone's first language, and no other one") {
      expect(pick("auto", ["de-DE", "en-US"]) == "de-DE")
      expect(pick("auto", ["fr-FR", "en-US"]) == nil)
      expect(pick("auto", []) == nil)
    }
    await Harness.test("a language set by the person wins over the iPhone's") {
      expect(pick("de", ["en-US"]) == "de-DE")
      expect(pick("fr", ["en-US"]) == nil)
    }
    await Harness.test("which English: the one asked for, the iPhone's own, any") {
      expect(pick("en-US", ["en-GB"]) == "en-US")
      expect(pick("en", ["de-DE", "en-US"]) == "en-US")
      expect(pick("auto", ["en-AU"]) == "en-GB")
    }
    await Harness.test("Chinese is not written as another region writes it") {
      expect(pick("zh-TW", ["en-US"], ["zh-CN"]) == nil)
      expect(pick("zh-TW", ["en-US"], ["zh-CN", "zh-TW"]) == "zh-TW")
    }
    await Harness.test("without files there is none") {
      expect(pick("en", ["en-US"], []) == nil)
    }
    Harness.finish("KeyboardAppleSpeechTests")
  }
}
