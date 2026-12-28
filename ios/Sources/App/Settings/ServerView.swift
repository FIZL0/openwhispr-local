import SwiftUI

/// One of the person's own servers: its address, key and model name, and a Test button.
struct ServerView: View {
  enum Kind { case cleanup, transcription }
  let kind: Kind

  @ObservedObject private var form = SettingsForm.shared
  @ViewState private var testing: Task<Void, Never>?
  @ViewState private var outcome: ServerTest.Outcome?

  private var server: RemoteServer? {
    kind == .cleanup ? form.settings.remoteCleanup : form.settings.remoteTranscription
  }

  var body: some View {
    Form {
      Section {
        field("Address", "http://desk:1234", kind == .cleanup ? \.remoteCleanupURL : \.remoteTranscriptionURL)
          .keyboardType(.URL)
          .accessibilityIdentifier("serverAddress")
        LabeledContent("API key") {
          SecureField("None", text: edited(kind == .cleanup ? \.remoteCleanupKey : \.remoteTranscriptionKey))
            .textContentType(.oneTimeCode)  // else iOS offers to save the key as a password
            .multilineTextAlignment(.trailing)
            .accessibilityIdentifier("serverKey")
        }
        field(
          "Model", kind == .cleanup ? "Name" : RemoteClient.defaultTranscriptionModel,
          kind == .cleanup ? \.remoteCleanupModel : \.remoteTranscriptionModel)
          .accessibilityIdentifier("serverModel")
      } footer: { Text(about) }
      Section {
        Button { test() } label: {
          HStack {
            Text("Test")
            if testing != nil { Spacer(); ProgressView() }
          }
        }
        .disabled(server == nil || testing != nil)
        .accessibilityIdentifier("testServer")
        if let outcome {
          Label(outcome.message, systemImage: outcome.works ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
            .foregroundStyle(outcome.works ? Color.green : Color.red)
            .accessibilityIdentifier("testOutcome")
        }
      } footer: {
        if let server { Text("Requests go to \(server.base)") }
        else if !address.isEmpty { Text("This is not a web address.") }
      }
    }
    .navigationTitle(kind == .cleanup ? "Cleanup server" : "Transcription server")
    .navigationBarTitleDisplayMode(.inline)
    .onDisappear { testing?.cancel() }
  }

  private var address: String { kind == .cleanup ? form.settings.remoteCleanupURL : form.settings.remoteTranscriptionURL }

  private var about: String {
    switch kind {
    case .cleanup:
      return "Any OpenAI-compatible server, such as LM Studio, Ollama or llama-server. Polished sends it what you dictated, as text. When it does not answer, this iPhone cleans up instead. Leave the address empty to turn it off."
    case .transcription:
      return "Any server with OpenAI's transcription address, such as whisper.cpp or speaches. It gets the recording of what you dictate. When it does not answer, this iPhone transcribes instead. Leave the address empty to turn it off."
    }
  }

  private func field(_ title: String, _ prompt: String, _ key: ReferenceWritableKeyPath<AppSettings, String>) -> some View {
    LabeledContent(title) {
      TextField(prompt, text: edited(key))
        .multilineTextAlignment(.trailing)
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
    }
  }

  /// A changed setting makes the last test's outcome old.
  private func edited(_ key: ReferenceWritableKeyPath<AppSettings, String>) -> Binding<String> {
    let binding = form.binding(key)
    return Binding(get: { binding.wrappedValue }, set: { new in
      guard new != binding.wrappedValue else { return }
      binding.wrappedValue = new
      testing?.cancel()
      testing = nil
      outcome = nil
    })
  }

  private func test() {
    guard let server else { return }
    outcome = nil
    testing = Task {
      let result: ServerTest.Outcome
      switch kind {
      case .cleanup: result = await ServerTest.cleanup(server)
      case .transcription:
        let speech = Self.speech
        result = await ServerTest.transcription(server, wav: speech ?? Self.silence, silent: speech == nil)
      }
      guard !Task.isCancelled else { return }
      outcome = result
      testing = nil
    }
  }

  /// The sample of speech that only the test builds carry (build.sh --device).
  private static var speech: Data? {
    Bundle.main.url(forResource: "ribbon-sample", withExtension: "wav").flatMap { try? Data(contentsOf: $0) }
  }

  /// What the build for people sends: a second of silence.
  private static var silence: Data {
    DictationAudio(samples: [Float](repeating: 0, count: DictationAudio.sampleRate)).wav()
  }
}
