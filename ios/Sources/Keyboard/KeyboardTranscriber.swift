// The order of things follows Hex (https://github.com/anomalyco/hex), ios/HEXKeyboard/KeyboardParakeet.swift, commit
// 0b1583898fa540ce56d1028b6f500183b397801b, rewritten for Ribbon 1. MIT License, Copyright (c) 2026 Christopher Langton.
// See NOTICE.
import CoreML
import FluidAudio
import Foundation
import os

/// Ribbon 1 in the dictation keyboard's own process, so that the app can stay closed. It is loaded from the files the app
/// downloaded, when the keyboard appears, and stays until the process ends or iOS warns about memory. Its first load after
/// each update takes about 12 s: Apple's speech recognition gets the takes that end before it is done.
@MainActor
final class KeyboardTranscriber: TakeTranscriber {
  /// iOS makes a new view controller for each field in one process: the model outlives them.
  static let shared = KeyboardTranscriber()

  /// There is no Ribbon 1 to use now, or no room for it.
  struct Unavailable: Error {}

  /// Every load but the first is done in 0.4 s, so a take waits this long for one before Apple's speech recognition gets it.
  private static let shortLoad: TimeInterval = 1

  var onChange: (() -> Void)?

  private let loads: RibbonKillGuard
  private let runs: RibbonKillGuard
  private var loading: Task<AsrManager, Error>?
  private var voice: Task<VadManager?, Never>?
  private var isLoaded = false
  private var isFirstLoad = false
  /// Whether Apple's speech recognition can stand in for Ribbon 1; nil until it is known.
  private var hasStandIn: Bool?
  /// Takes in a row that it gave no text for, or none it was sure of. One can be noise; after two it does not count.
  private var misses = 0
  /// The language that was looked up for.
  private var standInLanguage: String?
  /// Apple's speech recognition gave no text for a take, so the take waits for Ribbon 1.
  private var needsRibbon = false
  /// It did not load, or hung, in this process.
  private var hasFailed = false
  private var isTranscribing = false
  /// Ribbon 1 itself is at work on a take, not only waited for.
  private var isRunning = false
  /// Only what runs in a keyboard on screen is marked for the kill guard.
  private var isOnScreen = false
  private var dropsWhenDone = false
  private var warnedAt = Date.distantPast
  /// Only for a test build (docs/device-testing.md). Never the text.
  private let log = TestInput.isTestBuild ? Logger(subsystem: "OpenWhisprLocal", category: "speech") : nil

  private init() {
    let defaults = AppGroup.defaults ?? .standard
    let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
    loads = RibbonKillGuard(.load, defaults: defaults, build: build)
    runs = RibbonKillGuard(.transcription, defaults: defaults, build: build)
    loads.noteLaunch()
    runs.noteLaunch()
  }

  // MARK: - The files

  private static var models: URL? { AppGroup.folder?.appendingPathComponent("Models", isDirectory: true) }
  private static var folder: URL? { models?.appendingPathComponent("openwhispr-ribbon-1", isDirectory: true) }

  /// As the app has it (`ModelFiles.checkRibbon`). Damaged files are for the app to say something about.
  private static var hasRibbon: Bool {
    guard let folder, FileManager.default.fileExists(atPath: folder.appendingPathComponent(".unpacked").path) else { return false }
    return RibbonFiles.missing(
      in: folder,
      models: [
        ModelNames.ASR.preprocessorFile, ModelNames.ASR.encoderFile, ModelNames.ASR.decoderFile, ModelNames.ASR.jointV3File,
      ], vocabulary: ModelNames.ASR.vocabularyFile).isEmpty
  }

  /// The keyboard has a cache of its own, so its first load is slow although the app has had one.
  private static let firstLoad = folder.map {
    RibbonFirstLoad(
      note: URL.cachesDirectory.appendingPathComponent("ribbon-1-loaded"), unpackedMark: $0.appendingPathComponent(".unpacked"),
      system: ProcessInfo.processInfo.operatingSystemVersionString + ", "
        + (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""))
  }

  // MARK: - Loading

  private var hasRoom: Bool {
    KeyboardRibbonBudget.allowsLoad(
      footprint: Int(MemoryProbe.footprintBytes()), available: Int(MemoryProbe.availableBytes()))
  }

  /// Why Ribbon 1 can't do a take now, or, with `isAhead`, should not be loaded before one.
  func ribbonProblem(isAhead: Bool = false) -> KeyboardDictation.RibbonProblem? {
    let forced = TestInput.keyboardProblem.flatMap(KeyboardDictation.RibbonProblem.init)
    return KeyboardDictation.RibbonState(
      // Before the A14 Ribbon 1 runs on the CPU, where it takes more than a keyboard may have.
      isHere: RibbonUnits.current == .neuralEngine && Self.hasRibbon && forced != .notHere,
      hasFailed: hasFailed || forced == .didNotLoad,
      isSetAside: loads.isSetAside || runs.isSetAside || forced == .setAside,
      isLoading: loading != nil,
      sinceWarning: forced == .memoryWarning ? 0 : Date().timeIntervalSince(warnedAt),
      hasRoom: hasRoom && forced != .noRoom
    ).problem(isAhead: isAhead)
  }

