import Foundation
// sources: Sources/Keyboard/DictationRemote.swift Sources/Keyboard/DictationStateMachine.swift

@main
struct KeyboardStateTests {
  typealias Machine = DictationStateMachine
  static let start = Date(timeIntervalSince1970: 1_800_000_000)
  static func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

  static func main() async {
    await dictating()
    await undoing()
    await trouble()
    Harness.finish("KeyboardStateTests")
  }

  static func dictating() async {
    await Harness.test("a whole dictation: Starting, Listening, Processing") {
      var machine = Machine()
      let id = UUID()
      expectEqual(machine.state, .ready)
      expectEqual(machine.mainButton, .dictate)
      expectEqual(machine.message, nil)
      expect(!machine.needsTime)
      machine.follow(.starting(id), now: at(0))
      expectEqual(machine.spoken, "Starting…")
      expectEqual(machine.message, nil)
      expectEqual(machine.mainButton, .stop)
      expectEqual(machine.sideButton, nil)
      machine.follow(.recording(id), now: at(1))
      // The app says it records, but no sound has come yet. It can be stopped and discarded all the same.
      expectEqual(machine.state, .starting)
      expectEqual(machine.mainButton, .stop)
      expectEqual(machine.sideButton, .discard)
      expect(machine.hear(), "the first sound")
      expect(!machine.hear(), "said once")
      expectEqual(machine.spoken, "Listening…")
      expectEqual(machine.message, nil)
      expectEqual(machine.mainButton, .stop)
      expectEqual(machine.sideButton, .discard)
      machine.follow(.transcribing(id), now: at(5))
      expectEqual(machine.message, nil)
      expectEqual(machine.spoken, "Processing…")
      expectEqual(machine.mainButton, nil)
      expectEqual(machine.sideButton, .cancel)
      machine.follow(.cleaning(id), now: at(5.5))
      expectEqual(machine.mainButton, nil)
      expectEqual(machine.sideButton, .cancel)
      machine.advance(to: at(9))
      expectEqual(machine.state, .processing(isSlow: true))
      expectEqual(machine.sideButton, .cancel)
      machine.follow(.resting, now: at(10))
      expectEqual(machine.sideButton, nil)
      expectEqual(machine.state, .ready)
      expect(!machine.needsTime)
    }
    await Harness.test("Dictate turns into Stop once, at the tap, and the words never take the dots' place") {
      var machine = Machine()
      let id = UUID()
      var seen: [Machine.Button?] = [machine.mainButton]
      func look() {
        if machine.mainButton != seen.last { seen.append(machine.mainButton) }
        expectEqual(machine.message, nil)
      }
      machine.follow(.starting(id), now: at(0))
      look()
      machine.follow(.recording(id), now: at(1))
      look()
      expect(machine.hear())
      look()
      expectEqual(seen, [.dictate, .stop])
    }
    await Harness.test("the dots only start to listen once sound comes in, and move on while it is processed") {
      var machine = Machine()
      let id = UUID()
      expectEqual(machine.dots, .resting)
      machine.follow(.starting(id), now: at(0))
      expectEqual(machine.dots, .starting)
      machine.follow(.recording(id), now: at(1))
      expectEqual(machine.dots, .starting)
      expect(machine.hear())
      expectEqual(machine.dots, .listening)
      for phase in [.transcribing(id), .cleaning(id)] as [DictationRemote.Phase] {
        machine.follow(phase, now: at(2))
        expectEqual(machine.dots, .processing)
        expectEqual(machine.message, nil)
      }
      machine.follow(.resting, now: at(3))
      expectEqual(machine.dots, .resting)
      machine.show(hint: "Low memory.", now: at(3))
      expectEqual(machine.dots, .resting)  // the words are in the top row, and the dots stay
    }
    await Harness.test("the language and the mode can be picked only between dictations") {
      var machine = Machine()
      let id = UUID()
      expect(machine.canPick)
      for phase in [.starting(id), .recording(id), .transcribing(id), .cleaning(id)] as [DictationRemote.Phase] {
        machine.follow(phase, now: at(0))
        expect(!machine.canPick, "\(phase)")
      }
      machine.follow(.resting, now: at(1))
      expect(machine.canPick)
    }
    await Harness.test("the time runs from the first sound, only while it listens, and anew for each dictation") {
      var machine = Machine()
      expectEqual(machine.listened(until: at(0)), nil)
      let id = UUID()
      machine.follow(.starting(id), now: at(0))
      machine.follow(.recording(id), now: at(1))
      expectEqual(machine.listened(until: at(2)), nil)
      expect(machine.hear(now: at(3)))
      expect(!machine.hear(now: at(4)))
      expectEqual(machine.listened(until: at(8)), 5)
      machine.follow(.transcribing(id), now: at(9))
      expectEqual(machine.listened(until: at(9)), nil)
      machine.follow(.recording(UUID()), now: at(20))
      expectEqual(machine.listened(until: at(21)), nil)
      expect(machine.hear(now: at(21)))
      expectEqual(machine.listened(until: at(22)), 1)
    }
    await Harness.test("sound counts only while recording, and anew for each dictation") {
      var machine = Machine()
      expect(!machine.hear())
      machine.follow(.starting(UUID()), now: at(0))
      expect(!machine.hear())
      machine.follow(.recording(UUID()), now: at(0))
      expect(machine.hear())
      machine.follow(.recording(UUID()), now: at(1))
      expectEqual(machine.state, .starting)
      expect(machine.hear())
    }
    await Harness.test("after 3 s of processing it says that it takes longer, counted over both steps") {
      var machine = Machine()
      let id = UUID()
      machine.follow(.transcribing(id), now: at(0))
      machine.follow(.cleaning(id), now: at(2))
      machine.advance(to: at(2.9))
      expectEqual(machine.state, .processing(isSlow: false))
      machine.advance(to: at(3))
      expectEqual(machine.message, "Taking longer than usual…")
      expectEqual(machine.dots, .processing)  // they move on above the words
      machine.follow(.resting, now: at(4))
      machine.follow(.transcribing(UUID()), now: at(5))
      expectEqual(machine.state, .processing(isSlow: false))
    }
  }

