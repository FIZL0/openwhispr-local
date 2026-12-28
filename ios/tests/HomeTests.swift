// sources: Sources/App/Home/HomePrompt.swift
import Foundation

@main
struct HomeTests {
  static func missing(added: Bool = true, opened: Bool = true, microphone: Bool = true, speech: Bool = true, polished: Bool = true, cleanup: Bool = true)
    -> [HomePrompt]
  {
    HomePrompt.missing(keyboardAdded: added, keyboardOpened: opened, microphoneAllowed: microphone, hasSpeech: speech, isPolished: polished, hasCleanup: cleanup)
  }

  static func main() async {
    await Harness.test("nothing is asked for once all is set up") { expectEqual(missing(), []) }
    await Harness.test("with nothing set up: the keyboard, the microphone, then speech to text") {
      expectEqual(missing(added: false, opened: false, microphone: false, speech: false, cleanup: false), [.addKeyboard, .allowMicrophone, .downloadSpeech])
    }
    await Harness.test("a keyboard that was removed has to be added again") {
      expectEqual(missing(added: false, opened: true), [.addKeyboard])
    }
    await Harness.test("a keyboard never opened with Full Access is not done") {
      expectEqual(missing(opened: false), [.openKeyboard])
    }
    await Harness.test("a cleanup model is asked for only for Polished") {
      expectEqual(missing(cleanup: false), [.downloadCleanup])
      expectEqual(missing(polished: false, cleanup: false), [])
    }
    Harness.finish("HomeTests")
  }
}
