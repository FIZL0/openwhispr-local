import UIKit

/// The colours of iOS's own keyboard, light and dark, and the app's green. The keyboard paints no background of its
/// own, so the keys lie on the system's. From iOS 26 on they are measured on iOS 27, before that on iOS 18.
enum KeyboardColor {
  /// See-through in the dark: over a light app the background of a dark keyboard is much lighter.
  static let key = pair(light: .white, dark: UIColor(white: 1, alpha: KeyboardShape.isGlass ? 0.165 : 0.3))
  /// Space while it is pressed, and from iOS 26 on Delete and Return too. In the dark iOS's own is a little lighter
  /// (0.45), too light for white words.
  static let keyPressed = KeyboardShape.isGlass
    ? pair(light: UIColor(red: 0.769, green: 0.765, blue: 0.784, alpha: 1), dark: UIColor(white: 1, alpha: 0.38))
    : functionKey
  /// A mark's key while its balloon is above it.
  static let markPressed = KeyboardShape.isGlass
    ? pair(light: UIColor(white: 0.89, alpha: 1), dark: UIColor(white: 1, alpha: 0.33)) : key
  static let balloon = pair(light: .white, dark: UIColor(white: KeyboardShape.isGlass ? 0.345 : 0.42, alpha: 1))
  /// Delete, Return and the globe. From iOS 26 on they look like the other keys.
  static let functionKey = KeyboardShape.isGlass
    ? key : pair(light: UIColor(red: 0.67, green: 0.69, blue: 0.73, alpha: 1), dark: UIColor(white: 1, alpha: 0.11))
  static let functionKeyPressed = KeyboardShape.isGlass ? keyPressed : key
  static let text = pair(light: .black, dark: .white)
  static let secondaryText = pair(light: UIColor(white: 0, alpha: 0.65), dark: UIColor(white: 1, alpha: 0.7))

  /// The app's green, the app icon's cursor. Only the Dictate button has it.
  static let accent = UIColor(red: 0.298, green: 0.761, blue: 0.627, alpha: 1)
  /// The Dictate button while the microphone records: it stands out clearly more than `accent`.
  static let live = pair(
    light: UIColor(red: 0, green: 0.66, blue: 0.47, alpha: 1), dark: UIColor(red: 0.49, green: 1, blue: 0.86, alpha: 1))
  /// Words on the green, in light and dark: the app icon's background.
  static let onAccent = UIColor(red: 0.082, green: 0.094, blue: 0.114, alpha: 1)

  private static func pair(light: UIColor, dark: UIColor) -> UIColor {
    UIColor { $0.userInterfaceStyle == .dark ? dark : light }
  }
}

/// The measures of iOS's own keyboard on this iOS version.
enum KeyboardShape {
  /// iOS 26 gave the keyboard its glass background, and keys that are rounder and have no shadow.
  static let isGlass: Bool = { if #available(iOS 26, *) { return true } else { return false } }()
  static let radius: CGFloat = isGlass ? 8.5 : 5
  static let keyHeight: CGFloat = isGlass ? 43 : 42
  static let gap: CGFloat = 6
  static let rowGap: CGFloat = 11
  /// Clear of the background's round corners: iOS adds room above the keyboard only at times.
  static let top: CGFloat = isGlass ? 12 : 8
  static let side: CGFloat = isGlass ? 20 / 3 : 3
  static let markFont = UIFont.systemFont(ofSize: 22)
  static let wordFont = UIFont.systemFont(ofSize: isGlass ? 18 : 16)
  static let symbol = UIImage.SymbolConfiguration(pointSize: isGlass ? 19.5 : 20.5)

  /// The sharp line below a key, before iOS 26.
  static func addEdge(to key: UIView) {
    guard !isGlass else { return }
    let edge = KeyEdge(frame: key.bounds)
    edge.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    key.insertSubview(edge, at: 0)
  }
}

/// The line below a key before iOS 26. Not the layer's own shadow: that would show through a dark key.
private final class KeyEdge: UIView {
  override class var layerClass: AnyClass { CAShapeLayer.self }

