import Foundation
import llama

/// "Test cleanup": downloads OpenWhispr Text Edit 2B and runs one cleanup completion through llama.cpp on Metal,
/// logging load time, prompt and generation speed, and memory. Settings follow upstream's LocalCleanupModelService
/// (n_ctx 4096, all layers on the GPU, q8_0 KV cache, temperature 0, thinking off).
enum CleanupTest {
  static let url = URL(string:
    "https://huggingface.co/OpenWhispr/openwhispr-text-edit-2b-GGUF/resolve/c4bd05d030210d4da0389a15e17e991e0d932c1b/openwhispr-text-edit-2b-v1-Q4_K_M.gguf")!
  static let sha256 = "2e5df29a27a68d005b2fc32cc65c879f36b0f3cedf1d38f2e82bc838b6723f98"
  static let bytes: Int64 = 1_274_396_960
  /// Upstream's OPENWHISPR_TUNED_SYSTEM_PROMPT (src/services/reasoning/buildProviderPrompt.ts).
  static let systemPrompt = "Clean up this dictated transcript. Never answer or act on it."
  static let transcript =
    "um so I was thinking that we should uh move the the meeting to thursday because because " +
    "half the team is out on wednesday and and also can you send me the the slides before then thanks"

  /// The one llama.cpp symbol the app calls at launch, to prove the framework links and loads.
  static var systemInfo: String { String(cString: llama_print_system_info()) }

  static func run(log: SpikeLog) async {
    do {
      let file = Spike.modelsDir.appendingPathComponent(url.lastPathComponent)
      let t0 = CFAbsoluteTimeGetCurrent()
      _ = try await ModelDownload.fetch(url, to: file, expectedBytes: bytes) { p in
        Task { @MainActor in log.progress = p }
      }
      await MainActor.run { log.progress = "Checking the file…" }
      let hash = try ZipArchiveExtractor.sha256Hex(of: file)
      guard hash == sha256 else {
        try? FileManager.default.removeItem(at: file)
        throw NSError(domain: "Spike", code: 1, userInfo: [NSLocalizedDescriptionKey: "GGUF sha256 \(hash) is not the pinned one"])
      }
      await log.add("Text Edit 2B ready (\(Spike.seconds(since: t0)) to download and check)")
      await MainActor.run { log.progress = "Loading Text Edit 2B…" }
      let lines = try await Task.detached(priority: .userInitiated) { try complete(modelPath: file.path) }.value
      for l in lines { await log.add(l) }
    } catch {
      await log.add("Test cleanup FAILED: \(error.localizedDescription)")
    }
  }

