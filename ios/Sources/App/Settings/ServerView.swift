import SwiftUI

/// One of the person's own servers: its address, key and model name, and a Test button.
struct ServerView: View {
  enum Kind { case cleanup, transcription }
  let kind: Kind

  @ObservedObject private var form = SettingsForm.shared
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @ViewState private var testing: Task<Void, Never>?
  @ViewState private var outcome: ServerTest.Outcome?
  /// The title of the row that is typed in.
  @FocusState private var typing: String?

  private var server: RemoteServer? {
    kind == .cleanup ? form.settings.remoteCleanup : form.settings.remoteTranscription
  }

  var body: some View {
    SettingsPageScaffold(title: kind == .cleanup ? "Cleanup server" : "Transcription server") {
      SettingsCard {
        field("Address", "Like http://desk:1234", kind == .cleanup ? \.remoteCleanupURL : \.remoteTranscriptionURL)
          .keyboardType(.URL)
          .accessibilityIdentifier("serverAddress")
        SettingsDivider()
        row("API key") {
          SecureField(
            "", text: edited(kind == .cleanup ? \.remoteCleanupKey : \.remoteTranscriptionKey),
            prompt: Text("None").foregroundStyle(AppColors.textMuted))
            .textContentType(.oneTimeCode)  // else iOS offers to save the key as a password
        }
        .accessibilityIdentifier("serverKey")
        SettingsDivider()
        field(
          "Model", kind == .cleanup ? "Its name" : RemoteClient.defaultTranscriptionModel,
          kind == .cleanup ? \.remoteCleanupModel : \.remoteTranscriptionModel)
          .accessibilityIdentifier("serverModel")
      }
      SettingsNote(about)
      SettingsCard {
        Button { test() } label: {
          HStack(spacing: 0) {
            SettingsActionLabel(title: "Test")
            if testing != nil { ProgressView().padding(.trailing, 16) }
          }
        }
        .buttonStyle(.plain)
        .disabled(server == nil || testing != nil)
        .accessibilityIdentifier("testServer")
        if let outcome {
          SettingsDivider()
          HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: outcome.works ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
              .foregroundStyle(outcome.works ? AppColors.text : AppColors.recording)
            Text(outcome.message).foregroundStyle(AppColors.text).frame(maxWidth: .infinity, alignment: .leading)
          }
          .font(.subheadline)
          .padding(16)
          .accessibilityElement(children: .combine)
          .accessibilityIdentifier("testOutcome")
        }
      }
      if let server { SettingsNote("Requests go to \(server.base)") }
      else { SettingsNote(address.isEmpty ? "Fill in the address to test it." : "This is not a web address.") }
    }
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
    row(title) {
      TextField("", text: edited(key), prompt: Text(verbatim: prompt).foregroundStyle(AppColors.textMuted))
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
    }
  }

  /// The label beside its field, or above it with the largest texts. Not a `SettingsAdaptiveRow`: that could move the
  /// field while a person types in it.
  private func row(_ title: String, @ViewBuilder field: () -> some View) -> some View {
    let isLarge = dynamicTypeSize.isAccessibilitySize
    let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 12))
    return layout {
      Text(title).foregroundStyle(AppColors.text).fixedSize().accessibilityHidden(true)
      field().foregroundStyle(AppColors.text).multilineTextAlignment(isLarge ? .leading : .trailing).accessibilityLabel(title)
        .focused($typing, equals: title)
    }
    .font(.body)
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
    .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
    // The field itself is one line high: the whole row opens it.
    .contentShape(Rectangle())
    .onTapGesture { typing = title }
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
