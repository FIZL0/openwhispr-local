import Foundation
import llama

/// A flag another thread can raise to stop a running completion.
final class StopFlag: @unchecked Sendable {
  private let lock = NSLock()
  private var raised = false
  var isRaised: Bool { lock.lock(); defer { lock.unlock() }; return raised }
  func raise() { lock.lock(); raised = true; lock.unlock() }
}

/// One Text Edit model loaded in llama.cpp, with its context. Use it from one thread at a time.
///
/// Two things make it quick enough on the CPU:
/// - the start of the prompt (the system prompt) is worked through once per session and put back for each dictation;
/// - a cleaned text is mostly the transcript again. So the words that would come next in the transcript are guessed and
///   checked several at a time, which costs far less than one at a time. Every guess is checked against the model's own
///   choice, so the text is the one it would have written without them.
final class LlamaEngine {
  enum Failure: Error, Equatable {
    case load, context, tokenize
    /// llama_decode's own code. On the GPU, iOS refusing the work in the background ends up here.
    case decode(Int32)
    /// The reply did not fit `maxTokens` or the context.
    case truncated
    case stopped
  }

  struct Settings {
    /// Run on the GPU. iOS allows that only while the app is in the foreground.
    var gpu = false
    var threads: Int32 = 2
    var contextSize = CleanupPrompt.contextSize
    var batchSize = CleanupPrompt.batchSize
    /// The most words (tokens) guessed at once; 0 turns guessing off.
    var maxGuess = 12
    /// The most tokens of a batch whose next word is asked for; 0: all of them. Guessing asks for each guess's.
    var maxOutputs = 0
  }

  /// What a completion did, for the Debug screen.
  struct Stats: Equatable {
    var promptTokens = 0
    /// Of those, the ones prefilled before.
    var prefilledTokens = 0
    var promptSeconds = 0.0
    var replyTokens = 0
    var guessedTokens = 0
    var acceptedTokens = 0
    var decodes = 0
    var replySeconds = 0.0
  }

  private let model: OpaquePointer
  private let context: OpaquePointer
  private let vocab: OpaquePointer
  private let settings: Settings
  private var batch: llama_batch
  private var stop = StopFlag()

  private var prefix: [llama_token] = []
  private var prefixState: [UInt8] = []
  private(set) var stats = Stats()

  /// `beforeContext` runs once the model is loaded and before its context takes memory. What it throws ends the load.
  init(path: String, settings: Settings, beforeContext: () throws -> Void = {}) throws {
    self.settings = settings
    var modelParams = llama_model_default_params()
    modelParams.n_gpu_layers = settings.gpu ? 99 : 0
    // Mapped from the file and not copied: iOS does not count it as the app's own memory.
    modelParams.load_mode = LLAMA_LOAD_MODE_MMAP
    modelParams.use_extra_bufts = false
    guard let model = llama_model_load_from_file(path, modelParams) else { throw Failure.load }
    do { try beforeContext() } catch {
      llama_model_free(model)
      throw error
    }
    var params = llama_context_default_params()
    params.n_ctx = UInt32(settings.contextSize)
    params.n_batch = UInt32(settings.batchSize)
    params.n_ubatch = UInt32(settings.batchSize)
    params.n_seq_max = 1
    params.n_rs_seq = UInt32(settings.maxGuess)
    params.n_outputs_max = UInt32(settings.maxOutputs)
    params.n_threads = settings.threads
    params.n_threads_batch = settings.threads
    params.offload_kqv = settings.gpu
    params.op_offload = settings.gpu
    params.no_perf = true
    if settings.gpu {
      params.type_k = GGML_TYPE_Q8_0
      params.type_v = GGML_TYPE_Q8_0
    }
    guard let context = llama_init_from_model(model, params) else {
      llama_model_free(model)
      throw Failure.context
    }
    self.model = model
    self.context = context
    vocab = llama_model_get_vocab(model)
    batch = llama_batch_init(Int32(settings.batchSize), 0, 1)
    llama_set_abort_callback(context, { data in
      Unmanaged<LlamaEngine>.fromOpaque(data!).takeUnretainedValue().stop.isRaised
    }, Unmanaged.passUnretained(self).toOpaque())
  }

  deinit {
    llama_batch_free(batch)
    llama_free(context)
    llama_model_free(model)
  }

  /// Works through the start of every prompt of this session, so a dictation only pays for its own words. False when
  /// that was done before.
  @discardableResult
  func prefill(_ text: String, stop: StopFlag) throws -> Bool {
    self.stop = stop
    // The last token could join with the first of the transcript: leave it to the prompt.
    let tokens = Array(try tokenize(text).dropLast())
    guard tokens != prefix, !tokens.isEmpty else { return false }
    prefix = []
    llama_memory_clear(llama_get_memory(context), true)
    try decode(tokens[...], from: 0, logits: .none)
    llama_synchronize(context)
    var state = [UInt8](repeating: 0, count: llama_state_seq_get_size(context, 0))
    guard llama_state_seq_get_data(context, &state, state.count, 0) == state.count else { return false }
    prefixState = state
    prefix = tokens
    return true
  }

  /// Whether the prompt and a reply about as long as `source` have room in the context.
  func hasRoom(for prompt: String, source: String) throws -> Bool {
    let words = try tokenize(source, special: false).count
    return try tokenize(prompt).count + words + words / 8 + 16 <= settings.contextSize
  }

