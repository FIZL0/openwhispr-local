import UIKit

/// How the dictation keyboard changes from one state to the next: things fade in their place, and nothing moves.
enum Fade {
  static let duration: TimeInterval = 0.2

  /// Goes on from what is on screen, so a tap in the middle of a fade makes no jump. Touches count meanwhile.
  static func run(animated: Bool, _ changes: @escaping () -> Void, then done: (() -> Void)? = nil) {
    guard animated else {
      UIView.performWithoutAnimation(changes)
      done?()
      return
    }
    UIView.animate(
      withDuration: duration, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction, .curveEaseInOut],
      animations: changes) { _ in done?() }
  }
}

/// Shows one thing at a time, each over its whole area, and cross-fades to the next.
final class FadingStack: UIView {
  private final class Layer {
    let view: UIView
    /// Counts its fades, so that the end of one that was turned around does nothing.
    var fades = 0
    init(_ view: UIView) { self.view = view }
  }

  /// What is shown, and what still fades out, by name.
  private var layers: [String: Layer] = [:]
  private(set) var shown: String?

  /// `make` is asked for the view unless the one with this name is still here. Nil shows nothing.
  func show(_ name: String?, animated: Bool, make: () -> UIView) {
    guard name != shown else { return }
    if let shown { fade(shown, to: 0, animated: animated) }
    shown = name
    guard let name else { return }
    if layers[name] == nil {
      let view = make()
      view.alpha = 0
      view.translatesAutoresizingMaskIntoConstraints = false
      addSubview(view)
      NSLayoutConstraint.activate([
        view.leadingAnchor.constraint(equalTo: leadingAnchor), view.trailingAnchor.constraint(equalTo: trailingAnchor),
        view.topAnchor.constraint(equalTo: topAnchor), view.bottomAnchor.constraint(equalTo: bottomAnchor),
      ])
      UIView.performWithoutAnimation { layoutIfNeeded() }  // so that it does not fly in from a corner
      layers[name] = Layer(view)
    }
    fade(name, to: 1, animated: animated)
  }

  private func fade(_ name: String, to alpha: CGFloat, animated: Bool) {
    guard let layer = layers[name] else { return }
    layer.fades += 1
    let fade = layer.fades
    layer.view.accessibilityElementsHidden = alpha == 0
    Fade.run(animated: animated) {
      layer.view.alpha = alpha
    } then: { [weak self] in
      guard alpha == 0, layer.fades == fade else { return }
      layer.view.removeFromSuperview()
      self?.layers[name] = nil
    }
  }
}

/// A pill of one size, whatever it says: its words, symbol and colour cross-fade in place.
final class FadingButton: UIControl {
  struct Face {
    var title: String?
    var symbol: String?
    var color = KeyboardColor.accent
    /// What VoiceOver says; nil for the title.
    var name: String?
  }

  private static let hiddenScale: CGFloat = 0.7

  private let pill = UIView()
  private let faces = FadingStack()
  private var isShown = true

  init() {
    super.init(frame: .zero)
    pill.layer.cornerCurve = .continuous
    pill.clipsToBounds = true
    for (view, parent) in [(pill, self), (faces, pill)] as [(UIView, UIView)] {
      view.isUserInteractionEnabled = false
      view.frame = parent.bounds
      view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      parent.addSubview(view)
    }
    isAccessibilityElement = true
    accessibilityTraits = .button
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("not made from a storyboard") }

  override func layoutSubviews() {
    super.layoutSubviews()
    pill.layer.cornerRadius = bounds.height / 2
  }

  override var isEnabled: Bool {
    didSet { accessibilityTraits = isEnabled ? .button : [.button, .notEnabled] }
  }

  override var isHighlighted: Bool {
    didSet {
      guard isHighlighted != oldValue else { return }
      let alpha: CGFloat = isHighlighted ? 0.7 : 1
      Fade.run(animated: true) { self.pill.alpha = alpha }
    }
  }

  /// Nil fades the button away. Its place stays empty.
  func show(_ face: Face?, animated: Bool) {
    if let face {
      // One that was quite away comes in as it will be; one that still fades out changes on its way back.
      let isChanging = animated && (layer.presentation() ?? layer).opacity > 0.01
      faces.show(face.title ?? face.symbol ?? "wait", animated: isChanging) { Self.view(of: face) }
      if pill.backgroundColor != face.color {
        Fade.run(animated: isChanging) { self.pill.backgroundColor = face.color }
      }
      accessibilityLabel = face.name ?? face.title
    }
    let isShown = face != nil
    guard isShown != self.isShown else { return }
    self.isShown = isShown
    isUserInteractionEnabled = isShown
    isAccessibilityElement = isShown
    let scale = isShown || UIAccessibility.isReduceMotionEnabled ? 1 : Self.hiddenScale
    Fade.run(animated: animated) {
      self.alpha = isShown ? 1 : 0
      self.transform = CGAffineTransform(scaleX: scale, y: scale)
    }
  }

  private static func view(of face: Face) -> UIView {
    let ink = face.color == KeyboardColor.key ? KeyboardColor.text : KeyboardColor.onAccent
    var parts: [UIView] = []
    if let symbol = face.symbol {
      let size = UIImage.SymbolConfiguration(pointSize: face.title == nil ? 14 : 13, weight: .semibold)
      let image = UIImageView(image: UIImage(systemName: symbol, withConfiguration: size))
      image.tintColor = ink
      image.contentMode = .center
      image.setContentHuggingPriority(.required, for: .horizontal)
      parts.append(image)
    }
    if let title = face.title {
      let label = UILabel()
      label.text = title
      label.font = .systemFont(ofSize: 15, weight: .semibold)
      label.textColor = ink
      label.adjustsFontSizeToFitWidth = true
      label.minimumScaleFactor = 0.7
      parts.append(label)
    }
    if parts.isEmpty {
      let spinner = UIActivityIndicatorView(style: .medium)
      spinner.color = ink
      spinner.startAnimating()
      parts.append(spinner)
    }
    let row = UIStackView(arrangedSubviews: parts)
    row.spacing = 5
    row.alignment = .center
    row.translatesAutoresizingMaskIntoConstraints = false
    let whole = UIView()
    whole.addSubview(row)
    NSLayoutConstraint.activate([
      row.centerXAnchor.constraint(equalTo: whole.centerXAnchor),
      row.centerYAnchor.constraint(equalTo: whole.centerYAnchor),
      row.leadingAnchor.constraint(greaterThanOrEqualTo: whole.leadingAnchor, constant: 8),
    ])
    return whole
  }
}
