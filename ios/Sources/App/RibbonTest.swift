import AVFoundation
import CoreML
import FluidAudio
import Foundation

/// "Test Ribbon": downloads OpenWhispr's Ribbon 1 Core ML build, unpacks it, loads it through FluidAudio on the
/// Neural Engine and transcribes the bundled sample, logging load time, speed and memory. Loading follows upstream's
/// ParakeetASRModule (offline MLModel loads, Ribbon 1 as v3 with its blank ID after the vocabulary).
enum RibbonTest {
  static let url = URL(string:
    "https://huggingface.co/OpenWhispr/ribbon-1/resolve/ba14e13d579ab6c5966abcd178a82bf4487cad90/coreml/openwhispr-ribbon-1-coreml.zip")!
  static let sha256 = "7b543746c1877056b2f9e1ea4c89febb7f68a75bd50ed5211d57f68bd212ba72"
  static let bytes: Int64 = 556_001_729
  static let archiveRoot = "openwhispr-ribbon-1-coreml"
  static let entries = [ModelNames.ASR.preprocessorFile, ModelNames.ASR.encoderFile, ModelNames.ASR.decoderFile,
                        ModelNames.ASR.jointV3File, ModelNames.ASR.vocabularyFile]
  /// The bundled sample: FluidAudio's own test recording (Apache-2.0, see NOTICE), 16.9 s of English speech.
  static let sample = "ribbon-sample.wav"

  /// The one FluidAudio symbol the app calls at launch, to prove the library links.
  static var linkCheck: String { "FluidAudio ASR files: \(entries.count), encoder \(ModelNames.ASR.encoderFile)" }

  static func run(log: SpikeLog) async {
    do {
      let dir = Spike.modelsDir.appendingPathComponent("openwhispr-ribbon-1", isDirectory: true)
      // Written only after a whole unpack, so one cut off partway (the entries are folders) is done again.
      let unpacked = dir.appendingPathComponent(".unpacked")
      if !FileManager.default.fileExists(atPath: unpacked.path) {
        let zip = Spike.modelsDir.appendingPathComponent("openwhispr-ribbon-1-coreml.zip")
        let t0 = CFAbsoluteTimeGetCurrent()
        _ = try await ModelDownload.fetch(url, to: zip, expectedBytes: bytes) { p in
          Task { @MainActor in log.progress = p }
        }
        await MainActor.run { log.progress = "Unpacking Ribbon 1…" }
        try? FileManager.default.removeItem(at: dir)
        try await Task.detached(priority: .userInitiated) {
          try ZipArchiveExtractor.extract(zipURL: zip, to: dir, expectedSha256: sha256, archiveRoot: archiveRoot)
        }.value
        guard entries.allSatisfy({ FileManager.default.fileExists(atPath: dir.appendingPathComponent($0).path) }) else {
          throw NSError(domain: "Spike", code: 11, userInfo: [NSLocalizedDescriptionKey: "the Ribbon zip lacks a model file"])
        }
        FileManager.default.createFile(atPath: unpacked.path, contents: Data())
        try? FileManager.default.removeItem(at: zip)
        await log.add("Ribbon 1 ready (\(Spike.seconds(since: t0)) to download and unpack)")
      }
      guard let wav = Bundle.main.url(forResource: sample, withExtension: nil) else {
        throw NSError(domain: "Spike", code: 10, userInfo: [NSLocalizedDescriptionKey: "\(sample) is not in the app"])
      }
      await log.add(Spike.memoryLine("before load"))
      await MainActor.run { log.progress = "Loading Ribbon 1 (the first load compiles for the Neural Engine)…" }
      let sampler = PeakSampler()
      sampler.start()
      let tLoad = CFAbsoluteTimeGetCurrent()
      let models = try await Task.detached(priority: .userInitiated) { try loadOffline(from: dir) }.value
      let blankId = (models.vocabulary.keys.max() ?? -1) + 1
      let manager = AsrManager(config: ASRConfig(tdtConfig: TdtConfig(blankId: blankId), parallelChunkConcurrency: 1))
      try await manager.loadModels(models)
      await log.add("load: \(Spike.seconds(since: tLoad)), blank ID \(blankId)")
      await log.add(Spike.memoryLine("after load"))

      await MainActor.run { log.progress = "Transcribing the sample…" }
      let audioSeconds = (try? AVAudioFile(forReading: wav)).map { Double($0.length) / $0.processingFormat.sampleRate } ?? 0
      for pass in 1...2 {
        var state = TdtDecoderState.make(decoderLayers: AsrModelVersion.v3.decoderLayers)
        let tRun = CFAbsoluteTimeGetCurrent()
        let result = try await manager.transcribe(wav, decoderState: &state, language: nil)
        let wall = CFAbsoluteTimeGetCurrent() - tRun
        await log.add(String(format: "pass %d: %.1f s of audio in %.2f s (%.0fx real time)", pass, audioSeconds, wall,
                             audioSeconds / max(wall, 1e-6)))
        if pass == 1 { await log.add("text: \(result.text)") }
      }
      let mem = sampler.stop()
      await log.add("peak footprint \(Spike.mb(mem.peak)), lowest headroom \(Spike.mb(mem.minAvailable))")
      await manager.cleanup()
    } catch {
      await log.add("Test Ribbon FAILED: \(error.localizedDescription)")
    }
  }

  private static func loadOffline(from dir: URL) throws -> AsrModels {
    func load(_ name: String, _ units: MLComputeUnits) throws -> MLModel {
      let config = AsrModels.defaultConfiguration()
      config.computeUnits = units
      return try MLModel(contentsOf: dir.appendingPathComponent(name), configuration: config)
    }
    let units: MLComputeUnits = RibbonUnits.current == .cpuOnly ? .cpuOnly : .cpuAndNeuralEngine
    let json = try JSONSerialization.jsonObject(with: Data(contentsOf: dir.appendingPathComponent(ModelNames.ASR.vocabularyFile)))
    guard let raw = json as? [String: String] else { throw CocoaError(.fileReadCorruptFile) }
    var vocabulary: [Int: String] = [:]
    for (k, v) in raw { if let id = Int(k) { vocabulary[id] = v } }
    return AsrModels(
      encoder: try load(ModelNames.ASR.encoderFile, units),
      preprocessor: try load(ModelNames.ASR.preprocessorFile, .cpuOnly),
      decoder: try load(ModelNames.ASR.decoderFile, units),
      joint: try load(ModelNames.ASR.jointV3File, units),
      configuration: AsrModels.defaultConfiguration(),
      vocabulary: vocabulary,
      version: .v3
    )
  }
}
