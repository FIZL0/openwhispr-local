// sources: Sources/App/Settings/ServerTest.swift
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Answers GET /models with 200, and everything else with `status` and `body`.
struct Server: HTTPTransport {
  var status = 200
  var body = ""
  func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
    let isCheck = request.url!.path.hasSuffix("/models")
    return (
      Data((isCheck ? "{}" : body).utf8),
      HTTPURLResponse(url: request.url!, statusCode: isCheck ? 200 : status, httpVersion: nil, headerFields: nil)!
    )
  }
}

struct Down: HTTPTransport {
  func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) { throw URLError(.cannotConnectToHost) }
}

@main
struct ServerTestTests {
  static func main() async {
    let open = RemoteServer(address: "desk:1234")!
    let keyed = RemoteServer(address: "desk:1234", apiKey: "secret")!

    await Harness.test("a working cleanup server shows what it wrote") {
      let reply = #"{"choices":[{"message":{"content":"This is a small test."},"finish_reason":"stop"}]}"#
      let outcome = await ServerTest.cleanup(open, client: RemoteClient(transport: Server(body: reply)))
      expect(outcome.works)
      expect(outcome.message.contains("“This is a small test.”"), outcome.message)
    }
    await Harness.test("a working transcription server shows what it heard") {
      let client = RemoteClient(transport: Server(body: #"{"text":"Hello there."}"#))
      let outcome = await ServerTest.transcription(open, wav: Data(), client: client)
      expect(outcome.works)
      expect(outcome.message.contains("“Hello there.”"), outcome.message)
    }
    await Harness.test("a test with silence does not claim what the server heard") {
      let client = RemoteClient(transport: Server(body: #"{"text":"you"}"#))
      let outcome = await ServerTest.transcription(open, wav: Data(), silent: true, client: client)
      expect(outcome.works)
      expect(outcome.message.contains("a second of silence"), outcome.message)
      expect(!outcome.message.contains("you"), outcome.message)
    }
    await Harness.test("a server that is there but refuses the request does not pass") {
      let client = RemoteClient(transport: Server(status: 401, body: "bad key"))
      let refused = await ServerTest.cleanup(keyed, client: client)
      expectEqual(refused, .init(works: false, message: "The server refused the API key.\nThe server said: bad key"))
      let wants = await ServerTest.transcription(open, wav: Data(), client: client)
      expect(wants.message.hasPrefix("The server wants an API key."), wants.message)
      let missing = await ServerTest.cleanup(open, client: RemoteClient(transport: Server(status: 404)))
      expect(!missing.works && missing.message.contains("no such address or model"), missing.message)
    }
    await Harness.test("no server, an odd answer and an empty one do not pass") {
      let down = await ServerTest.cleanup(open, client: RemoteClient(transport: Down()))
      expect(!down.works && down.message.hasPrefix("No answer from http://desk:1234/v1"), down.message)
      let odd = await ServerTest.cleanup(open, client: RemoteClient(transport: Server(body: "<html>")))
      expect(!odd.works, odd.message)
      let empty = #"{"choices":[{"message":{"content":""},"finish_reason":"stop"}]}"#
      let nothing = await ServerTest.cleanup(open, client: RemoteClient(transport: Server(body: empty)))
      expect(!nothing.works, nothing.message)
    }
    await Harness.test("the transcription server gets the model name from Settings, else the usual one") {
      let name = "owl-server-test-\(UUID().uuidString)"
      let defaults = UserDefaults(suiteName: name)!
      let settings = AppSettings(defaults: defaults)
      settings.remoteTranscriptionURL = "desk:8000"
      func sent() throws -> String {
        let request = try RemoteClient().transcriptionRequest(
          wav: Data(), language: "en", server: settings.remoteTranscription!, timeout: 1)
        return String(decoding: request.httpBody ?? Data(), as: UTF8.self)
      }
      expect(try sent().contains("\r\n\r\nwhisper-1\r\n"))
      settings.remoteTranscriptionModel = "large-v3"
      expect(try sent().contains("\r\n\r\nlarge-v3\r\n"))
      expect(settings.summaryModel == nil)
      settings.summaryModel = .qwen2B
      expectEqual(AppSettings(defaults: defaults).summaryModel, .qwen2B)
      defaults.removePersistentDomain(forName: name)
    }
    Harness.finish("ServerTestTests")
  }
}
