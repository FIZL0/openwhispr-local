import UIKit

enum KeyboardColor {
  static let panel = UIColor(red: 0.082, green: 0.094, blue: 0.114, alpha: 1)  // the app icon's background
  static let strip = UIColor(white: 1, alpha: 0.07)
  static let key = UIColor(white: 1, alpha: 0.16)
  static let keyPressed = UIColor(white: 1, alpha: 0.32)
  static let accent = UIColor(red: 0.298, green: 0.761, blue: 0.627, alpha: 1)  // the app icon's cursor
  /// The Dictate button while the microphone records: clearly brighter than `accent`.
  static let live = UIColor(red: 0.49, green: 1, blue: 0.86, alpha: 1)
  static let secondaryText = UIColor(white: 1, alpha: 0.7)
}

/// One key of the bottom row. A key that repeats does so while it is held down.
final class KeyboardKey: UIButton {
  private static let repeatDelay: TimeInterval = 0.45
  private static let repeatInterval: TimeInterval = 0.09

  private let action: (() -> Void)?
  private var timer: Timer?

  /// `name` is what VoiceOver says. Without an action the key does what its owner adds as targets (the globe).
  init(
    title: String? = nil, symbol: String? = nil, name: String, repeats: Bool = false, action: (() -> Void)? = nil
  ) {
    self.action = action
    super.init(frame: .zero)
    setTitle(title, for: .normal)
    setTitleColor(.white, for: .normal)
    titleLabel?.font = .systemFont(ofSize: (title?.count ?? 0) > 1 ? 15 : 21)
    if let symbol {
      setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 17)), for: .normal)
    }
    tintColor = .white
    backgroundColor = KeyboardColor.key
    layer.cornerRadius = 7
    layer.cornerCurve = .continuous
    accessibilityLabel = name
    guard action != nil else { return }
    addTarget(self, action: #selector(stopRepeating), for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])
    // Deleting starts at once, so that holding can repeat it; the others type when the finger lifts.
    addTarget(self, action: #selector(fire), for: repeats ? .touchDown : .touchUpInside)
    if repeats { addTarget(self, action: #selector(startRepeating), for: .touchDown) }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("not made from a storyboard") }

  override var isHighlighted: Bool {
    didSet { backgroundColor = isHighlighted ? KeyboardColor.keyPressed : KeyboardColor.key }
  }

  /// VoiceOver's double tap sends no touches.
  override func accessibilityActivate() -> Bool {
    guard let action else { return super.accessibilityActivate() }
    action()
    return true
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    if window == nil { stopRepeating() }
  }

  @objc private func fire() { action?() }

  @objc private func startRepeating() {
    stopRepeating()
    timer = Timer.scheduledTimer(withTimeInterval: Self.repeatDelay, repeats: false) { [weak self] _ in
      self?.timer = Timer.scheduledTimer(withTimeInterval: Self.repeatInterval, repeats: true) { [weak self] _ in
        self?.action?()
      }
    }
  }

  @objc private func stopRepeating() {
    timer?.invalidate()
    timer = nil
  }
}
