import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A server the person set up: any OpenAI-compatible one (LM Studio, Ollama, llama-server, speaches).
struct RemoteServer: Equatable, Sendable {
  /// Ends in the version, such as "http://desk:1234/v1", with no slash after it.
  let base: String
  let apiKey: String?
  let model: String?

  /// Takes the address as a person types it: "desk:1234", "http://desk:1234/", ".../v1", or a whole endpoint.
  /// nil when it is empty or not an http(s) address.
  init?(address: String, apiKey: String = "", model: String = "") {
    var text = address.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return nil }
    if !text.contains("://") { text = (Self.looksLocal(text) ? "http://" : "https://") + text }
    guard var url = URLComponents(string: text), let scheme = url.scheme?.lowercased(),
      scheme == "http" || scheme == "https", let host = url.host, !host.isEmpty
    else { return nil }
    url.query = nil
    url.fragment = nil
    func trimSlashes() { while url.path.hasSuffix("/") { url.path.removeLast() } }
    trimSlashes()
    for endpoint in ["/chat/completions", "/audio/transcriptions", "/models"] where url.path.hasSuffix(endpoint) {
      url.path.removeLast(endpoint.count)
      trimSlashes()
    }
    let hasVersion = url.path.split(separator: "/").contains {
      $0.first == "v" && $0.dropFirst().first?.isNumber == true
    }
    if !hasVersion { url.path += "/v1" }
    guard let base = url.string else { return nil }
    self.base = base
    func filled(_ s: String) -> String? {
      let s = s.trimmingCharacters(in: .whitespacesAndNewlines)
      return s.isEmpty ? nil : s
    }
    self.apiKey = filled(apiKey)
    self.model = filled(model)
  }

  /// With no scheme typed: plain http for a bare name, an IP address or a home or Tailscale name, and https for a
  /// public name, so an API key never crosses the internet in the clear.
  private static func looksLocal(_ address: String) -> Bool {
    let host = address.lowercased().prefix { $0 != "/" && $0 != ":" }
    return !host.contains(".") || host.allSatisfy { $0.isNumber || $0 == "." }
      || [".local", ".lan", ".home", ".internal", ".home.arpa", ".ts.net"].contains { host.hasSuffix($0) }
  }
}

enum RemoteError: Error, Equatable {
  /// No connection within the connect timeout, or it broke.
  case unreachable(String)
  case http(status: Int, message: String)
  case badReply
  /// The model stopped before it finished.
  case truncated
}

/// Sends one request. Tests put their own in place of URLSession.
protocol HTTPTransport: Sendable {
  func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

struct URLSessionTransport: HTTPTransport {
  /// Keeps nothing: no cache, cookies or stored credentials.
  private static let session: URLSession = {
    let config = URLSessionConfiguration.ephemeral
    config.urlCache = nil
    config.httpCookieStorage = nil
    return URLSession(configuration: config)
  }()

  func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
    let (data, response) = try await Self.session.data(for: request)
    guard let http = response as? HTTPURLResponse else { throw RemoteError.badReply }
    return (data, http)
  }
}

/// Talks to the person's own servers. Every request first checks that the server answers at all, with a short timeout:
/// URLSession has no connect timeout of its own, and a model may rightly take longer than that to reply.
struct RemoteClient: Sendable {
  static let connectTimeout: TimeInterval = 3
  /// The name most speech servers accept for "your Whisper model", for the ones that insist on one.
  static let defaultTranscriptionModel = "whisper-1"

  var transport: HTTPTransport = URLSessionTransport()
  var connectTimeout: TimeInterval = RemoteClient.connectTimeout

  // MARK: - Requests

  /// Any answer, even an error status, shows that the server is there. Throws `unreachable` when none comes in time.
  func checkReachable(_ server: RemoteServer) async throws {
    _ = try await send(request(server, "/models", timeout: connectTimeout))
  }

  /// One cleaned reply for each part of the prompt.
  func complete(_ prompt: CleanupPrompt, on server: RemoteServer, timeout: TimeInterval) async throws -> [String] {
    try await checkReachable(server)
    var replies: [String] = []
    for part in prompt.parts {
      var (data, response) = try await send(
        chatRequest(system: prompt.system, user: part.user, server: server, timeout: timeout, thinkingOff: true))
      if response.statusCode == 400 || response.statusCode == 422 {
        // Some servers refuse fields they don't know: ask again without the ones that turn thinking off.
        (data, response) = try await send(
          chatRequest(system: prompt.system, user: part.user, server: server, timeout: timeout, thinkingOff: false))
      }
      try requireSuccess(data, response)
      replies.append(try Self.chatReply(data))
    }
    return replies
  }

