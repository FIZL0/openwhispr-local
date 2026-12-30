// sources: Sources/App/Session/LiveChunks.swift Sources/App/Session/SessionController.swift
// sources: Sources/App/Session/DictationTimings.swift Sources/App/Session/WarmMic.swift Sources/App/Session/StayReady.swift Sources/App/Session/ModelResidency.swift
import Foundation

/// Speech made of tones: each word is one, and how loud it is says which word. So the fake transcriber hears the words
/// that are really in the samples it gets, and a cut in the wrong place shows.
enum Tones {
  static let words = ["we", "go", "home", "now", "they", "stay", "here", "all", "day", "long"]
  private static let rate = DictationAudio.sampleRate
  private static func peak(_ word: Int) -> Float { 0.2 + 0.05 * Float(word) }

  static func silence(_ seconds: Double) -> [Float] { [Float](repeating: 0, count: Int(seconds * Double(rate))) }

  /// 0.8 s a word and 0.1 s between them.
  static func say(_ text: String) -> [Float] {
    text.split(separator: " ").flatMap { word -> [Float] in
      let level = peak(words.firstIndex(of: String(word))!)
      return (0..<rate * 8 / 10).map { $0 % 2 == 0 ? level : -level } + silence(0.1)
    }
  }

  static func hear(_ samples: [Float]) -> String {
    samples.map(abs).split(separator: 0).map { words[Int((($0.first! - 0.2) / 0.05).rounded())] }.joined(separator: " ")
  }
}

/// Two sentences take about 10 s, so a stretch ends after every second one.
let sentences = ["we go home now they", "stay here all day long", "they go all day now", "we stay home all day", "now we go"]
let whole = sentences.joined(separator: " ")
let recording = sentences.flatMap { Tones.say($0) + Tones.silence(0.7) }

final class Ears: LocalTranscriber, @unchecked Sendable {
  private let lock = NSLock()
  private var texts: [String] = []
  /// What was transcribed so far, in order.
  var heard: [String] { lock.withLock { texts } }
  /// What to give for a text, in place of it.
  var change: (@Sendable (String) async throws -> String)?
  func transcribe(_ audio: DictationAudio, language: String) async throws -> String {
    let text = Tones.hear(audio.samples)
    lock.withLock { texts.append(text) }
    return try await change?(text) ?? text
  }
}

final class Editor: LocalCleaner, @unchecked Sendable {
  private let lock = NSLock()
  private var count = 0
  var unloads: Int { lock.withLock { count } }
  var fails: (@Sendable (String) -> Bool)?
  /// Runs before the reply to a text.
  var before: (@Sendable (String) async throws -> Void)?
  /// Runs while a model is loaded.
  var loading: (@Sendable () async throws -> Void)?
  func downloaded() async -> Set<CleanupModel> { [.textEdit08B] }
  func load(_ model: CleanupModel) async throws { try await loading?() }
  func unload() async { lock.withLock { count += 1 } }
  func complete(_ prompt: String, maxTokens: Int) async throws -> String {
    let text = prompt.components(separatedBy: "<transcript>\n")[1].components(separatedBy: "\n</transcript>")[0]
    try await before?(text)
    if fails?(text) == true { throw CocoaError(.fileNoSuchFile) }
    return text.prefix(1).uppercased() + text.dropFirst() + "."
  }
}

@MainActor
final class Tape: Capture {
  var sound = recording
  /// How much of it has been recorded.
  var position = 0
  var onLevels: (([Float]) -> Void)?
  var onLost: (() -> Void)?
  var onBack: (() -> Void)?
  func open() async throws {}
  func begin() { position = 0 }
  func finish() async -> DictationAudio { DictationAudio(samples: sound) }
  func sound(from start: Int) -> [Float] { Array(sound[min(start, position)..<position]) }
  func close() {}
  func pause() {}

  /// Records it all, a tenth of a second at a time.
  func play() {
    while position < sound.count {
      position = min(sound.count, position + 1600)
      onLevels?([0.5])
    }
  }
}

final class NoNotifier: IPCNotifier {
  var handlers: [String: [() -> Void]] = [:]
  func post(_ name: String) { handlers[name]?.forEach { $0() } }
  func observe(_ name: String, _ handler: @escaping () -> Void) { handlers[name, default: []].append(handler) }
}

@MainActor
final class Desk {
  let suite = "owl-tests-" + UUID().uuidString
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  let tape = Tape(), ears = Ears(), editor = Editor()
  let defaults: UserDefaults, settings: AppSettings, channel: IPCChannel, results: PendingResultStore
  let session: SessionController
  var texts: [DictationResult] = [], errors: [DictationError] = [], timings: [DictationTimings] = []
  var phases: [SessionState.Phase] = []