  static func undoing() async {
    let cleaned = Machine.Insertion(text: " Hello there.", raw: " um hello there")
    await Harness.test("the first load of Ribbon 1 is said, at rest and while the text waits for it") {
      var machine = DictationStateMachine()
      let id = UUID(), now = Date()
      expect(machine.message == nil)
      machine.isGettingReady = true
      expect(machine.message?.contains("Getting ready") == true)
      expectEqual(machine.spoken, machine.message)
      expectEqual(machine.mainButton, .dictate)
      machine.follow(.recording(id), now: now)
      expect(machine.message == nil, "not over a recording")
      machine.follow(.transcribing(id), now: now)
      machine.advance(to: now.addingTimeInterval(5))
      expect(machine.message?.contains("Getting ready") == true)
      machine.isGettingReady = false
      expect(machine.message?.contains("Getting ready") == false)
      machine.follow(.resting, now: now)
      machine.show(hint: "x", now: now)
      machine.isGettingReady = true
      expectEqual(machine.message, "x")
    }
    await Harness.test("a cleaned text can be undone for 10 s") {
      var machine = Machine()
      machine.follow(.cleaning(UUID()), now: at(0))
      machine.inserted(cleaned, now: at(1))
      machine.follow(.resting, now: at(1))
      expectEqual(machine.state, .canUndo)
      expectEqual(machine.sideButton, .undo)
      expectEqual(machine.mainButton, .dictate)
      expect(machine.needsTime)
      machine.advance(to: at(10.9))
      expectEqual(machine.undo, cleaned)
      machine.advance(to: at(11))
      expectEqual(machine.state, .ready)
      expect(!machine.needsTime)
    }
    await Harness.test("with VoiceOver, Undo is there for 30 s after the text was read, and is said") {
      let text = String(repeating: "Twelve chars", count: 10)  // 120 characters: 10 s to read
      var machine = Machine()
      machine.follow(.cleaning(UUID()), now: at(0))
      machine.inserted(.init(text: text, raw: "x"), now: at(0), voiceOver: true)
      expectEqual(machine.spoken, "Processing…")
      machine.follow(.resting, now: at(0))
      expectEqual(machine.spoken, "Undo is at the top of the keyboard.")
      machine.advance(to: at(39.9))
      expectEqual(machine.sideButton, .undo)
      machine.advance(to: at(40))
      expectEqual(machine.state, .ready)
      expectEqual(machine.spoken, nil)
    }
    await Harness.test("no Undo for a text that is what was heard") {
      var machine = Machine()
      machine.inserted(.init(text: " hello", raw: " hello "), now: at(0))
      expectEqual(machine.undo, nil)
      machine.inserted(.init(text: "hello", raw: ""), now: at(0))
      expectEqual(machine.undo, nil)
    }
    await Harness.test("typing, the next dictation and a new appearance end the Undo") {
      for end in [{ $0.endUndo() }, { $0.follow(.starting(UUID()), now: at(1)) }, { $0.appear() }] as [(inout Machine) -> Void] {
        var machine = Machine()
        machine.inserted(cleaned, now: at(0))
        end(&machine)
        expectEqual(machine.undo, nil)
      }
    }
    await Harness.test("a hint goes first, then the Undo has the rest of its time") {
      var machine = Machine()
      machine.inserted(cleaned, now: at(0))
      machine.show(hint: "Low memory.", now: at(0))
      expectEqual(machine.message, "Low memory.")
      expectEqual(machine.sideButton, nil)
      machine.advance(to: at(4))
      expectEqual(machine.sideButton, .undo)
    }
    await Harness.test("the inserted text is replaced only while it is still in front of the cursor") {
      for (context, want) in [
        ("Oh. Hello there.", true), (" Hello there.", true), ("there.", false), (".", false),
        ("Oh. Hello there. ", false), ("Oh. Hello there", false), ("Something else.", false), ("", false), (nil, false),
      ] as [(String?, Bool)] {
        expect(cleaned.isStillThere(before: context) == want, "\(want) for \(context ?? "nil")")
      }
      let long = Machine.Insertion(text: "One sentence here. And then a second one here.", raw: "x")
      expect(long.isStillThere(before: "And then a second one here."), "the last part of a long text")
    }
  }

