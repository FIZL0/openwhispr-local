import SwiftUI
import UIKit

/// How far the person is with adding the keyboard.
enum KeyboardSetup {
  case notAdded, added, working

  static var current: KeyboardSetup {
    // The keyboard can write its last opening into the App Group only with Full Access.
    let opened = AppGroup.defaults?.double(forKey: AppGroup.keyboardSeenKey) ?? 0 > 0
    // The keyboards that are on, by bundle ID. iOS has no official way to ask; without this list we just don't know.
    let added = (UserDefaults.standard.stringArray(forKey: "AppleKeyboards") ?? [])
      .contains { $0.hasPrefix((Bundle.main.bundleIdentifier ?? "?") + ".") }
    if !added { return .notAdded }
    return opened ? .working : .added
  }

  /// The app's own page in Settings, which has Keyboards and the microphone switch.
  @MainActor static func openSettings() {
    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
  }

  var summary: String {
    switch self {
    case .notAdded: return "Not added yet"
    case .added: return "Not finished"
    case .working: return "Ready"
    }
  }
}

struct KeyboardSetupView: View {
  @ViewState private var setup = KeyboardSetup.current
  @ViewState private var text = ""
  @FocusState private var typing: Bool

  var body: some View {
    SettingsPageScaffold(title: "Keyboard") {
      SettingsSectionHeader(title: "Add the keyboard")
      SettingsCard {
        VStack(alignment: .leading, spacing: 12) {
          SettingsStep(number: 1, text: "Open Settings with the button below, and tap Keyboards.")
          SettingsStep(number: 2, text: "Turn on OpenWhispr Local.")
          SettingsStep(number: 3, text: "Turn on Allow Full Access, and tap Allow.")
        }
        .padding(16)
        SettingsDivider()
        Button(action: KeyboardSetup.openSettings) { SettingsLinkLabel(title: "Open Settings", trailingIcon: "arrow.up.right") }
          .buttonStyle(.plain)
      }
      SettingsNote("No Keyboards there? Go to Settings › General › Keyboard › Keyboards › Add New Keyboard › OpenWhispr Local. Then tap it in that list to allow Full Access.")

      SettingsSectionHeader(title: "Try it")
      SettingsCard {
        SettingsStep(number: 4, text: "Tap the field, hold the globe key and pick OpenWhispr Local.").padding(16)
        TextField("", text: $text, prompt: Text("Try it here").foregroundStyle(AppColors.textMuted), axis: .vertical)
          .font(.body)
          .foregroundStyle(AppColors.text)
          .focused($typing)
          .accessibilityLabel("Try it here")
          .padding(.vertical, 11)
          .settingsInputBox()
          .contentShape(Rectangle())
          .onTapGesture { typing = true }  // the field itself is one line high
          .padding([.horizontal, .bottom], 16)
          .accessibilityIdentifier("setupTryField")
      }
      SettingsNote(state)

      SettingsSectionHeader(title: "Why Full Access?")
      SettingsNote("iOS lets a keyboard talk to its own app only with Full Access. The keyboard uses it to start and stop dictation and to get the text back. It keeps nothing you type and sends nothing anywhere.")
    }
    .task {
      // Neither the keyboard list nor the keyboard tells the app when something changed.
      while !Task.isCancelled {
        setup = .current
        try? await Task.sleep(for: .seconds(1))
      }
    }
  }

  private var state: String {
    switch setup {
    case .notAdded: return "The keyboard is not added yet."
    case .added: return "The keyboard is added. It has not been opened with Full Access yet."
    case .working: return "It works: the keyboard has opened with Full Access."
    }
  }
}
