import CoreML
import FluidAudio
import Foundation

/// Spike (R4a): Ribbon 1 loaded in the app exactly as the keyboard loads it.
enum SpikeRibbon {
  static func load() async throws -> AsrManager {
    let folder = SpikeModels.model("openwhispr-ribbon-1")
    func load(_ name: String, _ units: MLComputeUnits) throws -> MLModel {
      let configuration = AsrModels.defaultConfiguration()
      configuration.computeUnits = units
      return try MLModel(contentsOf: folder.appendingPathComponent(name), configuration: configuration)
    }
    let json = try JSONSerialization.jsonObject(with: Data(contentsOf: folder.appendingPathComponent(ModelNames.ASR.vocabularyFile)))
    var vocabulary: [Int: String] = [:]
    for (id, word) in json as! [String: String] { if let id = Int(id) { vocabulary[id] = word } }
    let models = AsrModels(
      encoder: try load(ModelNames.ASR.encoderFile, .cpuAndNeuralEngine),
      preprocessor: try load(ModelNames.ASR.preprocessorFile, .cpuOnly),
      decoder: try load(ModelNames.ASR.decoderFile, .cpuAndNeuralEngine),
      joint: try load(ModelNames.ASR.jointV3File, .cpuAndNeuralEngine),
      configuration: AsrModels.defaultConfiguration(), vocabulary: vocabulary, version: .v3)
    let blank = (vocabulary.keys.max() ?? -1) + 1
    let manager = AsrManager(config: ASRConfig(tdtConfig: TdtConfig(blankId: blank), parallelChunkConcurrency: 1))
    try await manager.loadModels(models)
    return manager
  }
}
