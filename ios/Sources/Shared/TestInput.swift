import AVFoundation

/// Speech from a wav in place of the microphone, for tests on the test iPhone (docs/device-testing.md).
/// It is off unless both hold: the build is a test build (`build.sh --device` sets `OWLTestBuild` in Info.plist; a
/// build for people has no such key), and the app was launched with `-testInput NAME`, a wav in the app bundle.
/// A capture asks `TestInput.wav` first: when it is set, read `buffers(of:)` and leave the microphone alone.
enum TestInput {
  static let option = "-testInput"

  static let isTestBuild = Bundle.main.object(forInfoDictionaryKey: "OWLTestBuild") as? Bool == true

  static let wav: URL? = {
    guard isTestBuild else { return nil }
    let args = ProcessInfo.processInfo.arguments
    guard let i = args.firstIndex(of: option), i + 1 < args.count else { return nil }
    return Bundle.main.url(forResource: args[i + 1], withExtension: nil)
  }()

  /// `-testReset` (test builds only) deletes what the app and the keyboard keep in the App Group, at launch: iOS keeps
  /// the group when the app is uninstalled, so a recording or a setting in it would outlive the test. It leaves what
  /// other apps with the same group have there. The app's Documents (its log) go too, so an old line can't pass for a
  /// new one, and so do the meetings. With `-testKeepModels` the downloaded models stay.
  static func resetIfAsked() {
    let args = ProcessInfo.processInfo.arguments
    guard isTestBuild, args.contains("-testReset"),
          let folder = AppGroup.folder, let defaults = AppGroup.defaults else { return }
    let fm = FileManager.default
    let kept = args.contains("-testKeepModels") ? "Models" : nil
    let documents = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
    var failed: [String] = []
    let meetings = URL.applicationSupportDirectory.appendingPathComponent("Meetings", isDirectory: true)
    for place in [folder, documents, meetings] {
      for file in (try? fm.contentsOfDirectory(at: place, includingPropertiesForKeys: nil)) ?? []
      where file.lastPathComponent != kept {
        do { try fm.removeItem(at: file) } catch { failed.append("\(error)") }
      }
    }
    if !failed.isEmpty {
      try? failed.joined(separator: "\n").write(to: documents.appendingPathComponent("test-reset-failed.txt"), atomically: true, encoding: .utf8)
    }
    if kept == nil { try? fm.removeItem(at: folder) }
    for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(AppGroup.keyPrefix) {
      defaults.removeObject(forKey: key)
    }
  }

