import UIKit

/// The languages to pick from, in two columns over the whole keyboard. A menu can't do it: iOS keeps a keyboard's menus
/// inside the keyboard, which leaves room for one or two rows.
final class LanguageList: UIView {
  /// Tall enough for five rows and a part of the next, which shows that there is more.
  static let height: CGFloat = 290
  private static let columns = 2

  private let scroll = UIScrollView()
  private weak var current: UIView?

  init(
    languages: [DictationLanguage], current code: String, pick: @escaping (DictationLanguage) -> Void,
    close: @escaping () -> Void
  ) {
    super.init(frame: .zero)
    backgroundColor = KeyboardColor.panel
    accessibilityViewIsModal = true

    let title = UILabel()
    title.text = "Language"
    title.font = .systemFont(ofSize: 16, weight: .semibold)
    title.textColor = .white
    title.accessibilityTraits = .header
    let closeKey = KeyboardKey(symbol: "xmark", name: "Close", action: close)

    let rows = UIStackView()
    rows.axis = .vertical
    rows.spacing = 6
    for start in stride(from: 0, to: languages.count, by: Self.columns) {
      let row = UIStackView()
      row.spacing = 6
      row.distribution = .fillEqually
      for i in start..<start + Self.columns {
        guard i < languages.count else { row.addArrangedSubview(UIView()); continue }
        let language = languages[i]
        let key = KeyboardKey(title: language.label, name: language.label) { pick(language) }
        key.titleLabel?.adjustsFontSizeToFitWidth = true
        key.heightAnchor.constraint(equalToConstant: 40).isActive = true
        if language.code == code {
          key.layer.borderWidth = 2
          key.layer.borderColor = KeyboardColor.accent.cgColor
          key.accessibilityTraits.insert(.selected)
          current = key
        }
        row.addArrangedSubview(key)
      }
      rows.addArrangedSubview(row)
    }

    scroll.contentInsetAdjustmentBehavior = .never
    if #available(iOS 26, *) { scroll.topEdgeEffect.isHidden = true }  // it blurs the first row
    scroll.addSubview(rows)
    for part in [title, closeKey, scroll] { addSubview(part) }
    for part in [title, closeKey, scroll, rows] { part.translatesAutoresizingMaskIntoConstraints = false }
    NSLayoutConstraint.activate([
      closeKey.topAnchor.constraint(equalTo: topAnchor, constant: 8),
      closeKey.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
      closeKey.widthAnchor.constraint(equalToConstant: 44),
      closeKey.heightAnchor.constraint(equalToConstant: 34),
      title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
      title.centerYAnchor.constraint(equalTo: closeKey.centerYAnchor),
      scroll.topAnchor.constraint(equalTo: closeKey.bottomAnchor, constant: 8),
      scroll.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
      scroll.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
      scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
      rows.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
      rows.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -6),
      rows.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
      rows.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
      rows.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("not made from a storyboard") }

  /// The keyboard grows to the list's height after the list is there: each new size brings the picked language into view.
  override func layoutSubviews() {
    super.layoutSubviews()
    scroll.layoutIfNeeded()
    guard let current else { return }
    let middle = current.convert(current.bounds, to: scroll).midY
    let end = max(0, scroll.contentSize.height - scroll.bounds.height)
    scroll.contentOffset.y = min(end, max(0, middle - scroll.bounds.height / 2))
  }
}