  /// The model's reply at temperature 0. `source` is the text the reply is likely to repeat. With `isDone` the reply also
  /// ends when that says so of what there is after a new line, and one that runs out of room is given as far as it got.
  func complete(
    _ prompt: String, source: String, maxTokens: Int, stop: StopFlag, isDone: ((String) -> Bool)? = nil
  ) throws -> String {
    self.stop = stop
    stats = Stats()
    var start = now()
    let tokens = try tokenize(prompt)
    stats.promptTokens = tokens.count
    guard tokens.count < settings.contextSize else { throw Failure.truncated }
    llama_memory_clear(llama_get_memory(context), true)
    var done = 0
    if !prefix.isEmpty, tokens.count > prefix.count, tokens.starts(with: prefix) {
      if llama_state_seq_set_data(context, prefixState, prefixState.count, 0) > 0 {
        done = prefix.count
      } else {
        llama_memory_clear(llama_get_memory(context), true)
      }
    }
    stats.prefilledTokens = done
    try decode(tokens[done...], from: done, logits: .last)
    var next = try choice(at: -1)
    stats.promptSeconds = now() - start

    start = now()
    var guesser = Guesser(source: try tokenize(source, special: false), most: settings.maxGuess)
    var reply: [llama_token] = []
    var position = tokens.count
    while !llama_vocab_is_eog(vocab, next) {
      reply.append(next)
      guard reply.count < maxTokens, position + 1 < settings.contextSize else {
        if isDone != nil { break }
        throw Failure.truncated
      }
      if let isDone, text(of: [next]).contains("\n"), isDone(text(of: reply)) { break }
      let room = min(settings.contextSize - position - 1, maxTokens - reply.count)
      let guess = Array(guesser.guess(after: reply).prefix(max(0, room)))
      try decode(([next] + guess)[...], from: position, logits: .all)
      stats.decodes += 1
      stats.guessedTokens += guess.count
      var accepted = 0
      next = try choice(at: 0)
      while accepted < guess.count, guess[accepted] == next {
        reply.append(next)
        accepted += 1
        next = try choice(at: Int32(accepted))
      }
      guesser.learn(guessed: guess.count, accepted: accepted)
      stats.acceptedTokens += accepted
      position += 1 + accepted
      if accepted < guess.count, !llama_memory_seq_rm(llama_get_memory(context), 0, Int32(position), -1) {
        throw Failure.context  // cannot happen while a guess is at most n_rs_seq long
      }
    }
    stats.replyTokens = reply.count
    stats.replySeconds = now() - start
    return text(of: reply)
  }

  // MARK: - llama.cpp

  private enum Logits { case none, last, all }

  private func decode(_ tokens: ArraySlice<llama_token>, from position: Int, logits: Logits) throws {
    var position = position
    var rest = tokens
    while !rest.isEmpty {
      if stop.isRaised { throw Failure.stopped }
      let part = rest.prefix(settings.batchSize)
      rest = rest.dropFirst(part.count)
      for (i, token) in part.enumerated() {
        batch.token[i] = token
        batch.pos[i] = Int32(position + i)
        batch.n_seq_id[i] = 1
        batch.seq_id[i]![0] = 0
        batch.logits[i] = logits == .all || (logits == .last && rest.isEmpty && i == part.count - 1) ? 1 : 0
      }
      batch.n_tokens = Int32(part.count)
      let code = llama_decode(context, batch)
      if code != 0 { throw stop.isRaised ? Failure.stopped : Failure.decode(code) }
      position += part.count
    }
  }

  /// The likeliest token after the one at `index` of the last batch.
  private func choice(at index: Int32) throws -> llama_token {
    guard let logits = llama_get_logits_ith(context, index) else { throw Failure.decode(-1) }
    // The GPU reports a refused batch only when it is waited for: the numbers are then not numbers, or all the same.
    var best: Int32 = 0
    var top = logits[0]
    var low = logits[0]
    for i in 1..<Int(llama_vocab_n_tokens(vocab)) {
      if logits[i] > top { top = logits[i]; best = Int32(i) }
      if logits[i] < low { low = logits[i] }
    }
    guard top.isFinite, top > low else { throw Failure.decode(-1) }
    return best
  }

  private func tokenize(_ text: String, special: Bool = true) throws -> [llama_token] {
    let length = Int32(text.utf8.count)
    var tokens = [llama_token](repeating: 0, count: Int(length) + 8)
    let count = llama_tokenize(vocab, text, length, &tokens, Int32(tokens.count), special, special)
    guard count >= 0 else { throw Failure.tokenize }
    return Array(tokens.prefix(Int(count)))
  }

  private func text(of tokens: [llama_token]) -> String {
    var bytes: [UInt8] = []
    var piece = [CChar](repeating: 0, count: 256)
    for token in tokens {
      let length = llama_token_to_piece(vocab, token, &piece, Int32(piece.count), 0, false)
      if length > 0 { bytes += piece[0..<Int(length)].map(UInt8.init(bitPattern:)) }
    }
    return String(decoding: bytes, as: UTF8.self)
  }

  private func now() -> Double { Double(DispatchTime.now().uptimeNanoseconds) / 1e9 }
}