  /// Transcribes a WAV file. `language` is a `DictationLanguage` code. Empty text means no speech was heard.
  func transcribe(wav: Data, language: String, on server: RemoteServer, timeout: TimeInterval) async throws -> String {
    try await checkReachable(server)
    let (data, response) = try await send(
      transcriptionRequest(wav: wav, language: language, server: server, timeout: timeout))
    try requireSuccess(data, response)
    guard let reply = try? JSONDecoder().decode(TranscriptionReply.self, from: data) else { throw RemoteError.badReply }
    // whisper.cpp puts each segment on a line of its own.
    let lines = reply.text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
    return TextChunks.join(lines)
  }

  // MARK: - Building

  func chatRequest(system: String, user: String, server: RemoteServer, timeout: TimeInterval, thinkingOff: Bool)
    throws -> URLRequest
  {
    var body: [String: Any] = [
      "messages": [["role": "system", "content": system], ["role": "user", "content": user]],
      "temperature": CleanupPrompt.temperature,
      "stream": false,
    ]
    if let model = server.model { body["model"] = model }
    if thinkingOff {
      // As OpenWhispr desktop does for a server on the LAN: the first is for Ollama, the second for the others.
      body["reasoning"] = ["effort": "none"]
      body["chat_template_kwargs"] = ["enable_thinking": false]
    }
    var request = try request(server, "/chat/completions", timeout: timeout)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
    return request
  }

  func transcriptionRequest(wav: Data, language: String, server: RemoteServer, timeout: TimeInterval) throws
    -> URLRequest
  {
    let boundary = "openwhispr-local-" + UUID().uuidString
    var fields = [("model", server.model ?? Self.defaultTranscriptionModel), ("response_format", "json"), ("temperature", "0")]
    if let code = DictationLanguage.transcriptionCode(for: language) { fields.append(("language", code)) }
    var body = Data()
    for (name, value) in fields {
      body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8))
    }
    body.append(Data((
      "--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"dictation.wav\"\r\n"
        + "Content-Type: audio/wav\r\n\r\n").utf8))
    body.append(wav)
    body.append(Data("\r\n--\(boundary)--\r\n".utf8))

    var request = try request(server, "/audio/transcriptions", timeout: timeout)
    request.httpMethod = "POST"
    request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
    request.httpBody = body
    return request
  }

  private func request(_ server: RemoteServer, _ path: String, timeout: TimeInterval) throws -> URLRequest {
    guard let url = URL(string: server.base + path) else { throw RemoteError.unreachable("bad address") }
    var request = URLRequest(url: url, timeoutInterval: timeout)
    if let key = server.apiKey { request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
    return request
  }

  // MARK: - Reading

  private struct TranscriptionReply: Decodable { let text: String }
  private struct ChatReply: Decodable {
    struct Choice: Decodable {
      struct Message: Decodable { let content: String? }
      let message: Message
      let finish_reason: String?
    }
    let choices: [Choice]
  }

  static func chatReply(_ data: Data) throws -> String {
    guard let choice = (try? JSONDecoder().decode(ChatReply.self, from: data))?.choices.first else {
      throw RemoteError.badReply
    }
    if choice.finish_reason == "length" { throw RemoteError.truncated }
    return choice.message.content ?? ""
  }

  private func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
    let transport = self.transport
    do {
      // The request's own timeout only counts time with no data, and Linux ignores it: this one is hard.
      return try await withDeadline(request.timeoutInterval) { try await transport.send(request) }
    } catch let error as RemoteError {
      throw error
    } catch is DeadlineExceeded {
      throw RemoteError.unreachable("no answer in \(Int(request.timeoutInterval)) s")
    } catch {
      throw RemoteError.unreachable(error.localizedDescription)
    }
  }

  private func requireSuccess(_ data: Data, _ response: HTTPURLResponse) throws {
    guard !(200..<300).contains(response.statusCode) else { return }
    throw RemoteError.http(status: response.statusCode, message: String(decoding: data.prefix(300), as: UTF8.self))
  }
}
