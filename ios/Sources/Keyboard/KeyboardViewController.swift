import UIKit

/// Spike keyboard: proves the appex loads from PlugIns/, shows the system globe key when iOS asks for it, inserts
/// text, and reaches the App Group. The real Hex-style keyboard comes later (spec, "Goals").
@objc(KeyboardViewController)
final class KeyboardViewController: UIInputViewController {
  private let status = UILabel()
  private let globe = UIButton(type: .system)

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = UIColor(white: 0.11, alpha: 1)

    let title = UILabel()
    title.text = "OpenWhispr Local (spike)"
    title.textColor = .white
    title.font = .boldSystemFont(ofSize: 15)

    status.textColor = UIColor(white: 0.7, alpha: 1)
    status.font = .systemFont(ofSize: 12)
    status.numberOfLines = 2
    if let group = AppGroup.resolved {
      AppGroup.defaults?.set(Date().timeIntervalSince1970, forKey: AppGroup.keyboardSeenKey)
      status.text = "App Group: \(group.id)\nFull Access: \(hasFullAccess ? "on" : "off")"
    } else {
      status.text = "App Group: none (\(AppGroup.candidates.joined(separator: ", ")))\nFull Access: \(hasFullAccess ? "on" : "off")"
    }

    globe.setImage(UIImage(systemName: "globe"), for: .normal)
    globe.tintColor = .white
    globe.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)

    let hello = key("Insert test text") { [weak self] in self?.textDocumentProxy.insertText("OpenWhispr Local keyboard works. ") }
    let space = key("space") { [weak self] in self?.textDocumentProxy.insertText(" ") }
    let back = key("⌫") { [weak self] in self?.textDocumentProxy.deleteBackward() }

    let keys = UIStackView(arrangedSubviews: [globe, hello, space, back])
    keys.spacing = 8
    keys.distribution = .fill
    let stack = UIStackView(arrangedSubviews: [title, status, keys])
    stack.axis = .vertical
    stack.spacing = 8
    stack.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
      stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
      stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 10),
      stack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -10),
      view.heightAnchor.constraint(equalToConstant: 180),
    ])
  }

  override func viewWillLayoutSubviews() {
    super.viewWillLayoutSubviews()
    globe.isHidden = !needsInputModeSwitchKey
  }

  private func key(_ title: String, _ action: @escaping () -> Void) -> UIButton {
    let b = UIButton(type: .system, primaryAction: UIAction { _ in action() })
    b.setTitle(title, for: .normal)
    b.setTitleColor(.white, for: .normal)
    b.backgroundColor = UIColor(white: 0.25, alpha: 1)
    b.layer.cornerRadius = 6
    b.contentEdgeInsets = UIEdgeInsets(top: 10, left: 12, bottom: 10, right: 12)
    return b
  }
}
