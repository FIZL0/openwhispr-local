import UIKit

/// How the dictation keyboard changes from one state to the next: things fade in their place, and
/// only the widths in the strip glide.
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
      // So that it does not fly in from a corner, nor its symbol fade in from the system's blue.
      UIView.performWithoutAnimation {
        let view = make()
        view.alpha = 0
        view.translatesAutoresizingMaskIntoConstraints = false
        addSubview(view)
        NSLayoutConstraint.activate([
          view.leadingAnchor.constraint(equalTo: leadingAnchor), view.trailingAnchor.constraint(equalTo: trailingAnchor),
          view.topAnchor.constraint(equalTo: topAnchor), view.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        layoutIfNeeded()
        layers[name] = Layer(view)
      }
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

/// A capsule as wide as what it says: its words, symbol and colour cross-fade in place. Its owner sets the width, with
/// `width(of:)`, so that what is beside it glides along.
final class FadingButton: UIControl {
  struct Face {
    var title: String?
    var symbol: String?
    var color = KeyboardColor.button
    /// What VoiceOver says; nil for the title.
    var name: String?
  }

  private static let hiddenScale: CGFloat = 0.7
  /// Left and right of the words.
  private static let margin: CGFloat = 16

  /// The end that keeps its place while the width glides: the words stay the same way from it, so they do not move.
  enum End { case leading, trailing }
  private let end: End

  private let pill = UIView()
  private let faces = FadingStack()
  private var isShown = true

  init(fixed end: End) {
    self.end = end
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
      faces.show(face.title ?? face.symbol ?? "wait", animated: isChanging) { view(of: face) }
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

  /// The width for a face: a circle when it has no words.
  static func width(of face: Face) -> CGFloat {
    guard face.title != nil else { return KeyboardShape.stripButton }
    return ceil(row(of: face).systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).width) + 2 * margin
  }

  private static func row(of face: Face) -> UIStackView {
    var parts: [UIView] = []
    if let symbol = face.symbol {
      let size = UIImage.SymbolConfiguration(pointSize: face.title == nil ? 17 : 15, weight: .medium)
      let image = UIImageView(image: UIImage(systemName: symbol, withConfiguration: size))
      image.tintColor = KeyboardColor.secondaryText
      image.contentMode = .center
      image.setContentHuggingPriority(.required, for: .horizontal)
      parts.append(image)
    }
    if let title = face.title {
      let label = UILabel()
      label.text = title
      label.font = .systemFont(ofSize: 16, weight: .semibold)
      label.textColor = KeyboardColor.text
      parts.append(label)
    }
    if parts.isEmpty {
      let spinner = UIActivityIndicatorView(style: .medium)
      spinner.color = KeyboardColor.text
      spinner.startAnimating()
      parts.append(spinner)
    }
    let row = UIStackView(arrangedSubviews: parts)
    row.spacing = 7
    row.alignment = .center
    row.translatesAutoresizingMaskIntoConstraints = false
    return row
  }

  private func view(of face: Face) -> UIView {
    let row = Self.row(of: face)
    let whole = UIView()
    whole.addSubview(row)
    let middle = Self.width(of: face) / 2
    NSLayoutConstraint.activate([
      end == .leading
        ? row.centerXAnchor.constraint(equalTo: whole.leadingAnchor, constant: middle)
        : row.centerXAnchor.constraint(equalTo: whole.trailingAnchor, constant: -middle),
      row.centerYAnchor.constraint(equalTo: whole.centerYAnchor),
    ])
    return whole
  }
}
