import UIKit

/// The Dictate key at the end of the suggestions, where Hex has its own: a tap or a hold dictates (lifting after a hold
/// finishes, as on the dictation bar), and a slide opens the language and the mode.
@MainActor
final class DictateKey: UIControl {
  var onDictate: (() -> Void)?
  var onRelease: (() -> Void)?
  var onSlide: (() -> Void)?
  var palette = FullKeyboardPalette(isDark: false) { didSet { icon.tintColor = palette.textBase } }
  /// The middle of the suggestions' line, in this view.
  var centerY: CGFloat? { didSet { setNeedsLayout() } }

  private let icon = UIImageView(image: UIImage(
    systemName: "mic.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 19, weight: .medium)))
  private var gesture = HexKeyGesture()
  private var hold: DispatchWorkItem?

  override init(frame: CGRect) {
    super.init(frame: frame)
    icon.contentMode = .center
    addSubview(icon)
    isAccessibilityElement = true
    accessibilityTraits = .button
    accessibilityLabel = "Dictate"
    accessibilityIdentifier = "fullKeyboardDictate"
    accessibilityCustomActions = [
      UIAccessibilityCustomAction(name: "Language and mode") { [weak self] _ in
        self?.onSlide?()
        return true
      },
    ]
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }

  override var isHighlighted: Bool { didSet { icon.alpha = isHighlighted ? 0.4 : 1 } }

  override func layoutSubviews() {
    super.layoutSubviews()
    icon.sizeToFit()
    icon.center = CGPoint(x: bounds.midX, y: centerY ?? bounds.midY)
  }

  override func accessibilityActivate() -> Bool {
    onDictate?()
    return true
  }

  override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
    gesture.touchDown(at: touch.location(in: self))
    isHighlighted = true
    hold?.cancel()
    let work = DispatchWorkItem { [weak self] in
      guard let self, self.gesture.holdElapsed() == .hold else { return }
      self.isHighlighted = false
      self.onDictate?()
    }
    hold = work
    DispatchQueue.main.asyncAfter(deadline: .now() + HexKeyGesture.holdDuration, execute: work)
    return true
  }

  override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
    if gesture.touchMoved(to: touch.location(in: self)) == .openMenu {
      endHold()
      onSlide?()
    }
    return true
  }

  override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
    endHold()
    switch gesture.touchUp() {
    case .tap: onDictate?()
    case .release: onRelease?()
    default: break
    }
  }

  override func cancelTracking(with event: UIEvent?) {
    endHold()
    gesture.cancel()  // a hold that already dictates goes on: Done finishes it
  }

  private func endHold() {
    hold?.cancel()
    hold = nil
    isHighlighted = false
  }
}
