// sources: Sources/App/Home/HomePrompt.swift Sources/App/Home/HomeState.swift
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
    await Harness.test("the header says ready only when nothing is missing and that is known") {
      expectEqual(HomeState().status, .ready)
      expectEqual(HomeState(prompts: [.addKeyboard]).status, .notSetUp)
      expectEqual(HomeState(isKnown: false).status, nil)
      expectEqual(HomeState(canContinueSetup: true).status, nil)
      expectEqual(HomeState(prompts: [.downloadCleanup]).status, nil)
      expectEqual(HomeState(failure: "No microphone").status, nil)
    }
    await Harness.test("what has the microphone goes before what is missing") {
      expectEqual(HomeState(prompts: [.downloadCleanup], phase: .ready).status, .microphoneOn)
      expectEqual(HomeState(phase: .recording).status, .listening)
      expectEqual(HomeState(phase: .cleaning).status, .writing)
      expectEqual(HomeState(prompts: [.addKeyboard], recorded: .init(seconds: 61)).status, .meeting(61))
      expectEqual(HomeState(recorded: .init(seconds: 61, isPaused: true)).status, .meetingPaused)
    }
    await Harness.test("a meeting is told from a dictation, and never says the microphone is off") {
      let meeting = HomeState(recorded: .init(seconds: 5))
      expectEqual(meeting.title, "Recording a meeting")
      expectEqual(meeting.isMicrophoneOn, true)
      expectEqual(HomeState(phase: .recording, recorded: .init(seconds: 5)).title, "Listening")
      expectEqual(HomeState().isMicrophoneOn, false)
    }
    await Harness.test("a failure takes the place of the title and the note, until something has the microphone") {
      expectEqual(HomeState(failure: "No microphone").note, "No microphone")
      expectEqual(HomeState(failure: "No microphone").title, "Dictation did not start")
      expectEqual(HomeState(failure: "No microphone").isProblem, true)
      expectEqual(HomeState(phase: .ready, failure: "No microphone").isProblem, false)
      expectEqual(HomeState(failure: "No microphone", recorded: .init(seconds: 5)).isProblem, false)
      expectEqual(HomeState().isProblem, false)
      expectEqual(HomeState().title, "The microphone is off")
      expectEqual(HomeState(phase: .ready, failure: "No microphone").note, HomeState(phase: .ready).note)
    }
    Harness.finish("HomeTests")
  }
}
