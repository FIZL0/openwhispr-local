import Foundation

/// The Test buttons: a small real request to the person's server, so a wrong key or model name shows here and not in
/// the middle of a dictation.
enum ServerTest {
  struct Outcome: Equatable {
    let works: Bool
    let message: String
  }

  static let sentence = "um so this is is a small test of the server"
  /// Long enough for a server that first has to load the model.
  static let timeout: TimeInterval = 60

  static func cleanup(_ server: RemoteServer, client: RemoteClient = RemoteClient()) async -> Outcome {
    await outcome(server) {
      let prompt = CleanupPrompt.remote(sentence, model: server.model, language: "en", words: [], customPrompt: nil)
      let text = prompt.joined(try await client.complete(prompt, on: server, timeout: timeout))
      guard !text.isEmpty else { throw RemoteError.badReply }
      return "It cleaned up a test sentence: “\(text)”"
    }
  }

  /// `silent`: the recording holds no speech, so whatever the server says it heard means nothing.
  static func transcription(
    _ server: RemoteServer, wav: Data, silent: Bool = false, client: RemoteClient = RemoteClient()
  ) async -> Outcome {
    await outcome(server) {
      let text = try await client.transcribe(wav: wav, language: "en", on: server, timeout: timeout)
      if silent { return "It took a second of silence as a test recording." }
      return text.isEmpty ? "It took a test recording, and heard no words in it." : "It heard: “\(text)”"
    }
  }

  private static func outcome(_ server: RemoteServer, _ request: () async throws -> String) async -> Outcome {
    let start = Date()
    do {
      let said = try await request()
      return Outcome(works: true, message: String(format: "Works, in %.1f s. ", Date().timeIntervalSince(start)) + said)
    } catch {
      return Outcome(works: false, message: explain(error, server))
    }
  }

  static func explain(_ error: Error, _ server: RemoteServer) -> String {
    switch error {
    case RemoteError.unreachable(let why):
      // A timeout says "no answer in 3 s" itself.
      let said = why.hasPrefix("no answer") ? String(why.dropFirst("no answer".count)) : ": \(why)"
      return "No answer from \(server.base)\(said)\nIs the server on, and this iPhone on the same network or VPN?"
    case RemoteError.http(let status, let message):
      let said = message.trimmingCharacters(in: .whitespacesAndNewlines)
      let detail = said.isEmpty ? "" : "\nThe server said: \(said)"
      switch status {
      case 401, 403:
        return (server.apiKey == nil ? "The server wants an API key." : "The server refused the API key.") + detail
      case 404: return "The server is there, but has no such address or model." + detail
      default: return "The server answered with error \(status)." + detail
      }
    case RemoteError.badReply: return "The server answered, but not the way an OpenAI-compatible server does."
    case RemoteError.truncated: return "The server stopped before it finished its answer."
    default: return error.localizedDescription
    }
  }
}
