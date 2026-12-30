import UIKit

// The few names that Hex's keyboard files take from the rest of Hex.

/// Where Hex's files keep their switches: in the dictation
/// keyboard's own settings, which no other app has, and not in the App Group.
nonisolated enum KeyboardBridge {
  nonisolated(unsafe) static let sharedDefaults: UserDefaults? = .standard
}

/// Only for Hex's "Switch dictation too", which this keyboard does not have.
nonisolated enum DictationLanguageSwitch {
  static func spanish(forRegion region: String?) -> String { "es-ES" }
  static func supportedMatch(for identifier: String, in supported: [String], region: String?) -> String? { nil }
}

/// Hex's strip can offer the clipboard. This keyboard never reads it, and never makes an offer.
nonisolated enum KeyboardClipboardOffer: Equatable {
  case paste, dictation
  case code(canPaste: Bool, opensList: Bool), passwords(canPaste: Bool, opensList: Bool)
  var canPaste: Bool { false }
  var leadsToAppleKeyboard: Bool { false }
  var opensList: Bool? { nil }
}

/// Hex keeps this beside its typing logs, but the keys use it too. As in Hex.
nonisolated enum TypingLogTraits {
  /// UIKit says a field always has one, yet returns nil early on, and Swift stops on that. So it is asked by name.
  static func documentIdentifier(of proxy: AnyObject) -> UUID? {
    guard let object = proxy as? NSObject, object.responds(to: NSSelectorFromString("documentIdentifier")) else { return nil }
    return object.value(forKey: "documentIdentifier") as? UUID
  }
}

nonisolated enum LiveFieldTyping {
  /// Fields whose words autocorrect does not go back to. As in Hex.
  static let privateContent: Set<UITextContentType> = [.password, .newPassword, .oneTimeCode, .creditCardNumber]
}

// The end of Hex's TrackpadCursor.swift. The rest of that file is in Sources/Keyboard, for both keyboards.
extension KeyboardTextTarget {
  var documentContextAfterInput: String? { nil }
}

extension DocumentProxyTextTarget {
  var documentContextAfterInput: String? { proxy()?.documentContextAfterInput }
}