  override init(frame: CGRect) {
    super.init(frame: frame)
    isUserInteractionEnabled = false
    (layer as? CAShapeLayer)?.fillColor = UIColor(white: 0, alpha: 0.35).cgColor
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("not made from a storyboard") }

  override func layoutSubviews() {
    super.layoutSubviews()
    let key = UIBezierPath(roundedRect: bounds, cornerRadius: KeyboardShape.radius).cgPath
    var down = CGAffineTransform(translationX: 0, y: 1)
    (layer as? CAShapeLayer)?.path = key.copy(using: &down)?.subtracting(key)
  }
}

/// One key of the bottom row. A key that repeats does so while it is held down.
final class KeyboardKey: UIButton {
  private static let repeatDelay: TimeInterval = 0.45
  private static let repeatInterval: TimeInterval = 0.09

  private let action: (() -> Void)?
  private let isFunction: Bool
  /// Where the balloon with the pressed mark shows. Only the keys of marks have one, as on iOS's keyboard.
  weak var balloonHost: UIView?
  private var balloon: KeyBalloon?
  private var timer: Timer?

  /// `name` is what VoiceOver says. Without an action the key does what its owner adds as targets (the globe).
  init(
    title: String? = nil, symbol: String? = nil, name: String, repeats: Bool = false, action: (() -> Void)? = nil
  ) {
    self.action = action
    isFunction = symbol != nil
    super.init(frame: .zero)
    setTitle(title, for: .normal)
    setTitleColor(KeyboardColor.text, for: .normal)
    titleLabel?.font = (title?.count ?? 0) > 1 ? KeyboardShape.wordFont : KeyboardShape.markFont
    if let symbol {
      let image = UIImage(systemName: symbol, withConfiguration: KeyboardShape.symbol)
      setImage(image, for: .normal)
      // iOS fills Delete while it is pressed. With no picture of its own for that, a button would dim it.
      let filled = symbol == "delete.left" ? UIImage(systemName: symbol + ".fill", withConfiguration: KeyboardShape.symbol) : nil
      setImage((filled ?? image)?.withRenderingMode(.alwaysTemplate), for: .highlighted)
    }
    tintColor = KeyboardColor.text
    showPressed()
    KeyboardShape.addEdge(to: self)
    layer.cornerRadius = KeyboardShape.radius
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
    didSet {
      showPressed()
      if isHighlighted != oldValue { showBalloon(isHighlighted) }
    }
  }

  private func showBalloon(_ isPressed: Bool) {
    if isPressed, let balloonHost {
      balloon?.removeFromSuperview()
      balloon = KeyBalloon(currentTitle ?? "", above: convert(bounds, to: balloonHost), in: balloonHost)
    } else if let balloon {
      self.balloon = nil
      balloon.fadeAway()
    }
  }

  private func showPressed() {
    backgroundColor = isFunction
      ? (isHighlighted ? KeyboardColor.functionKeyPressed : KeyboardColor.functionKey)
      : (isHighlighted ? (balloonHost == nil ? KeyboardColor.keyPressed : KeyboardColor.markPressed) : KeyboardColor.key)
  }

