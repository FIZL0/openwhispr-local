// The grouping of the cards follows Hex (https://github.com/anomalyco/hex), ios/HEXMobile/Settings/ (commit 609addc).
// MIT License, Copyright (c) 2026 Christopher Langton. The full notice is in NOTICE.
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
    SettingsPageScaffold(title: "Settings") {
      SettingsCard {
        link("Keyboard", keyboard.summary) { KeyboardSetupView() }
        SettingsDivider()
        SettingsToggleRow(
          title: "Full keyboard",
          detail: form.settings.usesFullKeyboard
            ? "Dictate is at the right end of the suggestions. Slide off it for the language and the mode."
            : "Adds letter keys and emoji, with autocorrect and suggestions in eight languages.",
          isOn: form.binding(\.usesFullKeyboard))
          .accessibilityIdentifier("usesFullKeyboard")
        SettingsDivider()
        link("Models", modelsSummary) { ModelsView() }
      }

      SettingsSectionHeader(title: "Dictation")
      SettingsCard {
        link("Language", DictationLanguage.find(form.settings.language)?.label ?? form.settings.language) { LanguageView() }
        SettingsDivider()
        SettingsAdaptiveRow(
          title: "Mode",
          detail: form.settings.mode == .raw ? "Inserts the words as they were heard." : "Cleans up the words before inserting them."
        ) {
          SettingsSegments(
            items: [DictationMode.raw, .polished], selected: form.settings.mode, label: \.settingsName,
            onSelect: { form.binding(\.mode).wrappedValue = $0 })
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(minHeight: 54)
        SettingsDivider()
        SettingsToggleRow(
          title: "Clean up while I talk",
          detail: "The text comes sooner, but sentences may join a little less well. Not with your own servers.",
          isOn: form.binding(\.cleansWhileTalking))
          .accessibilityIdentifier("cleansWhileTalking")
        SettingsDivider()
        link("Word list", form.settings.wordList.isEmpty ? "Empty" : "\(form.settings.wordList.count)") { WordListView() }
      }
      CardNote("The keyboard can change the language and the mode too.")

      SettingsSectionHeader(title: "Microphone")
      SettingsCard {
        SettingsMenuRow(
          title: "Stop listening after",
          detail: "Until then the microphone stays on, ready for the next dictation.",
          choices: timeouts, name: Self.name(ofTimeout:), selection: form.binding(\.idleTimeout))
          .accessibilityIdentifier("idleTimeout")
        SettingsDivider()
        SettingsToggleRow(
          title: "Go back by itself",
          detail: "When a dictation has to open this app, it returns you to the app you were in, if it knows that one.",
          isOn: form.binding(\.returnsToHost))
          .accessibilityIdentifier("returnsToHost")
      }

      SettingsSectionHeader(title: "Cleanup")
      SettingsCard {
        // Before iOS 26 every dictation opens the app.
        if #available(iOS 26.0, *) {
          SettingsMenuRow(
            title: "With the app closed",
            detail: "The keyboard uses Text Edit 0.8B if you downloaded it, else Apple's model. Opening this app uses the model you picked here, but you leave your app and go back.",
            choices: PolishedCleanup.allCases, name: \.settingsName, selection: form.binding(\.polishedCleanup))
            .accessibilityIdentifier("polishedCleanup")
          SettingsDivider()
          if form.settings.polishedCleanup == .inApp {
            SettingsMenuRow(
              title: "Stay ready for",
              detail: "Later dictations are cleaned up without opening this app. The microphone stays off; it uses a little battery.",
              choices: AppSettings.readyTimes, name: Self.name(ofTimeout:), selection: form.binding(\.staysReadyFor))
              .accessibilityIdentifier("staysReadyFor")
            SettingsDivider()
          }
        }
        link("Cleanup prompt", form.settings.customCleanupPrompt == nil ? "Default" : "Your own") { PromptView() }
        SettingsDivider()
        SettingsMenuRow(
          title: "Free memory after",
          detail: "The cleanup model leaves memory after this long without a dictation, or when listening stops. It loads again while you speak.",
          choices: [2, 5, 15].map { TimeInterval($0 * 60) }, name: Self.name(ofTimeout:),
          selection: form.binding(\.cleanupIdleTimeout))
          .accessibilityIdentifier("cleanupIdleTimeout")
      }

      SettingsSectionHeader(title: "Your own servers")
      SettingsCard {
        link("Cleanup server", summary(of: form.settings.remoteCleanup, form.settings.remoteCleanupURL)) { ServerView(kind: .cleanup) }
        SettingsDivider()
        link("Transcription server", summary(of: form.settings.remoteTranscription, form.settings.remoteTranscriptionURL)) {
          ServerView(kind: .transcription)
        }
      }
      CardNote("Optional. With none set up, everything you dictate stays on this iPhone.")

      SettingsCard {
        Button { Setup.shared.open() } label: {
          SettingsLinkLabel(title: "Go through setup again", trailingIcon: "arrow.counterclockwise")
        }
        .accessibilityIdentifier("openSetup")
        SettingsDivider()
        NavigationLink { AboutView() } label: { SettingsLinkLabel(title: "About") }
      }
      .padding(.top, 12)
    }
    .buttonStyle(.plain)
    .onAppear(perform: refresh)
    .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in refresh() }
  }

  private func link<Page: View>(_ title: String, _ value: String, @ViewBuilder to page: @escaping () -> Page) -> some View {
    NavigationLink(destination: page) { SettingsValueLabel(title: title, value: value) }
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
    if seconds == 0 { return "Off" }
    if seconds == 3600 { return "1 hour" }
    if seconds > 3600 { return "\((seconds / 3600).formatted()) hours" }
    let minutes = seconds / 60
    return minutes == 1 ? "1 minute" : "\(minutes.formatted()) minutes"
  }
}

extension PolishedCleanup {
  fileprivate var settingsName: String { self == .inKeyboard ? "In the keyboard" : "Open the app" }
}

extension DictationMode {
  fileprivate var settingsName: String { self == .raw ? "Raw" : "Polished" }
}
