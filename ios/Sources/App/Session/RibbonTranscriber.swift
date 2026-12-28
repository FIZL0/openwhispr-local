// Loading follows OpenWhispr, openwhispr-mobile/modules/parakeet-asr/ios/ParakeetASRModule.swift (commit 41454d8):
// `prepare`, `transcribe` and `loadModelsOffline`. MIT License, Copyright (c) 2026 Gizmo Labs Inc. See NOTICE.
import CoreML
import FluidAudio
import Foundation

/// Ribbon 1 through FluidAudio, and FluidAudio's voice detector for the speech gate. Both are loaded once per session,
/// only ever from files already on the phone, and dropped when it ends.
actor RibbonTranscriber: LocalTranscriber {
  /// Shared by dictation and meeting mode, so that Ribbon 1 is never in memory twice.
  static let shared = RibbonTranscriber()

  /// Who needs the models now. The last one to release them unloads them.
  private var holders: Set<String> = []
  private var loading: Task<AsrManager, Error>?
  private var voice: Task<VadManager?, Never>?
  private var residency = ModelResidency()
  /// Goes up when the models are given up on: what still hangs in the ones before no longer counts.
  private var generation = 0

  nonisolated var isReady: Bool { isLoaded.value }

  /// Whether Ribbon 1 is loaded, for the memory budget; read from other threads.
  nonisolated let isLoaded = Flag()

  /// Its load is running: a memory warning lets that end.
  var isLoading: Bool { loading != nil && !isLoaded.value }

  static let firstLoad = RibbonFirstLoad(
    note: URL.cachesDirectory.appendingPathComponent("ribbon-1-loaded"), unpackedMark: ModelFiles.ribbonMark,
    system: ProcessInfo.processInfo.operatingSystemVersionString + ", "
      + (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""))

  /// Not now: iOS has just warned about memory, or there is too little of it.
  struct NoRoom: Error {}

  /// Loads Ribbon 1 ahead of its use. Throws `NoRoom` when that has to wait; `transcribe` then loads it.
  func load() async throws {
    if loading == nil {
      guard !residency.isCoolingDown(now: Date()), MemoryBudget.allowsRibbonNow else { throw NoRoom() }
    }
    _ = try await manager()
  }

  /// The slow first load after a download, then lets go of Ribbon 1 unless someone else needs it by then. Whoever asks
  /// for it meanwhile gets this same load. Throws `NoRoom` when it has to wait.
  func getReady() async throws {
    let owner = "getting ready"
    hold(owner)
    // Still the model of an earlier download, deleted since. In use, it stays until the next try.
    if isLoaded.value, !Self.firstLoad.isDone, !residency.isInUse { await unloadSpeech() }
    let mine = generation
    residency.useBegan()  // a memory warning waits for the end: a load can't be stopped, and a second one would add to it
    let result: Result<Void, Error>
    do { result = .success(try await load()) } catch { result = .failure(error) }
    if mine == generation, residency.useEnded() { await unloadSpeech() }
    await release(owner)
    try result.get()
  }

  /// Loads the voice detector ahead of its use, for a session that is on. False when it is not there, or has to wait
  /// for memory; the speech gate then loads it. It is about 1 MB, so the budget's margin is room enough.
  func loadVoiceDetector() async -> Bool {
    guard !holders.isEmpty, !residency.isCoolingDown(now: Date()), MemoryProbe.availableBytes() >= MemoryBudget.margin
    else { return false }
    return await voiceDetector() != nil
  }

  /// Loads Ribbon 1 again when a memory warning has dropped it and someone still needs it.
  func reload() async throws {
    guard loading == nil, !holders.isEmpty else { return }
    try await load()
  }

  /// iOS warned about memory. A transcription that is running keeps Ribbon 1 until it ends.
  func memoryWarning() async {
    if residency.memoryWarning(now: Date()) { await unloadSpeech() }
  }

  func hold(_ owner: String) { holders.insert(owner) }

  func release(_ owner: String) async {
    guard holders.remove(owner) != nil, holders.isEmpty else { return }
    voice = nil
    await unloadSpeech()
  }

  /// Lets go of Ribbon 1 without waiting for it. What hangs in it keeps its memory until it ends, if it does.
  func giveUp() {
    generation += 1
    loading = nil
    isLoaded.value = false
    residency.forgetUses()
  }

  /// The same for the voice detector.
  func giveUpVoiceDetector() { voice = nil }

  private func unloadSpeech() async {
    let old = loading
    loading = nil
    isLoaded.value = false
    if let manager = try? await old?.value { await manager.cleanup() }
  }

  func transcribe(_ audio: DictationAudio, language: String) async throws -> String {
    try await hear(audio, language: language).text
  }

  /// The transcript with the time of each token.
  func hear(_ audio: DictationAudio, language: String) async throws -> ASRResult {
    residency.useBegan()
    let mine = generation
    await TestInput.hangIfAsked()
    let result: Result<ASRResult, Error>
    do { result = .success(try await hearTwice(audio, language: language)) } catch { result = .failure(error) }
    if mine == generation, residency.useEnded() { await unloadSpeech() }
    return try result.get()
  }

  private func hearTwice(_ audio: DictationAudio, language: String) async throws -> ASRResult {
    // A language Ribbon 1 does not know is left for it to detect.
    let mine = generation
    let hint = DictationLanguage.transcriptionCode(for: language).flatMap(Language.init(rawValue:))
    do { return try await transcribe(audio, hint) } catch let error where !(error is NoSpeechModel || error is CancellationError) {
      if Task.isCancelled { throw error }  // nobody waits for it any more
      // Once more with the model loaded afresh, before the person's words are given up.
      if mine == generation { await unloadSpeech() }
      return try await transcribe(audio, hint)
    }
  }

  private func transcribe(_ audio: DictationAudio, _ hint: Language?) async throws -> ASRResult {
    let manager = try await manager()
    var state = TdtDecoderState.make(decoderLayers: AsrModelVersion.v3.decoderLayers)
    return try await manager.transcribe(audio.samples, decoderState: &state, language: hint)
  }

  /// One score for each `VadManager.chunkSize` samples; nil without the voice model.
  func voiceScores(_ audio: DictationAudio) async -> [Float]? {
    guard let detector = await voiceDetector() else { return nil }
    return try? await detector.process(audio.samples).map(\.probability)
  }

  private func manager() async throws -> AsrManager {
    if let loading { return try await loading.value }
    guard ModelFiles.hasRibbon, ModelFiles.checkRibbon() else { throw NoSpeechModel() }
    let task = Task.detached(priority: .userInitiated) {
      let models = try Self.loadOffline(from: ModelFiles.ribbon)
      // Ribbon 1 is a v3 model with a vocabulary of its own; its blank ID comes right after it.
      let blank = (models.vocabulary.keys.max() ?? -1) + 1
      let manager = AsrManager(config: ASRConfig(
        // One stretch of a long recording at a time: FluidAudio's four at once take more memory.
        tdtConfig: TdtConfig(blankId: blank), parallelChunkConcurrency: 1))
      try await manager.loadModels(models)
      return manager
    }
    loading = task
    do {
      let manager = try await task.value
      if loading == task { isLoaded.value = true }
      if !Self.firstLoad.isDone {
        Self.firstLoad.done()
        Task { @MainActor in RibbonReadiness.shared.didLoad() }
      }
      return manager
    } catch {
      if loading == task { loading = nil }  // the next dictation tries again
      throw error
    }
  }

  private func voiceDetector() async -> VadManager? {
    if let voice { return await voice.value }
    // Looked for again each time while it is missing: the person may be downloading it.
    guard ModelFiles.hasVoiceDetector else { return nil }
    let task = Task.detached(priority: .userInitiated) { () -> VadManager? in
      let configuration = MLModelConfiguration()
      configuration.computeUnits = VadConfig.default.computeUnits
      // Never the plain VadManager(): that one downloads the model by itself.
      guard let model = try? MLModel(contentsOf: ModelFiles.voiceDetector, configuration: configuration) else { return nil }
      return VadManager(vadModel: model)
    }
    voice = task
    return await task.value
  }

  private static func loadOffline(from folder: URL) throws -> AsrModels {
    func load(_ name: String, _ units: MLComputeUnits) throws -> MLModel {
      let configuration = AsrModels.defaultConfiguration()
      configuration.computeUnits = units
      return try MLModel(contentsOf: folder.appendingPathComponent(name), configuration: configuration)
    }
    let units: MLComputeUnits = RibbonUnits.current == .cpuOnly ? .cpuOnly : .cpuAndNeuralEngine
    let json = try JSONSerialization.jsonObject(
      with: Data(contentsOf: folder.appendingPathComponent(ModelNames.ASR.vocabularyFile)))
    guard let words = json as? [String: String] else { throw CocoaError(.fileReadCorruptFile) }
    var vocabulary: [Int: String] = [:]
    for (id, word) in words { if let id = Int(id) { vocabulary[id] = word } }
    return AsrModels(
      encoder: try load(ModelNames.ASR.encoderFile, units),
      preprocessor: try load(ModelNames.ASR.preprocessorFile, .cpuOnly),
      decoder: try load(ModelNames.ASR.decoderFile, units),
      joint: try load(ModelNames.ASR.jointV3File, units),
      configuration: AsrModels.defaultConfiguration(), vocabulary: vocabulary, version: .v3)
  }
}

extension MemoryBudget {
  /// From iOS 27 on.
  private static var countsNeuralEngine: Bool {
    if #available(iOS 27.0, *) { return true }
    return false
  }

  /// Whether this model fits beside Ribbon 1 now, on this phone.
  static func allowsNow(_ model: CleanupModel) -> Bool {
    allows(
      model, available: MemoryProbe.availableBytes(), ribbonLoaded: RibbonTranscriber.shared.isLoaded.value,
      countsNeuralEngine: countsNeuralEngine, ribbonOnCPU: RibbonUnits.current == .cpuOnly)
  }

  static var allowsRibbonNow: Bool {
    allowsRibbon(
      available: MemoryProbe.availableBytes(), countsNeuralEngine: countsNeuralEngine,
      onCPU: RibbonUnits.current == .cpuOnly)
  }
}

/// A yes or no that several threads read and write.
final class Flag: @unchecked Sendable {
  private let lock = NSLock()
  private var stored = false
  var value: Bool {
    get { lock.lock(); defer { lock.unlock() }; return stored }
    set { lock.lock(); stored = newValue; lock.unlock() }
  }
}
