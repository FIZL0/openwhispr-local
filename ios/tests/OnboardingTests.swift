// sources: Sources/App/Onboarding/SetupStep.swift Sources/App/Onboarding/SetupDownload.swift Sources/App/Settings/ModelItem.swift
import Foundation

@main
struct OnboardingTests {
  static func next(models: Bool = true, microphone: Bool = true, keyboard: Bool = true, dictated: Bool = false) -> SetupStep? {
    SetupStep.next(.init(
      hasAskedForModels: models, isMicrophoneAllowed: microphone, isKeyboardAdded: keyboard, hasDictated: dictated))
  }

  static let eightGB: UInt64 = 8_000_000_000
  static let cleanup = ModelItem(CleanupModel.textEdit2B)

  static func download(_ ribbon: SetupDownload.State, _ ribbonHere: Int64, _ model: SetupDownload.State, _ modelHere: Int64)
    -> SetupDownload
  {
    SetupDownload(parts: [
      .init(item: .ribbon, state: ribbon, here: ribbonHere), .init(item: cleanup, state: model, here: modelHere),
    ])
  }

  static func items(
    speechServer: Bool = false, cleanupServer: Bool = false, memory: UInt64 = eightGB,
    _ states: [String: SetupDownload.State] = [:]
  ) -> [ModelItem] {
    SetupDownload.items(hasSpeechServer: speechServer, hasCleanupServer: cleanupServer, memoryBytes: memory) {
      states[$0.id] ?? .absent
    }
  }

