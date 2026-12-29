import UIKit

/// The rows of the Dictation keyboard with the app's own `KeyboardKey.swift`, and above them the looks iOS reports.
@objc(KeyboardViewController)
final class KeyboardViewController: UIInputViewController {
  private let looks = UILabel()

  override func viewDidLoad() {
    super.viewDidLoad()
    looks.font = .systemFont(ofSize: 10)
    looks.numberOfLines = 2
    looks.textColor = KeyboardColor.text
    let strip = UIView()
    strip.backgroundColor = KeyboardColor.strip
    strip.layer.cornerRadius = KeyboardShape.stripHeight / 2
    // Stands for the dots: what lies behind a balloon must not show through it.
    let dots = UILabel(frame: CGRect(x: 10, y: 0, width: 335, height: KeyboardShape.stripHeight))
    dots.text = String(repeating: "\u{25CF} ", count: 30)
    dots.lineBreakMode = .byClipping
    dots.textColor = KeyboardColor.text
    strip.addSubview(dots)
    let globe = KeyboardKey(symbol: "globe", name: "Next Keyboard")
    globe.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
    let marks = [",", ".", "?", "!", "'", "\""].map { mark -> KeyboardKey in
      let key = KeyboardKey(title: mark, name: mark) { [weak self] in self?.textDocumentProxy.insertText(mark) }
      key.balloonHost = view
      return key
    }
    let keys = UIStackView(arrangedSubviews: [globe] + marks)
    keys.spacing = KeyboardShape.gap
    keys.distribution = .fillEqually
    let stack = UIStackView(arrangedSubviews: [looks, strip, keys])
    stack.axis = .vertical
    stack.spacing = KeyboardShape.rowGap
    stack.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(stack)
    NSLayoutConstraint.activate([
      looks.heightAnchor.constraint(equalToConstant: 34),
      strip.heightAnchor.constraint(equalToConstant: KeyboardShape.stripHeight),
      keys.heightAnchor.constraint(equalToConstant: KeyboardShape.keyHeight),
      stack.topAnchor.constraint(equalTo: view.topAnchor, constant: KeyboardShape.top),
      stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: KeyboardShape.side),
      stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -KeyboardShape.side),
      stack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -8),
    ])
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    let started = Int(Date().timeIntervalSince1970) % 10000
    Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] timer in
      guard let self, self.view.window != nil else { return timer.invalidate() }
      func name(_ t: UITraitCollection?) -> String { t.map { $0.userInterfaceStyle == .dark ? "dark" : "light" } ?? "none" }
      let asked = self.textDocumentProxy.keyboardAppearance == .dark ? "dark" : "default"
      self.looks.text = "p\(getpid()) t\(started) screen \(name(UIScreen.main.traitCollection)) window "
        + "\(name(self.view.window?.traitCollection)) view \(name(self.traitCollection)) "
        + "current \(name(.current)) asks \(asked)\nscene \(name(self.view.window?.windowScene?.traitCollection)) "
        + "scene.screen \(name(self.view.window?.windowScene?.screen.traitCollection)) "
        + "new view \(name(UIView().traitCollection)) new window \(name(UIWindow().traitCollection)) "
        + "parent \(name(self.parent?.traitCollection))"
    }
  }
}