  init(isOn: Bool = true) async {
    defaults = UserDefaults(suiteName: suite)!
    settings = AppSettings(defaults: defaults)
    settings.cleansWhileTalking = isOn
    channel = IPCChannel(defaults: defaults, notifier: NoNotifier())
    results = PendingResultStore(directory: folder)
    session = SessionController(.init(
      capture: tape, pipeline: DictationPipeline(transcriber: ears, cleaner: editor), channel: channel,
      defaults: defaults, settings: settings, results: results, canTranscribe: { true }, warmUp: {}, coolDown: {},
      voiceScores: { _ in nil }, voiceFrame: 4096, stayAwake: { {} }))
    session.onTimings = { [weak self] in self?.timings.append($0) }
    channel.observe(DictationResult.self) { [weak self] m in MainActor.assumeIsolated { self?.texts.append(m.message) } }
    channel.observe(SessionState.self) { [weak self] m in MainActor.assumeIsolated { self?.phases.append(m.message.phase) } }
    channel.observe(DictationError.self) { [weak self] m in MainActor.assumeIsolated { self?.errors.append(m.message) } }
    await session.open()
  }

  deinit {
    UserDefaults.standard.removePersistentDomain(forName: suite)
    try? FileManager.default.removeItem(at: folder)
  }

  func start(_ mode: DictationMode = .polished) -> UUID {
    let id = UUID()
    try! channel.send(StartDictation(dictation: id, language: "en", mode: mode))
    expectEqual(session.phase, .recording)
    return id
  }

  func stop(_ id: UUID, isDiscarded: Bool = false) async {
    try! channel.send(StopDictation(dictation: id, isDiscarded: isDiscarded))
    await wait { self.session.phase == .ready }
  }

  func wait(line: Int = #line, _ isDone: () -> Bool) async {
    for _ in 0..<1000 where !isDone() { try? await Task.sleep(nanoseconds: 5_000_000) }
    expect(isDone(), "it to be done in time", line: line)
  }
}

let stretches = [sentences[0] + " " + sentences[1], sentences[2] + " " + sentences[3], sentences[4]]
let cleaned = "We go home now they stay here all day long. They go all day now we stay home all day. Now we go."
let cleanedWhole = "W" + whole.dropFirst() + "."