  /// Marks the key as the picked one, at its right end.
  func addCheckmark() {
    let mark = UIImageView(image: UIImage(systemName: "checkmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)))
    mark.translatesAutoresizingMaskIntoConstraints = false
    addSubview(mark)
    NSLayoutConstraint.activate([
      mark.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
      mark.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
  }

  /// VoiceOver's double tap sends no touches.
  override func accessibilityActivate() -> Bool {
    guard let action else { return super.accessibilityActivate() }
    action()
    return true
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    guard window == nil else { return }
    stopRepeating()
    balloon?.removeFromSuperview()
    balloon = nil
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

/// The pressed mark, large, above its key: the finger hides the key itself. Before iOS 26 it is joined to the key.
private final class KeyBalloon: UIView {
  private static let height: CGFloat = 67
  private static let widerThanKey: CGFloat = 24
  private static let above: CGFloat = 3
  /// Before iOS 26: how high the wide part is, and the part that narrows to the key.
  private static let head: CGFloat = 50
  private static let neck: CGFloat = 14

  override class var layerClass: AnyClass { CAShapeLayer.self }

  init(_ mark: String, above key: CGRect, in host: UIView) {
    let width = key.width + Self.widerThanKey
    let x = min(max(key.midX - width / 2, 2), host.bounds.width - width - 2)
    let glass = CGRect(x: x, y: max(0, key.minY - Self.above - Self.height), width: width, height: Self.height)
    let top = key.minY - Self.neck - Self.head
    let joined = CGRect(x: x, y: top, width: width, height: key.maxY - top)
    super.init(frame: KeyboardShape.isGlass ? glass : joined)
    isUserInteractionEnabled = false
    accessibilityElementsHidden = true
    if KeyboardShape.isGlass {
      backgroundColor = KeyboardColor.balloon
      layer.cornerRadius = 14
      layer.cornerCurve = .continuous
    } else if let shape = layer as? CAShapeLayer {
      shape.path = Self.outline(width: width, key: key.offsetBy(dx: -x, dy: -top))
      shape.fillColor = KeyboardColor.balloon.resolvedColor(with: host.traitCollection).cgColor
    }
    layer.shadowOpacity = KeyboardShape.isGlass ? 0.15 : 0.3
    layer.shadowRadius = KeyboardShape.isGlass ? 8 : 0.7
    layer.shadowOffset = CGSize(width: 0, height: KeyboardShape.isGlass ? 2 : 0)
    let label = UILabel(frame: KeyboardShape.isGlass ? bounds : CGRect(x: 0, y: 3, width: width, height: Self.head))
    label.text = mark
    label.font = KeyboardShape.isGlass ? .systemFont(ofSize: 36, weight: .medium) : .systemFont(ofSize: 38, weight: .light)
    label.textColor = KeyboardColor.text
    label.textAlignment = .center
    addSubview(label)
    host.addSubview(self)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("not made from a storyboard") }

  private static func outline(width: CGFloat, key: CGRect) -> CGPath {
    let r: CGFloat = 10, k = KeyboardShape.radius
    let bend = (head + key.minY) / 2
    let path = UIBezierPath()
    path.move(to: CGPoint(x: 0, y: r))
    path.addArc(withCenter: CGPoint(x: r, y: r), radius: r, startAngle: .pi, endAngle: 1.5 * .pi, clockwise: true)
    path.addArc(withCenter: CGPoint(x: width - r, y: r), radius: r, startAngle: 1.5 * .pi, endAngle: 0, clockwise: true)
    path.addLine(to: CGPoint(x: width, y: head - r))
    path.addCurve(to: CGPoint(x: key.maxX, y: key.minY + k), controlPoint1: CGPoint(x: width, y: bend),
                  controlPoint2: CGPoint(x: key.maxX, y: bend))
    path.addArc(withCenter: CGPoint(x: key.maxX - k, y: key.maxY - k), radius: k, startAngle: 0, endAngle: .pi / 2, clockwise: true)
    path.addArc(withCenter: CGPoint(x: key.minX + k, y: key.maxY - k), radius: k, startAngle: .pi / 2, endAngle: .pi, clockwise: true)
    path.addLine(to: CGPoint(x: key.minX, y: key.minY + k))
    path.addCurve(to: CGPoint(x: 0, y: head - r), controlPoint1: CGPoint(x: key.minX, y: bend),
                  controlPoint2: CGPoint(x: 0, y: bend))
    path.close()
    return path.cgPath
  }

  /// Not at once, so that a quick tap shows it too.
  func fadeAway() {
    UIView.animate(withDuration: 0.1, delay: 0.05) { self.alpha = 0 } completion: { _ in self.removeFromSuperview() }
  }
}