  /// A load is under way. Core ML takes memory of its own for that, for a while.
  var isLoading: Bool { loading != nil && !isLoaded }

  /// Until it is known whether it can, Apple's speech recognition counts: a take that gets no text stays in Recent.
  var appleHears: Bool { hasStandIn != false && misses < 2 }

  var canTranscribe: Bool { appleHears || ribbonProblem() == nil }

  /// The person has to wait for the first load.
  var isGettingReady: Bool { loading != nil && !isLoaded && isFirstLoad && (!appleHears || needsRibbon) }

  func load() {
    followLanguage()
    guard loading == nil, ribbonProblem(isAhead: true) == nil else { return }
    beginLoad()
  }

  @discardableResult
  private func beginLoad() -> Task<AsrManager, Error>? {
    guard let folder = Self.folder else { return nil }
    isFirstLoad = Self.firstLoad?.isDone == false
    if isOnScreen { loads.begin() }
    let start = Date()
    let task = Task.detached(priority: .userInitiated) {
      if TestInput.keyboardRibbonIsSlow { try await Task.sleep(nanoseconds: 600_000_000_000) }
      return try await RibbonLoader.manager(from: folder)
    }
    loading = task
    onChange?()
    Task {
      let result = await task.result
      guard loading == task else {  // let go of meanwhile
        if loading == nil { loads.end(worked: false) }
        if case .success(let manager) = result { await manager.cleanup() }
        return
      }
      switch result {
      case .success:
        loads.end(worked: true)
        isLoaded = true
        Self.firstLoad?.done()
        note(String(format: "Ribbon 1 loaded in %.2f s", -start.timeIntervalSinceNow))
      case .failure(let error):
        loads.end(worked: false)
        loading = nil
        hasFailed = true
        note("Ribbon 1 did not load: \(error)")
      }
      onChange?()
    }
    return task
  }

  // MARK: - Apple's speech recognition, while there is no Ribbon 1

  /// The person may have picked another language.
  func followLanguage() {
    if standInLanguage != AppSettings.shared.language { lookForStandIn() }
  }

  private func lookForStandIn() {
    let language = AppSettings.shared.language
    if standInLanguage != language { hasStandIn = nil }
    standInLanguage = language
    misses = 0
    Task {
      var has = false
      if #available(iOS 26.0, *), !TestInput.keyboardHasNoApple { has = await KeyboardAppleSpeech.locale(for: language) != nil }
      guard language == standInLanguage, has != hasStandIn else { return }
      hasStandIn = has
      onChange?()
    }
  }

  /// The words as Apple's speech recognition hears them; nil when Ribbon 1 has to do it.
  private func standInText(of audio: DictationAudio, language: String) async -> String? {
    guard #available(iOS 26.0, *), !TestInput.keyboardHasNoApple, let locale = await KeyboardAppleSpeech.locale(for: language) else { return nil }
    let start = Date()
    do {
      let heard = try await withDeadline(SpeechLimits().voice(for: audio), step: 1) {
        try await KeyboardAppleSpeech.transcript(of: audio, in: locale)
      }
      note(String(
        format: "Apple transcribed %.1f s in %.2f s, sure: %.2f, Ribbon 1 loaded: ", audio.duration,
        -start.timeIntervalSinceNow, heard.confidence ?? -1) + "\(isLoaded)")
      // Whether nobody spoke is for Ribbon 1 and its voice detector to say, and so is speech in another language.
      if !heard.text.isEmpty, (heard.confidence ?? 1) >= KeyboardAppleSpeech.sureEnough {
        misses = 0
        return heard.text
      }
      if !heard.text.isEmpty { misses += 1 }
    } catch {
      note("no text from Apple: \(error)")
      misses += 1
    }
    return nil
  }

  /// FluidAudio's voice detector, about 1 MB, for the speech gate. Without it the sound level decides.
  private func voiceDetector() async -> VadManager? {
    if let voice { return await voice.value }
    guard let file = Self.models?.appendingPathComponent(ModelNames.VAD.sileroVadFile, isDirectory: true),
      FileManager.default.fileExists(atPath: file.appendingPathComponent("coremldata.bin").path)
    else { return nil }
    let task = Task.detached(priority: .userInitiated) { () -> VadManager? in
      let configuration = MLModelConfiguration()
      configuration.computeUnits = VadConfig.default.computeUnits
      // Never the plain VadManager(): that one downloads the model by itself.
      guard let model = try? MLModel(contentsOf: file, configuration: configuration) else { return nil }
      return VadManager(vadModel: model)
    }
    voice = task
    return await task.value
  }

