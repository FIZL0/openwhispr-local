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
    case .added: return "Added"
    case .working: return "Ready"
    }
  }
}

struct KeyboardSetupView: View {
  @ViewState private var setup = KeyboardSetup.current
  @ViewState private var text = ""

  var body: some View {
    List {
      Section {
        step(1, "Open Settings with the button below, and tap Keyboards.")
        step(2, "Turn on OpenWhispr Local.")
        step(3, "Turn on Allow Full Access, and tap Allow.")
        Button("Open Settings", action: KeyboardSetup.openSettings)
      } header: {
        Text("Add the keyboard")
      } footer: {
        Text("No Keyboards there? Go to Settings › General › Keyboard › Keyboards › Add New Keyboard › OpenWhispr Local. Then tap it in that list to allow Full Access.")
      }
      Section {
        step(4, "Tap the field, hold the globe key and pick OpenWhispr Local.")
        TextField("Try it here", text: $text, axis: .vertical).accessibilityIdentifier("setupTryField")
      } header: { Text("Try it") } footer: { Text(state) }
      Section {
        Text("iOS lets a keyboard talk to its own app only with Full Access. The keyboard uses it to start and stop dictation and to get the text back. It has no letter keys, keeps nothing you type and sends nothing anywhere.")
          .font(.footnote)
      } header: { Text("Why Full Access?") }
    }
    .navigationTitle("Keyboard")
    .navigationBarTitleDisplayMode(.inline)
    .task {
      // Neither the keyboard list nor the keyboard tells the app when something changed.
      while !Task.isCancelled {
        setup = .current
        try? await Task.sleep(for: .seconds(1))
      }
    }
  }

  private func step(_ number: Int, _ text: String) -> some View {
    Label { Text(text) } icon: { Image(systemName: "\(number).circle.fill") }
  }

  private var state: String {
    switch setup {
    case .notAdded: return "The keyboard is not added yet."
    case .added: return "The keyboard is added. It has not been opened with Full Access yet."
    case .working: return "It works: the keyboard has opened with Full Access."
    }
  }
}
