import CoreML
import Foundation

/// Spike (R5a): one step of each converted model on zeros, in the app, to see which the Neural Engine refuses.
enum SpikeProbe {
  static func run() {
    guard ProcessInfo.processInfo.arguments.contains("-spikeProbe"), let group = AppGroup.folder else { return }
    DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 3) {
      let models = group.appendingPathComponent("Models")
      let names = ((try? FileManager.default.contentsOfDirectory(atPath: models.path)) ?? [])
        .filter { $0.hasPrefix("te") && $0.hasSuffix(".mlmodelc") }.sorted()
      for name in names {
        for (label, units) in [("ane", MLComputeUnits.cpuAndNeuralEngine), ("cpu", .cpuOnly)] {
          do {
            let configuration = MLModelConfiguration()
            configuration.computeUnits = units
            let model = try MLModel(contentsOf: models.appendingPathComponent(name), configuration: configuration)
            var inputs: [String: Any] = [:]
            for (key, description) in model.modelDescription.inputDescriptionsByName {
              let c = description.multiArrayConstraint!
              let array = try MLMultiArray(shape: c.shape, dataType: c.dataType)
              array.withUnsafeMutableBytes { raw, _ in _ = memset(raw.baseAddress!, 0, raw.count) }
              inputs[key] = array
            }
            let provider = try MLDictionaryFeatureProvider(dictionary: inputs)
            let start = Date()
            if #available(iOS 18.0, *), !model.modelDescription.stateDescriptionsByName.isEmpty {
              let state = model.makeState()
              _ = try model.prediction(from: provider, using: state)
              let again = Date()
              for _ in 0..<20 { _ = try model.prediction(from: provider, using: state) }
              SpikeSetup.note("probe \(name) \(label): ok, \(-again.timeIntervalSinceNow / 20 * 1000) ms a step")
            } else {
              _ = try model.prediction(from: provider)
              let again = Date()
              for _ in 0..<20 { _ = try model.prediction(from: provider) }
              SpikeSetup.note("probe \(name) \(label): ok, \(-again.timeIntervalSinceNow / 20 * 1000) ms a step, first after \(again.timeIntervalSince(start)) s")
            }
          } catch {
            let text = "\(error)"
            SpikeSetup.note("probe \(name) \(label): FAILED \(text.prefix(300))")
          }
        }
      }
      SpikeSetup.note("probe done")
    }
  }
}
