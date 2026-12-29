import SwiftUI
import UIKit

/// The app's settings as SwiftUI reads and changes them. They live in `AppSettings`, where the keyboard sees them too.
@MainActor
final class SettingsForm: ObservableObject {
  static let shared = SettingsForm()
  let settings = AppSettings.shared

  func binding<Value>(_ key: ReferenceWritableKeyPath<AppSettings, Value>) -> Binding<Value> {
    Binding(
      get: { self.settings[keyPath: key] },
      set: { self.objectWillChange.send(); self.settings[keyPath: key] = $0 })
  }

  /// The keyboard changes the language and the mode as well.
  func refresh() { objectWillChange.send() }
}

/// The row that opens Settings. It is on the first screen, so it also brings back the downloads iOS kept going.
struct SettingsRow: View {
  @ObservedObject private var downloads = ModelDownloads.shared

  var body: some View {
    NavigationLink { SettingsView() } label: { SettingsLinkLabel(title: "Settings", icon: "gearshape") }
      .accessibilityIdentifier("openSettings")
  }
}

struct SettingsView: View {
  @ObservedObject private var form = SettingsForm.shared
  @ObservedObject private var downloads = ModelDownloads.shared
  @ViewState private var keyboard = KeyboardSetup.current

  private static let minutes: [TimeInterval] = [1, 2, 5, 10, 15, 30, 60]

  var body: some View {
    List {
      Section {
        NavigationLink { KeyboardSetupView() } label: { row("Keyboard", "keyboard", keyboard.summary) }
        NavigationLink { ModelsView() } label: { row("Models", "arrow.down.circle", modelsSummary) }
        Button { Setup.shared.open() } label: { Label("Go through setup again", systemImage: "checklist") }
          .accessibilityIdentifier("openSetup")
      }
      Section {
        Toggle(isOn: form.binding(\.usesFullKeyboard)) { Label("Full keyboard", systemImage: "keyboard.badge.ellipsis") }
          .accessibilityIdentifier("usesFullKeyboard")
      } footer: {
        Text("Adds letter keys to the dictation keyboard, with autocorrect and suggestions in English. Dictate is then at the right end of the suggestions: slide off it for the language and the mode. When this is off, the keyboard is only for dictation.")
      }
      Section {
        NavigationLink { LanguageView() } label: {
          row("Language", "globe", DictationLanguage.find(form.settings.language)?.label ?? form.settings.language)
        }
        Picker(selection: form.binding(\.mode)) {
          Text("Raw").tag(DictationMode.raw)
          Text("Polished").tag(DictationMode.polished)
        } label: { Label("Mode", systemImage: "wand.and.stars") }
        Picker(selection: form.binding(\.idleTimeout)) {
          ForEach(timeouts, id: \.self) { Text(Self.name(ofTimeout: $0)).tag($0) }
        } label: { Label("Stop listening after", systemImage: "timer") }
        Toggle(isOn: form.binding(\.cleansWhileTalking)) { Label("Clean up while I talk", systemImage: "text.badge.checkmark") }
          .accessibilityIdentifier("cleansWhileTalking")
        Toggle(isOn: form.binding(\.returnsToHost)) { Label("Go back by itself", systemImage: "arrow.uturn.backward") }
          .accessibilityIdentifier("returnsToHost")
      } header: {
        Text("Dictation")
      } footer: {
        Text("Raw inserts the words as they were heard. Polished cleans them up first. The keyboard can change the language and the mode too.\n\nWith Clean up while I talk the text comes sooner, but sentences may join a little less well. It does not work with your own servers.\n\nAfter a dictation the app stays ready for the next one, with the microphone on, until none has come for this long.\n\nThe first dictation opens this app to turn the microphone on. Go back by itself then returns you to the app you were in, when that app is one it knows.")
      }
      Section {
        Picker(selection: form.binding(\.cleanupIdleTimeout)) {
          ForEach([2, 5, 15], id: \.self) { Text("\($0) minutes").tag(TimeInterval($0 * 60)) }
        } label: { Label("Free memory after", systemImage: "memorychip") }
          .accessibilityIdentifier("cleanupIdleTimeout")
        NavigationLink { PromptView() } label: {
          row("Cleanup prompt", "text.quote", form.settings.customCleanupPrompt == nil ? "Default" : "Your own")
        }
        NavigationLink { WordListView() } label: {
          row("Word list", "character.book.closed", form.settings.wordList.isEmpty ? "Empty" : "\(form.settings.wordList.count)")
        }
      } header: {
        Text("Cleanup")
      } footer: {
        Text("The cleanup model leaves memory when no dictation has come for this long, or when the app stops listening. It loads again while you speak.")
      }
      Section {
        NavigationLink { ServerView(kind: .cleanup) } label: {
          row("Cleanup server", "server.rack", summary(of: form.settings.remoteCleanup, form.settings.remoteCleanupURL))
        }
        NavigationLink { ServerView(kind: .transcription) } label: {
          row("Transcription server", "waveform", summary(of: form.settings.remoteTranscription, form.settings.remoteTranscriptionURL))
        }
      } header: {
        Text("Your own servers")
      } footer: {
        Text("Optional. With none set up, everything you dictate stays on this iPhone.")
      }
      Section { NavigationLink { AboutView() } label: { Label("About", systemImage: "info.circle") } }
    }
    .navigationTitle("Settings")
    .navigationBarTitleDisplayMode(.inline)
    .onAppear(perform: refresh)
    .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in refresh() }
  }

  private func row(_ title: String, _ icon: String, _ value: String) -> some View {
    LabeledContent { Text(value).lineLimit(1) } label: { Label(title, systemImage: icon) }
  }

  private func refresh() {
    keyboard = .current
    form.refresh()
  }

  private var modelsSummary: String {
    if ModelItem.all.contains(where: { downloads.isBusy($0) }) { return "Downloading" }
    if !downloads.isInstalled(.ribbon) { return "Needed" }
    return CleanupModel.allCases.contains { downloads.isInstalled(ModelItem($0)) } ? "Ready" : "Raw only"
  }

  private func summary(of server: RemoteServer?, _ address: String) -> String {
    if let server { return URL(string: server.base)?.host ?? server.base }
    return address.isEmpty ? "Off" : "Not an address"
  }

  /// The choices, with the one in use among them even when it is not one of ours.
  private var timeouts: [TimeInterval] {
    Set(Self.minutes.map { $0 * 60 } + [form.settings.idleTimeout]).sorted()
  }

  private static func name(ofTimeout seconds: TimeInterval) -> String {
    if seconds == 3600 { return "1 hour" }
    let minutes = seconds / 60
    return minutes == 1 ? "1 minute" : "\(minutes.formatted()) minutes"
  }
}

