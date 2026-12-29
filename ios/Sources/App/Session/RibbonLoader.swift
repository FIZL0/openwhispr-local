// Loading follows OpenWhispr, openwhispr-mobile/modules/parakeet-asr/ios/ParakeetASRModule.swift (commit 41454d8):
// `prepare` and `loadModelsOffline`. MIT License, Copyright (c) 2026 Gizmo Labs Inc. See NOTICE.
import CoreML
import FluidAudio
import Foundation

/// Loads Ribbon 1 from the files on the phone. The app and the dictation keyboard both load it with this.
enum RibbonLoader {
  /// A cancelled load ends before its next model: one that Core ML is working on can't be stopped.
  static func manager(from folder: URL) async throws -> AsrManager {
    let models = try offline(from: folder)
    // Ribbon 1 is a v3 model with a vocabulary of its own; its blank ID comes right after it.
    let blank = (models.vocabulary.keys.max() ?? -1) + 1
    let manager = AsrManager(config: ASRConfig(
      // One stretch of a long recording at a time: FluidAudio's four at once take more memory.
      tdtConfig: TdtConfig(blankId: blank), parallelChunkConcurrency: 1))
    try await manager.loadModels(models)
    return manager
  }

  private static func offline(from folder: URL) throws -> AsrModels {
    func load(_ name: String, _ units: MLComputeUnits) throws -> MLModel {
      try Task.checkCancellation()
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