  static func main() async {
    await Harness.test("a fresh install goes through every step in order") {
      expectEqual(SetupStep.next(.init()), .welcome)
      expectEqual(next(microphone: false, keyboard: false), .microphone)
      expectEqual(next(keyboard: false), .keyboard)
      expectEqual(next(), .tryIt)
      expectEqual(next(dictated: true), nil)
    }
    await Harness.test("steps that are done are skipped") {
      expectEqual(next(models: false), .welcome)
      expectEqual(next(microphone: false), .microphone)
      expectEqual(next(models: true, microphone: true, keyboard: false), .keyboard)
    }
    await Harness.test("a model deleted or a keyboard removed since brings its step back") {
      expectEqual(next(models: false, dictated: true), .welcome)
      expectEqual(next(keyboard: false, dictated: true), .keyboard)
    }

    await Harness.test("one tap gets Ribbon 1 and the model that suits the iPhone") {
      expectEqual(items(), [.ribbon, cleanup])
      expectEqual(items(memory: 6_000_000_000), [.ribbon, ModelItem(CleanupModel.textEdit08B)])
    }
    await Harness.test("a cleanup model that is here or on its way is kept") {
      let small = ModelItem(CleanupModel.textEdit08B)
      expectEqual(items([small.id: .installed]), [.ribbon, small])
      expectEqual(items([small.id: .running]), [.ribbon, small])
      expectEqual(items([small.id: .running, cleanup.id: .installed]), [.ribbon, cleanup])
    }
    await Harness.test("nothing is downloaded for what an own server does") {
      expectEqual(items(speechServer: true), [cleanup])
      expectEqual(items(cleanupServer: true), [.ribbon])
      expectEqual(SetupDownload(parts: []).isInstalled, true)
    }

    await Harness.test("the welcome is done once both downloads have begun") {
      expectEqual(download(.absent, 0, .absent, 0).isBegun, false)
      expectEqual(download(.running, 0, .absent, 0).isBegun, false)
      expectEqual(download(.running, 0, .running, 0).isBegun, true)
      expectEqual(download(.installed, 0, .stopped("offline"), 5).isBegun, true)
      expectEqual(download(.stopped("no space"), 0, .running, 0).isBegun, false)
    }
    await Harness.test("both downloads count as one") {
      let half = download(.installed, 0, .running, 1000)
      expectEqual(half.total, ModelItem.ribbon.bytes + cleanup.bytes)
      expectEqual(half.here, ModelItem.ribbon.bytes + 1000)
      expectEqual(half.isInstalled, false)
      expectEqual(download(.installed, 0, .installed, 0).isInstalled, true)
      expectEqual(download(.checking, 0, .running, 0).isChecking, false)
      expectEqual(download(.checking, 0, .installed, 0).isChecking, true)
    }
    await Harness.test("a download that stopped says why, also beside one that runs") {
      let one = download(.running, 10, .stopped("The download stopped."), 20)
      expectEqual(one.stopped.map(\.item), [cleanup])
      expectEqual(one.problem, "The download stopped.")
      expectEqual(download(.running, 10, .stopped(nil), 20).problem, nil)
      expectEqual(download(.running, 10, .running, 20).stopped, [])
    }
    await Harness.test("the space needed is for both together, less what is here") {
      let ribbon = ModelItem.ribbon
      let all = ribbon.bytes + ribbon.unpackingBytes + cleanup.bytes + 200_000_000
      expectEqual(download(.absent, 0, .absent, 0).neededSpace, all)
      expectEqual(download(.stopped(nil), 1000, .absent, 0).neededSpace, all - 1000)
      expectEqual(download(.installed, 0, .absent, 0).neededSpace, cleanup.bytes + 200_000_000)
      expectEqual(download(.installed, 0, .installed, 0).neededSpace, 0)
    }

    await Harness.test("the try-it step says what to do next") {
      func stage(_ opened: Bool, _ recording: Bool, _ writing: Bool, _ landed: Bool) -> TryItStage {
        .now(keyboardOpened: opened, isRecording: recording, isWriting: writing, hasLanded: landed)
      }
      expectEqual(stage(false, false, false, false), .pickKeyboard)
      expectEqual(stage(true, false, false, false), .tapDictate)
      expectEqual(stage(false, true, false, false), .speak)
      expectEqual(stage(true, false, true, false), .writing)
      expectEqual(stage(true, false, false, true), .landed)
    }
    await Harness.test("only a dictation's text ends the try-it step") {
      expectEqual(TryItStage.isDictation(from: "", to: "Hello there.", hasSentDictation: true), true)
      expectEqual(TryItStage.isDictation(from: "", to: "Hello there.", hasSentDictation: false), false)
      expectEqual(TryItStage.isDictation(from: "", to: ",", hasSentDictation: true), false)
      expectEqual(TryItStage.isDictation(from: "Hello there.", to: "Hello", hasSentDictation: true), false)
    }
    await Harness.test("a dictation that the keyboard does without the app is seen by its recording") {
      let began = Date()
      func recording(_ seconds: TimeInterval, waits: Bool?) -> KeptRecording {
        KeptRecording(
          dictation: UUID(), language: "en", mode: .raw, recordedAt: began.addingTimeInterval(seconds), seconds: 3,
          waitsForKeyboard: waits)
      }
      let now = recording(5, waits: true)
      expectEqual(TryItStage.keyboardTake(in: [now, recording(-60, waits: true)], since: began), now)
      expectEqual(TryItStage.keyboardTake(in: [recording(-60, waits: true)], since: began), nil)
      // One that gave no text is only in Recent.
      expectEqual(TryItStage.keyboardTake(in: [recording(5, waits: nil)], since: began), nil)
    }
    await Harness.test("words that were to be polished and were not do not end the setup") {
      expectEqual(TryItStage.cameUnpolished(mode: .polished, notes: []), false)
      expectEqual(TryItStage.cameUnpolished(mode: .polished, notes: [DictationNote.cleanupFailed.message]), true)
      expectEqual(TryItStage.cameUnpolished(mode: .polished, notes: [DictationNote.remoteCleanupFailed.message]), false)
      expectEqual(TryItStage.cameUnpolished(mode: .raw, notes: [DictationNote.cleanupFailed.message]), false)
    }
    await Harness.test("the same for a text that the keyboard cleaned up itself") {
      let defaults = UserDefaults(suiteName: "OnboardingTests-\(UUID().uuidString)")!
      let id = UUID()
      func unpolished(_ mode: DictationMode, _ notes: [DictationNote]) -> Bool {
        KeyboardOutcomeNote(dictation: id, mode: mode, notes: notes).save(in: defaults)
        return TryItStage.cameUnpolished(take(mode), KeyboardOutcomeNote.about(id, in: defaults))
      }
      func take(_ mode: DictationMode) -> KeptRecording {
        KeptRecording(dictation: id, language: "en", mode: mode, recordedAt: Date(), seconds: 3)
      }
      expectEqual(TryItStage.cameUnpolished(take(.raw), nil), false)
      expectEqual(TryItStage.cameUnpolished(take(.polished), nil), true)
      expectEqual(unpolished(.polished, [.appleModelNotReady]), true)
      expectEqual(unpolished(.polished, []), false)
      expectEqual(unpolished(.polished, [.cleanupFailed]), true)
      expectEqual(unpolished(.polished, [.cleanupTimedOut]), true)
      expectEqual(KeyboardOutcomeNote.about(UUID(), in: defaults), nil)
      // Trying again would not help, so the person is not held up.
      expectEqual(unpolished(.polished, [.noAppleIntelligence]), false)
      expectEqual(unpolished(.polished, [.languageNotCleanedUp]), false)
    }
    Harness.finish("OnboardingTests")
  }
}