  /// `-testKeyboardInput NAME` (test builds only), a wav in the app bundle: the dictation keyboard records that in place
  /// of its microphone, until the next `-testReset` or an empty NAME. The keyboard gets no launch arguments, so it goes
  /// over the App Group.
  static func keepKeyboardInputIfAsked() {
    let args = ProcessInfo.processInfo.arguments
    if isTestBuild, let i = args.firstIndex(of: "-testKeyboardCleanup"), i + 1 < args.count {
      AppGroup.defaults?.set(args[i + 1], forKey: keyboardCleanupKey)
    }
    if isTestBuild, let i = args.firstIndex(of: "-testKeyboardSpeech"), i + 1 < args.count {
      AppGroup.defaults?.set(args[i + 1], forKey: keyboardSpeechKey)
    }
    if isTestBuild, let i = args.firstIndex(of: "-testKeyboardProblem"), i + 1 < args.count {
      AppGroup.defaults?.set(args[i + 1], forKey: keyboardProblemKey)
    }
    guard isTestBuild, let i = args.firstIndex(of: "-testKeyboardInput"), i + 1 < args.count else { return }
    AppGroup.defaults?.set(args[i + 1], forKey: keyboardInputKey)
  }
  /// Two Darwin notifications that change `-testKeyboardInput` while the app runs (test builds only): opening the app
  /// again would end what it is at. The first gives the keyboard its real microphone back, the second the bundled sample.
  @MainActor static func switchKeyboardInputIfAsked() {
    guard isTestBuild else { return }
    let notifier = DarwinNotifier()
    inputNotifier = notifier
    for (name, wav) in [("microphone", ""), ("sample", "ribbon-sample.wav")] {
      notifier.observe("com.ryha.openwhisprlocal.test.keyboard-" + name) {
        AppGroup.defaults?.set(wav, forKey: keyboardInputKey)
        AppGroup.defaults?.synchronize()
      }
    }
  }
  @MainActor private static var inputNotifier: DarwinNotifier?
  private static let keyboardInputKey = AppGroup.keyPrefix + "test.keyboardInput"
  /// `-testKeyboardCleanup fails` (test builds only): each cleanup in the dictation keyboard fails, until the next
  /// `-testReset` or another word. With `missing` it is as on an iPhone without Apple Intelligence.
  private static let keyboardCleanupKey = AppGroup.keyPrefix + "test.keyboardCleanup"
  static var keyboardCleanupFails: Bool {
    isTestBuild && AppGroup.defaults?.string(forKey: keyboardCleanupKey) == "fails"
  }
  /// `dies`: the dictation keyboard is killed in the middle of the cleanup, as iOS does with one over its memory limit.
  static var keyboardCleanupDies: Bool {
    isTestBuild && AppGroup.defaults?.string(forKey: keyboardCleanupKey) == "dies"
  }
  static var keyboardCleanupIsMissing: Bool {
    isTestBuild && AppGroup.defaults?.string(forKey: keyboardCleanupKey) == "missing"
  }
  /// `-testKeyboardSpeech apple` (test builds only): Ribbon 1 takes 10 minutes longer to load in the dictation keyboard, so
  /// that Apple's speech recognition gets the takes, until the next `-testReset` or another word.
  private static let keyboardSpeechKey = AppGroup.keyPrefix + "test.keyboardSpeech"
  static var keyboardRibbonIsSlow: Bool {
    isTestBuild && AppGroup.defaults?.string(forKey: keyboardSpeechKey) == "apple"
  }
  /// `-testKeyboardSpeech ribbon` (test builds only): as if Apple had no files for the language.
  static var keyboardHasNoApple: Bool {
    isTestBuild && AppGroup.defaults?.string(forKey: keyboardSpeechKey) == "ribbon"
  }
  /// `-testKeyboardProblem NAME` (test builds only): Ribbon 1 has this `KeyboardDictation.RibbonProblem` in the dictation
  /// keyboard, until the next `-testReset` or another word.
  private static let keyboardProblemKey = AppGroup.keyPrefix + "test.keyboardProblem"
  static var keyboardProblem: String? { isTestBuild ? AppGroup.defaults?.string(forKey: keyboardProblemKey) : nil }
  /// Two more for NAME that are not Ribbon 1's: `lowMemory`, as if iOS left the keyboard 20 MB, and `shutMicrophone`, a
  /// microphone that never opens.
  static var keyboardFreeMemory: Int? { keyboardProblem == "lowMemory" ? 20 * 1_048_576 : nil }
  static var keyboardMicrophoneIsShut: Bool { keyboardProblem == "shutMicrophone" }
  /// For the keyboard, whose bundle is in the app's: App.app/PlugIns/X.appex.
  static var keyboardWav: URL? {
    guard isTestBuild, let name = AppGroup.defaults?.string(forKey: keyboardInputKey), !name.isEmpty else { return nil }
    return Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent(name)
  }

  /// `-testDamageRibbon` (test builds only) deletes one file of the downloaded Ribbon 1 at launch, its encoder's weights:
  /// nothing outside the app can delete from the App Group on iOS 27.
  static func damageRibbonIfAsked() {
    guard isTestBuild, ProcessInfo.processInfo.arguments.contains("-testDamageRibbon"), let folder = AppGroup.folder else { return }
    let weights = folder.appendingPathComponent("Models/openwhispr-ribbon-1/Encoder.mlmodelc/weights/weight.bin")
    do { try FileManager.default.removeItem(at: weights) } catch {
      let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
      try? "\(error)".write(to: documents.appendingPathComponent("test-damage-failed.txt"), atomically: true, encoding: .utf8)
    }
  }

  /// `-testSpeechHangs` (test builds only): the first transcription after the launch never returns.
  @MainActor private static var hangsNext = isTestBuild && ProcessInfo.processInfo.arguments.contains("-testSpeechHangs")
  static func hangIfAsked() async {
    let hangs = await MainActor.run { defer { hangsNext = false }; return hangsNext }
    if hangs { await withUnsafeContinuation { (_: UnsafeContinuation<Void, Never>) in } }
  }

  /// `-testFinishHangs` (test builds only): the first search for a meeting's speakers after the launch, and the first
  /// request to the Summary model, never return. They keep their thread, as a hang in Core ML or llama.cpp does.
  enum FinishStep { case speakers, summary }
  private static let finishLock = NSLock()
  nonisolated(unsafe) private static var hangingSteps: Set<FinishStep> =
    isTestBuild && ProcessInfo.processInfo.arguments.contains("-testFinishHangs") ? [.speakers, .summary] : []
  static func blockIfAsked(_ step: FinishStep) {
    guard finishLock.withLock({ hangingSteps.remove(step) }) != nil else { return }
    while true { Thread.sleep(forTimeInterval: 60) }
  }

  // MARK: - The self-correction set (tools/cleanup-score.sh)