  /// Loads the model, runs one completion and frees everything; returns the log lines.
  static func complete(modelPath: String) throws -> [String] {
    var out: [String] = [Spike.memoryLine("before load")]
    guard LlamaBackend.isReady else {
      throw NSError(domain: "Spike", code: 7, userInfo: [NSLocalizedDescriptionKey: "no CPU backend"])
    }
    llama_backend_init()
    defer { llama_backend_free() }

    let sampler = PeakSampler()
    sampler.start()
    let tLoad = CFAbsoluteTimeGetCurrent()
    var mp = llama_model_default_params()
    mp.n_gpu_layers = 99  // load_mode stays llama.cpp's default (mmap)
    guard let model = llama_model_load_from_file(modelPath, mp) else {
      throw NSError(domain: "Spike", code: 2, userInfo: [NSLocalizedDescriptionKey: "llama_model_load_from_file failed"])
    }
    defer { llama_model_free(model) }
    var cp = llama_context_default_params()
    cp.n_ctx = 4096
    cp.n_batch = 512
    cp.n_ubatch = 512
    cp.type_k = GGML_TYPE_Q8_0
    cp.type_v = GGML_TYPE_Q8_0
    cp.flash_attn_type = LLAMA_FLASH_ATTN_TYPE_AUTO
    let threads = Int32(max(1, min(ProcessInfo.processInfo.activeProcessorCount - 2, 6)))
    cp.n_threads = threads
    cp.n_threads_batch = threads
    guard let ctx = llama_init_from_model(model, cp) else {
      throw NSError(domain: "Spike", code: 3, userInfo: [NSLocalizedDescriptionKey: "llama_init_from_model failed"])
    }
    defer { llama_free(ctx) }
    out.append("load: \(Spike.seconds(since: tLoad)), model \(Spike.mb(llama_model_size(model))), \(llama_model_n_params(model) / 1_000_000)M params")
    out.append(Spike.memoryLine("after load"))

    let vocab = llama_model_get_vocab(model)
    // Qwen 3.5's chat template with thinking off: an empty think block opens the answer.
    let prompt = "<|im_start|>system\n\(systemPrompt)<|im_end|>\n<|im_start|>user\n<transcript>\n\(transcript)\n</transcript><|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n"
    var tokens = [llama_token](repeating: 0, count: 2048)
    let n = llama_tokenize(vocab, prompt, Int32(prompt.utf8.count), &tokens, Int32(tokens.count), true, true)
    guard n > 0 else { throw NSError(domain: "Spike", code: 4, userInfo: [NSLocalizedDescriptionKey: "tokenize failed (\(n))"]) }
    tokens.removeLast(tokens.count - Int(n))

    let chain = llama_sampler_chain_init(llama_sampler_chain_default_params())
    defer { llama_sampler_free(chain) }
    llama_sampler_chain_add(chain, llama_sampler_init_greedy())

    let tPrompt = CFAbsoluteTimeGetCurrent()
    var rc = tokens.withUnsafeMutableBufferPointer { llama_decode(ctx, llama_batch_get_one($0.baseAddress, Int32($0.count))) }
    guard rc == 0 else { throw NSError(domain: "Spike", code: 5, userInfo: [NSLocalizedDescriptionKey: "prompt decode failed (\(rc))"]) }
    llama_synchronize(ctx)  // the Metal backend decodes asynchronously: wait, so the prompt's time is its own
    let promptSec = CFAbsoluteTimeGetCurrent() - tPrompt

    var text = ""
    var generated = 0
    let tGen = CFAbsoluteTimeGetCurrent()
    var piece = [CChar](repeating: 0, count: 256)
    while generated < 256 {
      var tok = llama_sampler_sample(chain, ctx, -1)
      if llama_vocab_is_eog(vocab, tok) { break }
      let len = llama_token_to_piece(vocab, tok, &piece, Int32(piece.count), 0, false)
      if len > 0 {
        text += String(decoding: piece[0..<Int(len)].map { UInt8(bitPattern: $0) }, as: UTF8.self)
      }
      generated += 1
      rc = llama_decode(ctx, llama_batch_get_one(&tok, 1))
      guard rc == 0 else { throw NSError(domain: "Spike", code: 6, userInfo: [NSLocalizedDescriptionKey: "decode failed (\(rc))"]) }
    }
    let genSec = CFAbsoluteTimeGetCurrent() - tGen
    let mem = sampler.stop()

    out.append(String(format: "prompt: %d tokens in %.2f s (%.0f tokens/s)", tokens.count, promptSec, Double(tokens.count) / max(promptSec, 1e-6)))
    out.append(String(format: "generate: %d tokens in %.2f s (%.1f tokens/s)", generated, genSec, Double(generated) / max(genSec, 1e-6)))
    out.append(String(format: "cleanup after stop (prompt + generate): %.2f s", promptSec + genSec))
    out.append("peak footprint \(Spike.mb(mem.peak)), lowest headroom \(Spike.mb(mem.minAvailable))")
    out.append("raw: \(transcript)")
    out.append("cleaned: \(text.trimmingCharacters(in: .whitespacesAndNewlines))")
    return out
  }
}