@main
@MainActor
struct LiveChunksTests {
  static func main() async {
    // MARK: Splitting

    func cuts(_ samples: [Float]) -> (stretches: [[Float]], rest: Int) {
      var planner = StretchPlanner()
      var found: [[Float]] = []
      for start in stride(from: 0, to: samples.count, by: 1600) {
        if let stretch = planner.add(Array(samples[start..<min(start + 1600, samples.count)])) { found.append(stretch) }
      }
      return (found, samples.count - found.reduce(0) { $0 + $1.count })
    }

    await Harness.test("a recording is cut in its pauses, never in a word, and nothing is lost") {
      let (found, rest) = cuts(recording)
      expectEqual(found.map(Tones.hear), Array(stretches.prefix(2)))
      expectEqual(found.flatMap { $0 }, Array(recording.prefix(recording.count - rest)))
      expectEqual(Tones.hear(Array(recording.suffix(rest))), stretches[2])
      for stretch in found { expect(stretch.count >= 8 * 16_000, "at least 8 s, is \(stretch.count)") }
    }

    await Harness.test("a short recording, and one with no pause, are not cut") {
      expectEqual(cuts(Tones.say(sentences[0]) + Tones.silence(2)).stretches.count, 0)
      expectEqual(cuts(Tones.say(whole)).stretches.count, 0)
      expectEqual(cuts(Tones.silence(20)).stretches.count, 0)
    }

    await Harness.test("in a loud room only a clear pause counts") {
      // Noise 9 dB under the voice, then 40 dB under it.
      func noisy(_ noise: Float) -> [Float] {
        recording.enumerated().map { $1 == 0 ? ($0 % 2 == 0 ? noise : -noise) : $1 }
      }
      expectEqual(cuts(noisy(0.15)).stretches.count, 0)
      expectEqual(cuts(noisy(0.004)).stretches.count, 2)
    }

    // MARK: Joining

    await Harness.test("texts join in order, with a space only where one belongs") {
      expectEqual(LiveChunks.join(["We go.", "", "They stay."]), "We go. They stay.")
      expectEqual(LiveChunks.join(["We go.\n", "They stay."]), "We go.\nThey stay.")
      expectEqual(LiveChunks.join(["We go.", "\n\nThey stay."]), "We go.\n\nThey stay.")
      expectEqual(LiveChunks.join(["are you there", "? Yes"]), "are you there? Yes")
      expectEqual(LiveChunks.join(["今日は。", "明日も。"]), "今日は。明日も。")
      expectEqual(LiveChunks.join([]), "")
    }

    // MARK: A dictation

    await Harness.test("on: the stretches are done before the stop, and the text comes once, at the end") {
      let desk = await Desk()
      let id = desk.start()
      desk.tape.play()
      await desk.wait { desk.ears.heard.count == 2 }
      expectEqual(desk.ears.heard, Array(stretches.prefix(2)))
      expectEqual(desk.texts, [])
      expectEqual(desk.session.phase, .recording)
      await desk.stop(id)
      expectEqual(desk.ears.heard, stretches)
      expectEqual(desk.texts.map(\.text), [cleaned])
      expectEqual(desk.texts.map(\.raw), [whole])
      expectEqual(desk.texts.map(\.dictation), [id])
      expectEqual(desk.timings.first?.live, "clean up while talking: 2 stretches before stop")
      expectEqual(desk.errors, [])
    }

    await Harness.test("on, Raw: transcribed in stretches, not cleaned") {
      let desk = await Desk()
      let id = desk.start(.raw)
      desk.tape.play()
      await desk.stop(id)
      expectEqual(desk.ears.heard, stretches)
      expectEqual(desk.texts.map(\.text), [whole])
    }

    await Harness.test("off, or with the person's own server: the whole recording, after the stop") {
      for server in [false, true] {
        let desk = await Desk(isOn: server)
        if server { desk.settings.remoteCleanupURL = "http://127.0.0.1:1" }
        let id = desk.start()
        desk.tape.play()
        try await Task.sleep(nanoseconds: 50_000_000)
        expectEqual(desk.ears.heard, [])
        await desk.stop(id)
        expectEqual(desk.ears.heard, [whole])
        expectEqual(desk.texts.map(\.text), [cleanedWhole])
        expect(desk.timings.first?.live == nil)
      }
      var options = DictationOptions()
      expect(LiveChunks.applies(to: options))
      options.remoteCleanup = RemoteServer(address: "desk:1234", apiKey: "", model: "")
      expect(!LiveChunks.applies(to: options))
      options.mode = .raw  // cleanup is not used, so all of it is on the phone
      expect(LiveChunks.applies(to: options))
      options.remoteTranscription = options.remoteCleanup
      expect(!LiveChunks.applies(to: options))
    }

    await Harness.test("on, with no pause long enough: as when it is off") {
      let desk = await Desk()
      desk.tape.sound = Tones.say(sentences[0])
      let id = desk.start()
      desk.tape.play()
      await desk.stop(id)
      expectEqual(desk.texts.map(\.text), ["We go home now they."])
      expect(desk.timings.first?.live == nil)
    }

    // MARK: Falling back

    await Harness.test("a stretch that can't be transcribed, gives no words, or can't be cleaned: the whole is run") {
      for kind in 0..<3 {
        for bad in stretches {  // the first, one in the middle, the last
          let desk = await Desk()
          if kind == 2 {
            desk.editor.fails = { $0 == bad }
          } else {
            desk.ears.change = { text in
              guard text == bad else { return text }
              if kind == 0 { throw CocoaError(.fileNoSuchFile) }
              return ""
            }
          }
          let id = desk.start()
          desk.tape.play()
          await desk.stop(id)
          expectEqual(desk.ears.heard.last, whole)
          expectEqual(desk.texts.map(\.text), [cleanedWhole])
          expectEqual(desk.texts.map(\.dictation), [id])
          expectEqual(desk.timings.first?.live, "clean up while talking: failed, ran the whole")
          expectEqual(desk.errors, [])
        }
      }
    }

    await Harness.test("a stretch that hangs is late: nothing comes of it, so the whole can be run") {
      let ears = Ears()
      ears.change = { text in
        if text == stretches[1] { try await Task.sleep(nanoseconds: 60_000_000_000) }
        return text
      }
      let live = LiveChunks(
        pipeline: DictationPipeline(transcriber: ears, cleaner: Editor()), options: DictationOptions(),
        voiceScores: { _ in nil }, voiceFrame: 4096, waits: 0.1...0.2)
      for start in stride(from: 0, to: recording.count, by: 1600) {
        live.hear(Array(recording[start..<min(start + 1600, recording.count)]))
      }
      expectEqual(live.count, 2)
      let began = Date()
      let joined = await live.finish(DictationAudio(samples: recording), clock: StepClock()) { _ in }
      expect(joined == nil)
      expect(Date().timeIntervalSince(began) < 5, "it does not wait for it")
      expectEqual(live.note, "clean up while talking: late, ran the whole")
    }

    await Harness.test("a last stretch whose cleanup hangs: the whole is run, and its text comes once") {
      let desk = await Desk()
      desk.editor.before = { if $0 == stretches[2] { try await Task.sleep(nanoseconds: 60_000_000_000) } }
      let id = desk.start()
      desk.tape.play()
      await desk.wait { desk.ears.heard.count == 2 }
      try! desk.channel.send(StopDictation(dictation: id))
      for _ in 0..<4000 where desk.session.phase != .ready { try await Task.sleep(nanoseconds: 5_000_000) }
      expectEqual(desk.ears.heard, stretches + [whole])
      expectEqual(desk.texts.map(\.text), [cleanedWhole])
      expectEqual(desk.timings.first?.live, "clean up while talking: late, ran the whole")
      expectEqual(desk.phases, [.ready, .recording, .transcribing, .cleaning, .transcribing, .cleaning, .ready])
    }

    await Harness.test("a stretch stopped while the cleanup model loads: a memory warning still finds the model") {
      let editor = Editor()
      let pipeline = DictationPipeline(transcriber: Ears(), cleaner: editor)
      await pipeline.prepare(DictationOptions())
      let isLoading = Saved()
      editor.loading = {
        isLoading.texts.append("")
        try await Task.sleep(nanoseconds: 60_000_000_000)
      }
      let stretch = Task { try await pipeline.run(DictationAudio(samples: recording), options: DictationOptions()) }
      for _ in 0..<1000 where isLoading.texts.isEmpty { try await Task.sleep(nanoseconds: 5_000_000) }
      stretch.cancel()
      _ = try? await stretch.value
      expectEqual(await pipeline.memoryWarning(), .textEdit08B)
      expectEqual(editor.unloads, 1)
    }

    await Harness.test("a lone filler in the last stretch is left out, as in a whole recording") {
      for mode in DictationMode.allCases {
        let desk = await Desk()
        desk.ears.change = { $0 == stretches[2] ? "Um." : $0 }
        let id = desk.start(mode)
        desk.tape.play()
        await desk.stop(id)
        expectEqual(desk.texts.map(\.text), [mode == .raw
          ? stretches[0] + " " + stretches[1]
          : "We go home now they stay here all day long. They go all day now we stay home all day."])
      }
    }

    await Harness.test("silence after the last stretch adds nothing") {
      let desk = await Desk()
      desk.tape.sound = Tones.say(stretches[0]) + Tones.silence(3)
      let id = desk.start()
      desk.tape.play()
      await desk.stop(id)
      expectEqual(desk.ears.heard, [stretches[0]])
      expectEqual(desk.texts.map(\.text), ["We go home now they stay here all day long."])
    }

    await Harness.test("the whole transcript is saved before the last stretch is cleaned") {
      let desk = await Desk()
      let results = desk.results, saved = Saved()
      desk.editor.fails = { text in
        if text == stretches[2] { saved.texts = results.recent(now: Date().addingTimeInterval(1e6)).map(\.raw) }
        return false
      }
      let id = desk.start()
      desk.tape.play()
      await desk.stop(id)
      expectEqual(saved.texts, [whole])
    }

    // MARK: Stopping

    await Harness.test("discard stops the work: no text, nothing kept, and the next dictation is a new one") {
      let desk = await Desk()
      // It ends only when it is stopped.
      let stopped = Saved()
      desk.ears.change = { text in
        do { try await Task.sleep(nanoseconds: 60_000_000_000) } catch { stopped.texts.append(text); throw error }
        return text
      }
      let id = desk.start()
      desk.tape.play()
      await desk.wait { desk.ears.heard.count == 1 }
      await desk.stop(id, isDiscarded: true)
      await desk.wait { !stopped.texts.isEmpty }
      try await Task.sleep(nanoseconds: 50_000_000)
      expectEqual(desk.ears.heard, [stretches[0]])
      expectEqual(desk.texts, [])
      expectEqual(desk.errors, [])
      expectEqual(desk.results.recent(now: Date().addingTimeInterval(1e6)), [])
      desk.ears.change = nil
      let next = desk.start()
      desk.tape.play()
      await desk.stop(next)
      expectEqual(desk.texts.map(\.text), [cleaned])
      expectEqual(desk.texts.map(\.dictation), [next])
    }

    await Harness.test("a memory warning while recording stops the work, and the whole is run after the stop") {
      let desk = await Desk()
      let id = desk.start()
      desk.tape.sound = Array(recording.prefix(recording.count / 2))
      desk.tape.play()
      await desk.wait { desk.ears.heard.count == 1 }
      desk.session.memoryWarning()
      await desk.wait { desk.editor.unloads == 1 }
      desk.tape.sound = recording
      desk.tape.play()
      try await Task.sleep(nanoseconds: 50_000_000)
      expectEqual(desk.ears.heard, [stretches[0]])
      await desk.stop(id)
      expectEqual(desk.ears.heard, [stretches[0], whole])
      expectEqual(desk.texts.map(\.text), [cleanedWhole])
      expectEqual(desk.timings.first?.live, "clean up while talking: stopped")
    }

    Harness.finish("LiveChunksTests")
  }
}

final class Saved: @unchecked Sendable { var texts: [String] = [] }
