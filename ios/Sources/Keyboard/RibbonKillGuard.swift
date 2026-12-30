// From Hex (https://github.com/anomalyco/hex), commit 0b1583898fa540ce56d1028b6f500183b397801b:
// ios/HEXShared/KeyboardParakeetKillGuard.swift and ParakeetLoadGuard.swift (`RibbonKillGuard`), and
// KeyboardParakeetSettings.swift (`KeyboardRibbonBudget`). MIT License, Copyright (c) 2026 Christopher Langton. See NOTICE.
// Changed: one model instead of two. Loads and transcriptions are counted apart: in Hex a load that works forgets a
// transcription that ended the keyboard, so one that ends it every time was never set aside. A keyboard that is hidden
// takes its mark away (`pause`), and the longest recording is ours.
import Foundation

/// The dictation keyboard's record of work with Ribbon 1 that ended with its process. iOS ends a keyboard that passes
/// its memory limit and shows its own instead, and the next one would do the same again. After two in a row Ribbon 1 is
/// left alone in the keyboard for a day, and the app is opened, as without it. A new build starts afresh.
struct RibbonKillGuard {
  static let setAsideFor: TimeInterval = 24 * 60 * 60

  /// What is counted.
  enum Work: String, CaseIterable {
    case load, transcription
    /// Text Edit at work on a take. It is set aside by itself: Ribbon 1 goes on.
    case cleanup
  }

  private let runningKey: String
  private let countKey: String
  private let countBuildKey: String
  private let setAsideAtKey: String
  private let setAsideBuildKey: String
  private let defaults: UserDefaults
  private let build: String
  private let now: () -> Date

  init(_ work: Work, defaults: UserDefaults, build: String, now: @escaping () -> Date = Date.init) {
    let prefix = "owl.keyboard.ribbon.\(work.rawValue)."
    runningKey = prefix + "startedAt"
    countKey = prefix + "interruptions"
    countBuildKey = prefix + "countBuild"
    setAsideAtKey = prefix + "setAsideAt"
    setAsideBuildKey = prefix + "setAsideBuild"
    self.defaults = defaults
    self.build = build
    self.now = now
  }

  /// Once per keyboard process: work still marked as running belonged to a process that ended. The second in a row sets
  /// Ribbon 1 aside.
  func noteLaunch() {
    guard defaults.string(forKey: countBuildKey) == build else {
      // iOS ends the old build to install a new one, in the middle of a load or not.
      for key in [runningKey, countKey] { defaults.removeObject(forKey: key) }
      defaults.set(build, forKey: countBuildKey)
      return
    }
    guard defaults.object(forKey: runningKey) != nil else { return }
    defaults.removeObject(forKey: runningKey)
    let count = defaults.integer(forKey: countKey) + 1
    defaults.set(count, forKey: countKey)
    guard count >= 2 else { return }
    defaults.set(now().timeIntervalSince1970, forKey: setAsideAtKey)
    defaults.set(build, forKey: setAsideBuildKey)
    // After the day it gets two tries again.
    defaults.removeObject(forKey: countKey)
  }

  var isSetAside: Bool {
    guard let at = defaults.object(forKey: setAsideAtKey) as? Double, defaults.string(forKey: setAsideBuildKey) == build
    else { return false }
    return now().timeIntervalSince1970 - at < Self.setAsideFor
  }

  func begin() {
    defaults.set(now().timeIntervalSince1970, forKey: runningKey)
    defaults.set(build, forKey: countBuildKey)
    defaults.synchronize()  // the process may not live to write it later
  }

  /// The keyboard is hidden with the work under way: iOS ends hidden keyboards for reasons of its own.
  func pause() { defaults.removeObject(forKey: runningKey) }

  /// It came back, whether it worked or not; only when it did is what came before forgotten.
  func end(worked: Bool) {
    defaults.removeObject(forKey: runningKey)
    if worked { for key in [countKey, setAsideAtKey, setAsideBuildKey] { defaults.removeObject(forKey: key) } }
  }
}

/// The memory Ribbon 1 needs in the keyboard, as Hex measured it for its own model on an iPhone 17 Pro. Ribbon 1 on the
/// iPhone 15 Pro stays under it (docs/research/keyboard-recording.md). The Neural Engine's memory does not count.
enum KeyboardRibbonBudget {
  static let megabyte = 1_048_576
  static let recordingFootprint = 91 * megabyte
  static let margin = 24 * megabyte
  static let transcriptionRise = 16 * megabyte
  static let loadRise = 42 * megabyte
  /// A second of sound is 64 KB as the samples Ribbon 1 takes; twice that, to be safe.
  static let audioCostPerSecond = megabyte / 8

  /// The limit iOS sets the keyboard has to be at least this.
  static let requiredLimit = recordingFootprint + transcriptionRise + margin

  /// `available` 0: iOS sets no limit.
  static func allowsLoad(footprint: Int, available: Int) -> Bool {
    available == 0 || (footprint + available >= requiredLimit && available >= loadRise + 16 * megabyte)
  }

  static func allowsTranscription(available: Int, seconds: TimeInterval) -> Bool {
    available == 0
      || available >= transcriptionRise + 8 * megabyte + Int(max(0, seconds) * Double(audioCostPerSecond))
  }
}
