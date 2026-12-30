import CoreML
import Foundation
import llama

/// Spike (R5a): Text Edit 0.8B converted to Core ML, one token per step, the states kept by Core ML. The tokenizer is
/// llama.cpp's, with the vocabulary only; the embedding table is a file mapped into memory.
final class SpikeCoreML: LocalCleaner, @unchecked Sendable {
  static let dim = 1024, vocab = 248_320, length = 512, headPart = 248_320 / 8

  struct Failed: Error { let why: String }

  let config: SpikeConfig
  private let queue = DispatchQueue(label: "spike.coreml", qos: .userInitiated)
  private var parts: [MLModel] = []
  private var head: MLModel?
  private var table = Data()
  private var model: OpaquePointer?
  private var vocabulary: OpaquePointer?

  init(_ config: SpikeConfig) { self.config = config }

  func downloaded() async -> Set<CleanupModel> { [.textEdit08B] }

  func load(_ name: CleanupModel) async throws {
    try await run {
      if self.head != nil { return }
      let models = AppGroup.folder!.appendingPathComponent("Models", isDirectory: true)
      let configuration = MLModelConfiguration()
      configuration.computeUnits = self.config.units == "cpu" ? .cpuOnly : self.config.units == "all" ? .all : .cpuAndNeuralEngine
      var start = Date()
      for n in 0..<4 {
        self.parts.append(try MLModel(contentsOf: models.appendingPathComponent("tex-part\(n).mlmodelc"), configuration: configuration))
        SpikeLog.write(String(format: "coreml part %d loaded at %.2f s", n, -start.timeIntervalSinceNow))
      }
      let head = try MLModel(contentsOf: models.appendingPathComponent("te-head.mlmodelc"), configuration: configuration)
      SpikeLog.write(String(format: "coreml head loaded at %.2f s", -start.timeIntervalSinceNow))
      self.table = try Data(contentsOf: models.appendingPathComponent("te-embedding.bin"), options: .alwaysMapped)
      SpikeLog.write("embedding mapped")
      start = Date()
      llama_log_set({ _, _, _ in }, nil)
      // llama.cpp needs a CPU backend before it loads anything.
      let frameworks = Bundle.main.bundleURL.appendingPathComponent("../../Frameworks").standardizedFileURL.path
      for name in ["ggml_cpu_i8mm", "ggml_cpu_dotprod", "ggml_cpu_base"] {
        if ggml_backend_load("\(frameworks)/\(name).framework/\(name)") != nil { break }
      }
      var params = llama_model_default_params()
      params.vocab_only = true
      guard let model = llama_model_load_from_file(models.appendingPathComponent("q4.gguf").path, params) else {
        throw Failed(why: "no vocabulary")
      }
      self.model = model
      self.vocabulary = llama_model_get_vocab(model)
      self.head = head
      SpikeLog.write(String(format: "tokenizer loaded in %.2f s", -start.timeIntervalSinceNow))
    }
  }

  func unload() async {}

  func complete(_ prompt: String, maxTokens: Int) async throws -> String {
    try await run { try self.generate(prompt, maxTokens: maxTokens) }
  }