  private func speech(in audio: DictationAudio, limits: SpeechLimits) async -> SpeechGate.Verdict {
    var scores: [Float]?
    if let detector = await voiceDetector() {
      scores = try? await withDeadline(limits.voice(for: audio), step: 1) {
        try await detector.process(audio.samples).map(\.probability)
      }
    }
    return SpeechGate.check(audio, scores: scores, frameSamples: VadManager.chunkSize)
  }

  // MARK: - Transcribing

  func text(of audio: DictationAudio, language: String) async throws -> String {
    // One at a time: a keyboard that was hidden may still be at one whose text nobody takes any more.
    while isTranscribing { try await Task.sleep(nanoseconds: 100_000_000) }
    isTranscribing = true
    defer {
      isTranscribing = false
      needsRibbon = false
      if dropsWhenDone { drop() }
    }
    if !isLoaded {
      let load = loading ?? (ribbonProblem(isAhead: true) == nil ? beginLoad() : nil)
      var isReady = false
      if let load, !isFirstLoad { isReady = (try? await withDeadline(Self.shortLoad) { try await load.value }) != nil }
      if !isReady, let text = await standInText(of: audio, language: language) { return text }
      needsRibbon = true  // so the keyboard says what the person waits for
      onChange?()
    }
    // Someone waits for it now, so a memory warning from before does not count, only the room there is.
    let limits = SpeechLimits(), start = Date()
    guard ribbonProblem() == nil, let task = loading ?? beginLoad() else {
      // Apple's speech recognition says nothing about silence. What was said stays in Recent.
      guard case .transcribe = await speech(in: audio, limits: limits) else { return "" }
      throw Unavailable()
    }
    do {
      // Counted in steps: iOS may suspend a hidden keyboard in the middle.
      let manager = try await withDeadline(limits.load, step: 1) { try await task.value }
      let ready = Date()
      guard KeyboardRibbonBudget.allowsTranscription(available: Int(MemoryProbe.availableBytes()), seconds: audio.duration)
      else {
        note(String(format: "no room for %.0f s", audio.duration))
        throw Unavailable()
      }
      isRunning = true
      if isOnScreen { runs.begin() }
      var worked = false
      defer {
        isRunning = false
        runs.end(worked: worked)
      }

      guard case .transcribe(let speech) = await speech(in: audio, limits: limits) else {
        worked = true
        return ""
      }
      // A language Ribbon 1 does not know is left for it to detect.
      let hint = DictationLanguage.transcriptionCode(for: language).flatMap(Language.init(rawValue:))
      let text = try await withDeadline(limits.transcription(for: speech, isReady: true), step: 1) {
        var state = TdtDecoderState.make(decoderLayers: AsrModelVersion.v3.decoderLayers)
        return try await manager.transcribe(speech.samples, decoderState: &state, language: hint).text
      }
      worked = true
      note(String(
        format: "transcribed %.1f s in %.2f s, after %.2f s for the load", audio.duration, -ready.timeIntervalSinceNow,
        ready.timeIntervalSince(start)))
      return text
    } catch {
      note("no text: \(error)")
      // What hangs keeps its memory. The app does it from here on.
      if error is DeadlineExceeded {
        hasFailed = true
        drop()
      }
      throw error
    }
  }

  // MARK: - Memory, and the keyboard coming and going

  /// iOS warned about memory. A transcription that is running keeps the model until it ends.
  func memoryWarning() {
    // Nothing of it is there while Text Edit works: it has to come back after that.
    guard loading != nil || isTranscribing else { return }
    warnedAt = Date()
    note("memory warning")
    if isTranscribing { dropsWhenDone = true } else { drop() }
  }

  /// Gives its memory to Text Edit, which works while this does not. `load` brings it back in 0.3 s.
  func rest() async {
    guard isLoaded, !isTranscribing, let old = loading else { return }
    loading = nil
    isLoaded = false
    voice = nil
    if let manager = try? await old.value { await manager.cleanup() }
    note("Ribbon 1 let go of")
  }

  private func drop() {
    dropsWhenDone = false
    let old = loading, wasLoaded = isLoaded
    loading = nil
    isLoaded = false
    voice = nil
    old?.cancel()
    if wasLoaded { Task { if let manager = try? await old?.value { await manager.cleanup() } } }
    onChange?()
  }

  func appear() {
    isOnScreen = true
    lookForStandIn()  // the files may have come, or gone
    if loading != nil, !isLoaded { loads.begin() }
    if isRunning { runs.begin() }
  }

  func disappear() {
    isOnScreen = false
    loads.pause()
    runs.pause()
  }

  func note(_ text: String) {
    guard let log else { return }
    let megabytes = { (bytes: UInt64) in Double(bytes) / 1_048_576 }
    let memory = String(
      format: "memory %.0f MB, free %.0f MB", megabytes(MemoryProbe.footprintBytes()), megabytes(MemoryProbe.availableBytes()))
    log.notice("\(text, privacy: .public), \(memory, privacy: .public)")
  }
}
