// The set-up of FluidAudio's offline pipeline follows OpenWhispr, openwhispr-mobile/modules/speaker-diarization/ios/
// SpeakerDiarizationModule.swift (commit 41454d8). MIT License, Copyright (c) 2026 Gizmo Labs Inc. See NOTICE.
import CoreML
import FluidAudio
import Foundation

/// Finds out who speaks when in a recording, from the voices alone. How many there are it works out by itself: told a
/// number, it cuts one voice in two when somebody never spoke.
enum SpeakerFinder {
  static func find(in recording: URL) async throws -> MeetingSpeakers {
    TestInput.blockIfAsked(.speakers)
    var config = OfflineDiarizerConfig.default
    // One speaker at every moment: each word goes to one.
    config.postProcessing.exclusiveSegments = true
    let manager = OfflineDiarizerManager(config: config)
    // Never `prepareModels` or `OfflineDiarizerModels.load`: those download what is missing by themselves.
    manager.initialize(models: try load(from: ModelFiles.speakers))
    do {
      // The 16 kHz recording is read from the file as it goes, so a long one does not fill the memory.
      let result = try await manager.process(recording)
      return MeetingSpeakers(voices: result.segments.map {
        ($0.speakerId, TimeInterval($0.startTimeSeconds), TimeInterval($0.endTimeSeconds))
      })
    } catch OfflineDiarizationError.noSpeechDetected {
      return MeetingSpeakers(turns: [])
    }
  }

  private static func load(from folder: URL) throws -> OfflineDiarizerModels {
    let start = Date()
    func model(_ name: String, _ units: MLComputeUnits) throws -> MLModel {
      let configuration = MLModelConfiguration()
      configuration.computeUnits = units
      return try MLModel(contentsOf: folder.appendingPathComponent(name), configuration: configuration)
    }
    typealias Names = ModelNames.OfflineDiarizer
    // Not the GPU: iOS refuses that to an app in the background.
    return OfflineDiarizerModels(
      segmentationModel: try model(Names.segmentationPath, .cpuAndNeuralEngine),
      fbankModel: try model(Names.fbankPath, .cpuOnly),
      embeddingModel: try model(Names.embeddingPath, .cpuAndNeuralEngine),
      pldaRhoModel: try model(Names.pldaRhoPath, .cpuAndNeuralEngine),
      pldaPsi: try psi(folder.appendingPathComponent(Names.pldaParameters)),
      compilationDuration: -start.timeIntervalSinceNow)
  }

  private struct Parameters: Decodable {
    struct Tensor: Decodable { let data_base64: String }
    let tensors: [String: Tensor]
  }

  /// The one tensor of the parameters that FluidAudio needs beside its models.
  private static func psi(_ file: URL) throws -> [Double] {
    let parameters = try JSONDecoder().decode(Parameters.self, from: Data(contentsOf: file))
    guard let text = parameters.tensors["psi"]?.data_base64,
      let data = Data(base64Encoded: text, options: .ignoreUnknownCharacters), data.count >= 4
    else { throw CocoaError(.fileReadCorruptFile) }
    return data.withUnsafeBytes { bytes in
      (0..<bytes.count / 4).map {
        Double(Float(bitPattern: UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: $0 * 4, as: UInt32.self))))
      }
    }
  }
}