  private func generate(_ prompt: String, maxTokens: Int) throws -> String {
    guard let head, let vocabulary else { throw Failed(why: "not loaded") }
    guard #available(iOS 18.0, *) else { throw Failed(why: "needs iOS 18") }
    let start = Date()
    var buffer = [llama_token](repeating: 0, count: prompt.utf8.count + 8)
    let count = llama_tokenize(vocabulary, prompt, Int32(prompt.utf8.count), &buffer, Int32(buffer.count), true, true)
    guard count > 0, count < Self.length else { throw Failed(why: "prompt of \(count) tokens") }
    let tokens = Array(buffer.prefix(Int(count)))
    // Each part's memory goes in and comes out: the Neural Engine refused it as Core ML's own state.
    var states: [[String: MLMultiArray]] = try parts.map { part in
      var zeros: [String: MLMultiArray] = [:]
      for (name, description) in part.modelDescription.inputDescriptionsByName where !["x", "mask", "cos", "sin"].contains(name) {
        let c = description.multiArrayConstraint!
        let array = try MLMultiArray(shape: c.shape, dataType: c.dataType)
        array.withUnsafeMutableBytes { raw, _ in _ = memset(raw.baseAddress!, 0, raw.count) }
        zeros[name] = array
      }
      return zeros
    }
    let x = try MLMultiArray(shape: [1, Self.dim as NSNumber, 1, 1], dataType: .float16)
    let mask = try MLMultiArray(shape: [1, 1, 1, Self.length as NSNumber], dataType: .float16)
    let cos = try MLMultiArray(shape: [1, 1, 1, 64], dataType: .float16)
    let sin = try MLMultiArray(shape: [1, 1, 1, 64], dataType: .float16)
    mask.withUnsafeMutableBufferPointer(ofType: Float16.self) { p, _ in for i in 0..<Self.length { p[i] = -10000 } }
    var reply: [llama_token] = []
    var token = tokens[0]
    var position = 0
    var promptSeconds = 0.0
    while true {
      try autoreleasepool {
        set(x, to: token)
        mask.withUnsafeMutableBufferPointer(ofType: Float16.self) { p, _ in p[Self.length - 1 - position] = 0 }
        cos.withUnsafeMutableBufferPointer(ofType: Float16.self) { c, _ in
          sin.withUnsafeMutableBufferPointer(ofType: Float16.self) { s, _ in
            for i in 0..<64 {
              let angle = Double(position) * pow(10_000_000, -Double((i % 32) * 2) / 64)
              c[i] = Float16(Foundation.cos(angle))
              s[i] = Float16(Foundation.sin(angle))
            }
          }
        }
        var hidden = x
        for (n, part) in parts.enumerated() {
          var values: [String: Any] = states[n]
          values["x"] = hidden
          values["mask"] = mask
          values["cos"] = cos
          values["sin"] = sin
          let result = try part.prediction(from: MLDictionaryFeatureProvider(dictionary: values))
          guard let out = result.featureValue(for: "out")?.multiArrayValue else { throw Failed(why: "no out") }
          for name in states[n].keys { states[n][name] = result.featureValue(for: "new_\(name)")!.multiArrayValue! }
          hidden = out
        }
        position += 1
        if position < tokens.count {
          token = tokens[position]
          return
        }
        if reply.isEmpty { promptSeconds = -start.timeIntervalSinceNow }
        token = try best(head, hidden)
        if !llama_vocab_is_eog(vocabulary, token) { reply.append(token) } else { token = -1 }
      }
      if token == -1 || reply.count >= maxTokens || position >= Self.length - 1 { break }
    }
    var bytes: [UInt8] = []
    var piece = [CChar](repeating: 0, count: 256)
    for token in reply {
      let length = llama_token_to_piece(vocabulary, token, &piece, Int32(piece.count), 0, false)
      if length > 0 { bytes += piece[0..<Int(length)].map(UInt8.init(bitPattern:)) }
    }
    SpikeLog.write(String(format: "reply: %d prompt in %.2f s, %d tokens in %.2f s", tokens.count, promptSeconds, reply.count, -start.timeIntervalSinceNow - promptSeconds))
    return String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private func set(_ x: MLMultiArray, to token: llama_token) {
    let row = Int(token)
    table.withUnsafeBytes { raw in
      let weights = raw.baseAddress!.advanced(by: row * Self.dim).assumingMemoryBound(to: Int8.self)
      let scale = raw.loadUnaligned(fromByteOffset: Self.vocab * Self.dim + row * 4, as: Float.self)
      x.withUnsafeMutableBufferPointer(ofType: Float16.self) { p, strides in
        for i in 0..<Self.dim { p[i * strides[1]] = Float16(Float(weights[i]) * scale) }
      }
    }
  }

  private func best(_ head: MLModel, _ hidden: MLMultiArray) throws -> llama_token {
    let out = try head.prediction(from: MLDictionaryFeatureProvider(dictionary: ["x": hidden]))
    guard let tops = out.featureValue(for: "tops")?.multiArrayValue, let ids = out.featureValue(for: "ids")?.multiArrayValue
    else { throw Failed(why: "no logits") }
    var n = 0
    for i in 1..<8 where tops[[0, i as NSNumber, 0, 0]].floatValue > tops[[0, n as NSNumber, 0, 0]].floatValue { n = i }
    return llama_token(n * Self.headPart + ids[[0, n as NSNumber, 0, 0]].intValue)
  }

  private func run<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
    try await withCheckedThrowingContinuation { c in
      queue.async { c.resume(with: Result { do { return try work() } catch { SpikeLog.write("coreml error: \(error)"); throw error } }) }
    }
  }
}