  static func trouble() async {
    func error(_ code: DictationError.Code) -> DictationError { DictationError(dictation: nil, code: code, message: "Why") }
    await Harness.test("the microphone is not allowed, or taken: the way out stays until it is used") {
      for (code, state, button) in [
        (.microphoneDenied, .microphoneDenied("Why"), .openSettings), (.microphoneBusy, .microphoneBusy("Why"), .retry),
      ] as [(DictationError.Code, Machine.State, Machine.Button)] {
        var machine = Machine()
        machine.fail(error(code), now: at(0))
        machine.advance(to: at(60))
        expectEqual(machine.state, state)
        expectEqual(machine.message, "Why")
        expectEqual(machine.mainButton, button)
        var hinting = machine
        hinting.show(hint: "Open Settings yourself.", now: at(60))
        expectEqual(hinting.message, "Open Settings yourself.")
        hinting.advance(to: at(64))
        expectEqual(hinting.state, state)
        var next = machine
        next.follow(.starting(UUID()), now: at(61))
        next.follow(.resting, now: at(62))
        expectEqual(next.state, .ready)
        machine.appear()
        expectEqual(machine.state, .ready)
      }
    }
    await Harness.test("other errors are hints, gone after 4 s") {
      for code in [DictationError.Code.noSpeech, .noSpeechModel, .transcriptionFailed] {
        var machine = Machine()
        machine.fail(error(code), now: at(0))
        expectEqual(machine.state, .hint("Why"))
        expectEqual(machine.mainButton, .dictate)
        machine.advance(to: at(4))
        expectEqual(machine.state, .ready)
      }
    }
    await Harness.test("a long hint stays up longer, to 8 s at most") {
      var machine = Machine()
      let hint = "Download the speech model in OpenWhispr Local first."
      machine.show(hint: hint, now: at(0))
      machine.advance(to: at(5))
      expectEqual(machine.state, .hint(hint))
      machine.advance(to: at(8))
      expectEqual(machine.state, .ready)
      expectEqual(Machine.hintSeconds(for: String(repeating: "word ", count: 60)), 8)
    }
    await Harness.test("without Full Access there is only Open Settings") {
      var machine = Machine()
      machine.hasFullAccess = false
      expectEqual(machine.state, .needsFullAccess)
      expectEqual(machine.mainButton, .openSettings)
      machine.show(hint: "Open Settings yourself.", now: at(0))
      expectEqual(machine.message, "Open Settings yourself.")
      expectEqual(machine.mainButton, .openSettings)
      machine.advance(to: at(4))
      machine.hasFullAccess = true
      expectEqual(machine.state, .ready)
    }
  }
}
