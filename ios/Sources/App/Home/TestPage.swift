import SwiftUI
import UIKit

/// For tools/device-test.sh: a field to type in with the keyboard, and what shows that the App Group is shared. Only in
/// a test build, and only when it was opened with `-testPage`: without that a test build has the real home screen.
struct TestPage: View {
  static let isShown = TestInput.isTestBuild && ProcessInfo.processInfo.arguments.contains("-testPage")

  @ViewState private var text = ""
  @ViewState private var keyboardSeen = Self.lastOpened

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      TextField("Test field", text: $text).accessibilityIdentifier("tryField")
      if DarkKeyboardField.isAsked { DarkKeyboardField() }
      VStack(alignment: .leading) {
        Text(AppGroup.resolved.map { "App Group: \($0.id)" } ?? "App Group: none (\(AppGroup.candidates.joined(separator: ", ")))")
        Text("Keyboard last opened: \(keyboardSeen)")
      }
      .font(.footnote)
      .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
        keyboardSeen = Self.lastOpened
      }
    }
    .foregroundStyle(AppColors.text)
    .padding(16)
    .background(AppColors.card, in: RoundedRectangle(cornerRadius: HexTheme.cardRadius, style: .continuous))
  }

  private static var lastOpened: String {
    guard let time = AppGroup.defaults?.double(forKey: AppGroup.keyboardSeenKey), time > 0 else { return "not yet" }
    return DateFormatter.localizedString(from: Date(timeIntervalSince1970: time), dateStyle: .short, timeStyle: .medium)
  }

  /// With the test input option on (TestInput), takes the wav the way a dictation would take the microphone, and logs
  /// what arrived.
  @MainActor
  static func checkTestInput() {
    guard let wav = TestInput.wav else { return }
    Task {
      do {
        var seconds = 0.0, peak: Float = 0
        for await buffer in try TestInput.buffers(of: wav) {
          seconds += Double(buffer.frameLength) / buffer.format.sampleRate
          if let samples = buffer.floatChannelData?[0] {
            for i in 0..<Int(buffer.frameLength) { peak = max(peak, abs(samples[i])) }
          }
        }
        AppLog.shared.add(String(format: "test input %@: %.1f s captured, peak %.2f", wav.lastPathComponent, seconds, peak))
      } catch {
        AppLog.shared.add("test input FAILED: \(error.localizedDescription)")
      }
    }
  }
}

/// A text field that asks for a dark keyboard, whatever the iPhone's own look (`-testDarkKeyboard`). SwiftUI's fields
/// can't ask.
private struct DarkKeyboardField: UIViewRepresentable {
  static let isAsked = ProcessInfo.processInfo.arguments.contains("-testDarkKeyboard")

  func makeUIView(context: Context) -> UITextField {
    let field = UITextField()
    field.placeholder = "Dark keyboard"
    field.keyboardAppearance = .dark
    field.accessibilityIdentifier = "darkField"
    return field
  }

  func updateUIView(_ field: UITextField, context: Context) {}
}
