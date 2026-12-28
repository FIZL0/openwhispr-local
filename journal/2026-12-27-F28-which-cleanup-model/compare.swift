import Foundation
import FoundationNetworking

// Runs messy transcripts through one cleanup model on a llama-server, by the app's own path (text pass, prompt, guards).
// How to build and run it: journal.md, "How to run it again". Prints one JSON line per transcript.

struct ServerCleaner: LocalCleaner {
  let base: URL
  let model: CleanupModel
  func downloaded() async -> Set<CleanupModel> { [model] }
  func load(_ model: CleanupModel) async throws {}
  func unload() async {}
  func complete(_ prompt: String, maxTokens: Int) async throws -> String {
    var request = URLRequest(url: base.appendingPathComponent("completion"))
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: [
      "prompt": prompt, "n_predict": maxTokens, "temperature": 0, "top_k": 1, "cache_prompt": false,
    ] as [String: Any])
    let (data, _) = try await URLSession.shared.data(for: request)
    let reply = try JSONSerialization.jsonObject(with: data) as! [String: Any]
    return reply["content"] as! String
  }
}

struct NoTranscriber: LocalTranscriber {
  func transcribe(_ audio: DictationAudio, language: String) async throws -> String { "" }
}

@main struct Compare {
  static func main() async throws {
    let args = CommandLine.arguments  // the server's URL, the model's ID, the transcripts file, how many runs
    let model = CleanupModel(rawValue: args[2])!
    let runs = Int(args[4])!
    let pipeline = DictationPipeline(
      transcriber: NoTranscriber(), cleaner: ServerCleaner(base: URL(string: args[1])!, model: model),
      memoryBytes: 16 << 30)
    let lines = try String(contentsOfFile: args[3], encoding: .utf8).split(separator: "\n")
    for (i, line) in lines.enumerated() {
      let parts = line.split(separator: "\t", maxSplits: 1).map(String.init)  // language, transcript
      let pass = TextPass(language: parts[0], words: [])
      var options = DictationOptions()
      options.language = parts[0]
      options.cleanupModel = model
      let given = pass.apply(parts[1], readsMarks: false)
      var times: [Double] = []
      var outcome: DictationOutcome!
      for _ in 0..<runs {
        let start = Date()
        outcome = await pipeline.clean(given, fallback: pass.apply(parts[1]), options: options)
        times.append(Date().timeIntervalSince(start))
      }
      let row: [String: Any] = [
        "n": i + 1, "given": given, "text": outcome.text, "notes": outcome.notes.map(\.message),
        "seconds": times.min()!,
      ]
      print(String(decoding: try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys]), as: UTF8.self))
    }
  }
}
