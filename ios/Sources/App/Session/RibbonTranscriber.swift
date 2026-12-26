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

  /// Whether Ribbon 1 is loaded, for the memory budget; read from other threads.
  nonisolated let isLoaded = Flag()

  func load() async throws { _ = try await manager() }

  func hold(_ owner: String) { holders.insert(owner) }

  func release(_ owner: String) async {
    guard holders.remove(owner) != nil, holders.isEmpty else { return }
    voice = nil
    await unloadSpeech()
  }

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
    // A language Ribbon 1 does not know is left for it to detect.
    let hint = DictationLanguage.transcriptionCode(for: language).flatMap(Language.init(rawValue:))
    do { return try await transcribe(audio, hint) } catch let error where !(error is NoSpeechModel || error is CancellationError) {
      // Once more with the model loaded afresh, before the person's words are given up.
      await unloadSpeech()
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
    guard ModelFiles.hasRibbon else { throw NoSpeechModel() }
    let task = Task.detached(priority: .userInitiated) {
      let models = try Self.loadOffline(from: ModelFiles.ribbon)
      // Ribbon 1 is a v3 model with a vocabulary of its own; its blank ID comes right after it.
      let blank = (models.vocabulary.keys.max() ?? -1) + 1
      let manager = AsrManager(config: ASRConfig(tdtConfig: TdtConfig(blankId: blank)))
      try await manager.loadModels(models)
      return manager
    }
    loading = task
    do {
      let manager = try await task.value
      if loading == task { isLoaded.value = true }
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
    let json = try JSONSerialization.jsonObject(
      with: Data(contentsOf: folder.appendingPathComponent(ModelNames.ASR.vocabularyFile)))
    guard let words = json as? [String: String] else { throw CocoaError(.fileReadCorruptFile) }
    var vocabulary: [Int: String] = [:]
    for (id, word) in words { if let id = Int(id) { vocabulary[id] = word } }
    return AsrModels(
      encoder: try load(ModelNames.ASR.encoderFile, .cpuAndNeuralEngine),
      preprocessor: try load(ModelNames.ASR.preprocessorFile, .cpuOnly),
      decoder: try load(ModelNames.ASR.decoderFile, .cpuAndNeuralEngine),
      joint: try load(ModelNames.ASR.jointV3File, .cpuAndNeuralEngine),
      configuration: AsrModels.defaultConfiguration(), vocabulary: vocabulary, version: .v3)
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