struct LanguageView: View {
  @ObservedObject private var form = SettingsForm.shared
  @ViewState private var search = ""

  private func matching(onDevice: Bool) -> [DictationLanguage] {
    DictationLanguage.all.filter {
      $0.onDevice == onDevice && (search.isEmpty || $0.label.localizedCaseInsensitiveContains(search))
    }
  }

  var body: some View {
    List {
      Section { rows(matching(onDevice: true)) } footer: {
        if search.isEmpty { Text("Ribbon 1 transcribes these on this iPhone.") }
      }
      let others = matching(onDevice: false)
      if !others.isEmpty {
        Section { rows(others) } header: { Text("With a transcription server only") } footer: {
          Text("Ribbon 1 does not know these. They need your own transcription server.")
        }
      }
    }
    .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always))
    .navigationTitle("Language")
    .navigationBarTitleDisplayMode(.inline)
  }

  private func rows(_ languages: [DictationLanguage]) -> some View {
    ForEach(languages, id: \.code) { language in
      Button { form.binding(\.language).wrappedValue = language.code } label: {
        HStack {
          Text(language.label).foregroundStyle(Color.primary)
          Spacer()
          if form.settings.language == language.code { Image(systemName: "checkmark").accessibilityLabel("In use") }
        }
      }
    }
  }
}

struct PromptView: View {
  @ObservedObject private var form = SettingsForm.shared
  @ViewState private var asking = false
  @FocusState private var editing: Bool

  var body: some View {
    Form {
      Section {
        TextEditor(text: form.binding(\.cleanupPrompt))
          .font(.footnote.monospaced())
          .frame(minHeight: 320)
          .focused($editing)
          .accessibilityIdentifier("promptEditor")
      } footer: {
        Text("This is OpenWhispr's prompt, for a model on your own server. Text Edit on this iPhone was made to work with one short line of its own, and gets that until you change the prompt here. Your own prompt then goes to both, and Text Edit usually does worse with it.")
      }
      Section {
        Button("Reset to default", role: .destructive) { asking = true }
          .disabled(form.settings.customCleanupPrompt == nil)
      }
    }
    .navigationTitle("Cleanup prompt")
    .navigationBarTitleDisplayMode(.inline)
    .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { editing = false } } }
    .confirmationDialog("Throw away your own prompt?", isPresented: $asking, titleVisibility: .visible) {
      Button("Reset to default", role: .destructive) {
        editing = false
        form.settings.resetCleanupPrompt()
        form.refresh()
      }
    }
  }
}

struct WordListView: View {
  @ObservedObject private var form = SettingsForm.shared
  @ViewState private var word = ""
  @FocusState private var typing: Bool

  var body: some View {
    List {
      Section {
        HStack {
          TextField("Name or term", text: $word)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .focused($typing)
            .onSubmit(add)
            .accessibilityIdentifier("newWord")
          Button("Add", action: add).disabled(trimmed.isEmpty)
        }
      } footer: {
        Text("Names and terms, spelled the way you want them. Dictation then writes them like that. Cleanup on this iPhone takes in the first 100.")
      }
      Section {
        ForEach(form.settings.wordList, id: \.self) { Text($0) }
          .onDelete { form.binding(\.wordList).wrappedValue.remove(atOffsets: $0) }
      }
    }
    .navigationTitle("Word list")
    .navigationBarTitleDisplayMode(.inline)
    .toolbar { EditButton().disabled(form.settings.wordList.isEmpty) }
  }

  private var trimmed: String { word.trimmingCharacters(in: .whitespacesAndNewlines) }

  private func add() {
    guard !trimmed.isEmpty else { return }
    // The same word in another spelling takes the old one's place.
    let others = form.settings.wordList.filter { $0.caseInsensitiveCompare(trimmed) != .orderedSame }
    form.binding(\.wordList).wrappedValue = [trimmed] + others
    word = ""
    typing = true
  }
}
