import UIKit

/// The full keyboard's keys for VoiceOver. Hex draws them all in one view, which has nothing for VoiceOver to find, so each
/// key gets an element here. Dictate and the globe are controls of their own and are not among them.
@MainActor
final class KeyElements {
  private let plane: KeyboardKeyPlaneView
  private var elements: [KeyKind: KeyElement] = [:]
  private var revision: Int?

  init(plane: KeyboardKeyPlaneView) { self.plane = plane }

  /// After every change of the keys. An element reads its key's name, place and state when VoiceOver asks, so there is only
  /// work here when the keys themselves are others: another page, language or size. A key that stays keeps its element,
  /// and with it VoiceOver's cursor.
  func sync() {
    guard revision != plane.engine.layoutRevision else { return }
    revision = plane.engine.layoutRevision
    let keys = plane.engine.layout.keys.filter { $0.kind != .hex && $0.kind != .globe }
      .sorted { ($0.row, $0.frame.minX) < ($1.row, $1.frame.minX) }
    let old = elements
    elements = [:]
    plane.accessibilityElements = keys.map { key in
      let element = old[key.kind] ?? KeyElement(kind: key.kind, plane: plane)
      element.onPress = { [weak self] in self?.press($0) }
      elements[key.kind] = element
      return element
    }
  }

  /// A tap on the middle of the key, as a finger's: with its click, autocorrect and all.
  private func press(_ element: KeyElement) {
    guard let key = element.key else { return }
    let middle = CGPoint(x: key.frame.midX, y: key.frame.midY)
    let before = revision
    plane.began(id: Self.touch, sample: TypingLogTouchSample(point: middle, timestamp: CACurrentMediaTime()))
    plane.ended(id: Self.touch, sample: TypingLogTouchSample(point: middle, timestamp: CACurrentMediaTime()))
    sync()
    if plane.isHidden, let panel = (plane.superview as? FullKeyboardView)?.emoji.panel {
      // The emoji panel took the place of the keys. Without this the cursor goes to the app behind.
      return UIAccessibility.post(notification: .layoutChanged, argument: panel)
    }
    guard revision != before else { return }
    // Other keys now. The cursor stays, or goes to the key that took this one's place: ABC where 123 was.
    let next = elements[element.kind] ?? plane.engine.layout.hitTest(middle).flatMap { elements[$0.kind] }
    UIAccessibility.post(notification: .layoutChanged, argument: next)
  }

  /// Fingers count from 1.
  private static let touch = -1
}

/// One key. What it says is read from the keys at the moment VoiceOver asks.
@MainActor
final class KeyElement: UIAccessibilityElement {
  let kind: KeyKind
  private weak var plane: KeyboardKeyPlaneView?
  var onPress: ((KeyElement) -> Void)?

  init(kind: KeyKind, plane: KeyboardKeyPlaneView) {
    self.kind = kind
    self.plane = plane
    super.init(accessibilityContainer: plane)
  }

  var key: KeyboardKey? { plane?.engine.layout.key(kind) }

  override var accessibilityLabel: String? {
    get {
      guard let plane, let key else { return nil }
      switch kind {
      case .character: return KeyNames.character(plane.engine.keycapLabel(for: key))
      case .shift: return "Shift"
      case .layerSwitch(.letters): return "Letters"
      case .layerSwitch(.numbers): return "Numbers"
      case .layerSwitch(.symbols): return "Symbols"
      case .delete: return "Delete"
      case .space: return "Space"
      case .returnKey: return plane.returnStyle.accessibilityLabel
      case .emoji: return "Emoji"
      case .dismiss: return "Hide keyboard"
      case .hex, .globe: return nil
      }
    }
    set {}
  }

  override var accessibilityValue: String? {
    get { kind == .shift && plane?.engine.shift.state == .locked ? "Caps Lock" : nil }
    set {}
  }

  override var accessibilityTraits: UIAccessibilityTraits {
    get {
      var traits: UIAccessibilityTraits = .keyboardKey
      if kind == .shift, let plane, plane.engine.shift.state != .off { traits.insert(.selected) }
      if kind == .returnKey, plane?.returnIsEnabled == false { traits.insert(.notEnabled) }
      return traits
    }
    set {}
  }

  /// A letter is said in the keys' language: a German Z is "Zett".
  override var accessibilityLanguage: String? {
    get {
      guard let plane, let text = key?.character, text.first?.isLetter == true else { return nil }
      return plane.engine.language.inputModeLanguage
    }
    set {}
  }

  /// The keycap and half the gap around it.
  override var accessibilityFrame: CGRect {
    get {
      guard let plane, let key else { return .zero }
      let gap = plane.engine.layout.metrics
      let frame = key.frame.insetBy(dx: -gap.gap / 2, dy: -gap.rowGap / 2)
      return UIAccessibility.convertToScreenCoordinates(frame, in: plane)
    }
    set {}
  }

  override func accessibilityActivate() -> Bool {
    guard let onPress else { return false }
    onPress(self)
    return true
  }
}
