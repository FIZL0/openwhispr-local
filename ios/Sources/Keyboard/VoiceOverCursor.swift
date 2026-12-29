import UIKit

/// VoiceOver's cursor on the keyboard. When the button under it goes away, iOS moves it into the app behind, where a
/// double tap opens something. SwiftUI's `AccessibilityFocusState` stays nil in a keyboard, so this asks UIKit.
@MainActor
enum VoiceOverCursor {
  static func isOn(_ label: String) -> Bool {
    guard UIAccessibility.isVoiceOverRunning else { return false }
    return (UIAccessibility.focusedElement(using: .notificationVoiceOver) as? NSObject)?.accessibilityLabel == label
  }

  /// Moves it to the first of these that is there, once the change now under way is on the screen.
  static func move(to labels: [String], in view: UIView) {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak view] in
      guard let view else { return }
      for label in labels {
        guard let element = element(label, in: view) else { continue }
        return UIAccessibility.post(notification: .layoutChanged, argument: element)
      }
    }
  }

  private static func element(_ label: String, in root: NSObject) -> NSObject? {
    if let view = root as? UIView, view.isHidden { return nil }
    if root.accessibilityElementsHidden { return nil }
    if root.isAccessibilityElement { return root.accessibilityLabel == label ? root : nil }
    var parts = root.accessibilityElements as? [NSObject] ?? []
    if parts.isEmpty, let view = root as? UIView { parts = view.subviews }
    for part in parts {
      if let found = element(label, in: part) { return found }
    }
    return nil
  }
}