  /// `-testCleanupSet` (test builds only): the app cleans up each line of Documents/cleanup-set.tsv (a name, a tab, a
  /// raw transcript) as a dictation in Polished, and gives the set to the dictation keyboard, which does the same with
  /// its own cleanup once it opens. The results are Documents/cleanup-app.txt and cleanup-keyboard.txt.
  @MainActor static func scoreCleanupInApp(_ clean: @escaping (String) async -> DictationOutcome) {
    guard isTestBuild, ProcessInfo.processInfo.arguments.contains("-testCleanupSet"), let folder = AppGroup.folder else { return }
    let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    let fromKeyboard = folder.appendingPathComponent(keyboardScores)
    try? FileManager.default.removeItem(at: fromKeyboard)
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let set = (try? String(contentsOf: documents.appendingPathComponent("cleanup-set.tsv"), encoding: .utf8)) ?? ""
    try? set.write(to: folder.appendingPathComponent(cleanupSet), atomically: true, encoding: .utf8)
    Task {
      await score(set, into: documents.appendingPathComponent("cleanup-app.txt"), clean)
      // Nothing outside the app can read the App Group's files for sure, so the app hands the keyboard's on.
      while true {
        try? await Task.sleep(nanoseconds: 1_000_000_000)
        guard let scores = try? String(contentsOf: fromKeyboard, encoding: .utf8) else { continue }
        try? scores.write(to: documents.appendingPathComponent("cleanup-keyboard.txt"), atomically: true, encoding: .utf8)
      }
    }
  }

  /// The keyboard's half, each time it opens: once for each set. As in a take, the model is warmed a while before.
  @MainActor static func scoreCleanupInKeyboard(warm: @escaping () -> Void, _ clean: @escaping (String) async -> DictationOutcome) {
    guard isTestBuild, !isScoring, let folder = AppGroup.folder,
          let set = try? String(contentsOf: folder.appendingPathComponent(cleanupSet), encoding: .utf8), !set.isEmpty else { return }
    let results = folder.appendingPathComponent(keyboardScores)
    if let had = try? String(contentsOf: results, encoding: .utf8), had.hasSuffix(scoresEnd) { return }
    isScoring = true
    Task {
      await score(set, into: results, warm: warm, clean)
      isScoring = false
    }
  }

  private static let cleanupSet = "test-cleanup-set.tsv", keyboardScores = "test-cleanup-keyboard.txt"
  private static let scoresEnd = "# done\n"
  @MainActor private static var isScoring = false

  /// One line for each transcript: its name, the seconds, the notes and the text, with tabs between.
  @MainActor private static func score(
    _ set: String, into file: URL, warm: (() -> Void)? = nil, _ clean: (String) async -> DictationOutcome
  ) async {
    var lines = ""
    for line in set.split(separator: "\n") {
      let parts = line.split(separator: "\t", maxSplits: 1)
      guard parts.count == 2 else { continue }
      if let warm {
        warm()
        try? await Task.sleep(nanoseconds: 3_000_000_000)  // about as long as the sentence takes to say
      }
      let start = Date()
      let outcome = await clean(String(parts[1]))
      let notes = outcome.notes.map { "\($0)" }.joined(separator: ",")
      let text = outcome.text.replacingOccurrences(of: "\n", with: "\\n")
      lines += "\(parts[0])\t\(String(format: "%.2f", -start.timeIntervalSinceNow))\t\(notes)\t\(text)\n"
      try? lines.write(to: file, atomically: true, encoding: .utf8)
    }
    try? (lines + scoresEnd).write(to: file, atomically: true, encoding: .utf8)
  }

  /// The Darwin notification that stands for a memory warning in a test build: iOS sends none on request.
  static let memoryWarning = "com.ryha.openwhisprlocal.test.memory-warning"
  @MainActor private static var notifier: DarwinNotifier?

  @MainActor static func onMemoryWarning(_ handler: @escaping () -> Void) {
    guard isTestBuild else { return }
    notifier = DarwinNotifier()  // only the newest keyboard of a process hears it
    notifier?.observe(memoryWarning, handler)
  }

  /// The wav as a microphone tap would deliver it: float buffers of `frames` samples, in the wav's own sample rate,
  /// one each time that much speech has gone by. It ends with the wav, or when the reader stops reading.
  static func buffers(of url: URL, frames: AVAudioFrameCount = 1024) throws -> AsyncStream<AVAudioPCMBuffer> {
    let file = try AVAudioFile(forReading: url)
    let format = file.processingFormat
    return AsyncStream { continuation in
      let task = Task.detached(priority: .userInitiated) {
        let start = ContinuousClock.now
        var sent = 0.0
        while !Task.isCancelled, file.framePosition < file.length,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              (try? file.read(into: buffer, frameCount: frames)) != nil, buffer.frameLength > 0 {
          sent += Double(buffer.frameLength) / format.sampleRate
          try? await Task.sleep(until: start + .seconds(sent), clock: .continuous)
          continuation.yield(buffer)
        }
        continuation.finish()
      }
      continuation.onTermination = { _ in task.cancel() }
    }
  }
}
