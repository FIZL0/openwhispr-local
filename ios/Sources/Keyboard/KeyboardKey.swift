import UIKit

/// The colours of the dictation keyboard, light and dark: greys and the text's colour, no other. The keyboard paints no
/// background of its own, so everything lies on the system's. The greys are see-through: over a light app the background
/// of a dark keyboard is much lighter.
enum KeyboardColor {
  static let key = pair(light: .white, dark: UIColor(white: 1, alpha: 0.11))
  static let keyPressed = pair(
    light: UIColor(red: 0.769, green: 0.765, blue: 0.784, alpha: 1), dark: UIColor(white: 1, alpha: 0.25))
  /// A mark's key while its balloon is above it.
  static let markPressed = pair(light: UIColor(white: 0.89, alpha: 1), dark: UIColor(white: 1, alpha: 0.2))
  /// Before iOS 26 a dark one is see-through, as the background of a dark keyboard is much lighter on a light iPhone,
  /// and a keyboard's process never hears that the iPhone's look changed. This is as light as Apple's on both.
  static let balloon = pair(
    light: .white, dark: KeyboardShape.isGlass ? UIColor(white: 0.345, alpha: 1) : UIColor(white: 1, alpha: 0.3))

  /// The capsule with the dots and its buttons, a little lighter than the background.
  static let strip = pair(light: UIColor(white: 1, alpha: 0.5), dark: UIColor(white: 1, alpha: 0.05))
  /// A button in the strip.
  static let button = pair(light: UIColor(white: 0, alpha: 0.09), dark: UIColor(white: 1, alpha: 0.1))
  /// The Done button while the microphone records: it stands out clearly more than `button`.
  static let live = pair(light: UIColor(white: 0, alpha: 0.2), dark: UIColor(white: 1, alpha: 0.18))

  static let text = pair(light: .black, dark: .white)
  static let secondaryText = pair(light: UIColor(white: 0, alpha: 0.65), dark: UIColor(white: 1, alpha: 0.7))

  private static func pair(light: UIColor, dark: UIColor) -> UIColor {
    UIColor { $0.userInterfaceStyle == .dark ? dark : light }
  }
}

/// The measures of the dictation keyboard.
enum KeyboardShape {
  /// iOS 26 gave the keyboard its glass background, with round corners.
  static let isGlass: Bool = { if #available(iOS 26, *) { return true } else { return false } }()
  static let radius: CGFloat = 10
  static let keyHeight: CGFloat = 42
  static let gap: CGFloat = 5
  static let rowGap: CGFloat = 8
  /// Clear of the background's round corners: iOS adds room above the keyboard only at times.
  static let top: CGFloat = isGlass ? 12 : 8
  static let side: CGFloat = 10
  static let stripHeight: CGFloat = 52
  static let stripButton: CGFloat = 44
  static let markFont = UIFont.systemFont(ofSize: 22)
  static let wordFont = UIFont.systemFont(ofSize: 16)
  static let symbol = UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)
}

/// One key of the bottom row. A key that repeats does so while it is held down.
final class KeyboardKey: UIButton {
  private static let repeatDelay: TimeInterval = 0.45
  private static let repeatInterval: TimeInterval = 0.09

  private let action: (() -> Void)?
  /// Where the balloon with the pressed mark shows. Only the keys of marks have one, as on iOS's keyboard.
  weak var balloonHost: UIView?
  private var balloon: KeyBalloon?
  private var timer: Timer?

  /// `name` is what VoiceOver says. Without an action the key does what its owner adds as targets (the globe).
  init(
    title: String? = nil, symbol: String? = nil, name: String, repeats: Bool = false, action: (() -> Void)? = nil
  ) {
    self.action = action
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
      balloon = KeyBalloon(currentTitle ?? "", above: self, in: balloonHost)
    } else if let balloon {
      self.balloon = nil
      balloon.fadeAway()
    }
  }

  private func showPressed() {
    backgroundColor = !isHighlighted ? KeyboardColor.key
      : balloonHost == nil ? KeyboardColor.keyPressed : KeyboardColor.markPressed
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

  /// Behind a see-through balloon: what lies there is hidden, or it would show through.
  private var hole: BalloonHole?

  init(_ mark: String, above keyView: UIView, in host: UIView) {
    let key = keyView.convert(keyView.bounds, to: host)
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
      let outline = Self.outline(width: width, key: key.offsetBy(dx: -x, dy: -top))
      let color = KeyboardColor.balloon.resolvedColor(with: host.traitCollection).cgColor
      shape.path = outline
      shape.fillColor = color
      if color.alpha < 1 {
        // One at a time: two would add up where they overlap, and there is one mask.
        for case let other as KeyBalloon in host.subviews { other.removeFromSuperview() }
        var panel = keyView
        while let parent = panel.superview, parent !== host { panel = parent }
        hole = BalloonHole(outline, at: host.convert(joined.origin, to: panel), in: panel)
      }
    }
    // A shadow would show through too.
    layer.shadowOpacity = KeyboardShape.isGlass ? 0.15 : hole == nil ? 0.3 : 0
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

  override func didMoveToSuperview() {
    super.didMoveToSuperview()
    if superview == nil { hole?.close() }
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
    let duration = 0.1, delay = 0.05
    hole?.fill(duration: duration, delay: delay)
    UIView.animate(withDuration: duration, delay: delay) { self.alpha = 0 } completion: { _ in self.removeFromSuperview() }
  }
}

/// A hole in the keyboard's rows, in the shape of a balloon: the keyboard's background shows there, and nothing else.
private final class BalloonHole {
  private weak var panel: UIView?
  private let mask = CAShapeLayer()
  private let filling = CAShapeLayer()

  init(_ outline: CGPath, at origin: CGPoint, in panel: UIView) {
    self.panel = panel
    var move = CGAffineTransform(translationX: origin.x, y: origin.y)
    let around = CGMutablePath()
    around.addRect(panel.bounds.insetBy(dx: -100, dy: -100))
    around.addPath(outline, transform: move)
    mask.path = around
    mask.fillRule = .evenOdd
    filling.path = outline.copy(using: &move)
    filling.opacity = 0
    mask.addSublayer(filling)
    panel.layer.mask = mask
  }

  /// What was hidden comes back as the balloon fades.
  func fill(duration: TimeInterval, delay: TimeInterval) {
    let fade = CABasicAnimation(keyPath: "opacity")
    fade.fromValue = 0
    fade.toValue = 1
    fade.beginTime = filling.convertTime(CACurrentMediaTime(), from: nil) + delay
    fade.duration = duration
    fade.fillMode = .forwards
    fade.isRemovedOnCompletion = false
    filling.add(fade, forKey: "fill")
  }

  func close() {
    if panel?.layer.mask === mask { panel?.layer.mask = nil }
  }
}
