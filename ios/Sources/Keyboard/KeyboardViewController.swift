import UIKit

/// The dictation keyboard: a compact dark panel with no letter keys. From the top: the app's icon and the language and
/// mode pickers, the waveform with the Dictate button, and a row of keys. `DictationRemote` does the dictating.
@objc(KeyboardViewController)
final class KeyboardViewController: UIInputViewController {
  private static let hintSeconds: TimeInterval = 4
  private static let needsFullAccess = "To dictate, allow Full Access for this keyboard in Settings."

  private let settings = AppSettings.shared
  private lazy var remote = DictationRemote(
    channel: IPCChannel(defaults: AppGroup.defaults ?? .standard, notifier: DarwinNotifier()),
    defaults: AppGroup.defaults ?? .standard, settings: settings, results: .shared)

  private let languageButton = UIButton(type: .system)
  private let modePicker = UISegmentedControl()
  private let waveform = WaveformView()
  private let message = UILabel()
  private let dictateButton = UIButton(type: .system)
  private let globe = KeyboardKey(symbol: "globe", name: "Next keyboard")

  private var languageList: LanguageList?
  private var panelBottom: NSLayoutConstraint?

  private var ticker: Timer?
  private var hint: String?
  private var hintTimer: Timer?

  // MARK: - Coming and going

  override func viewDidLoad() {
    super.viewDidLoad()
    AppGroup.defaults?.set(Date().timeIntervalSince1970, forKey: AppGroup.keyboardSeenKey)
    overrideUserInterfaceStyle = .dark
    view.backgroundColor = KeyboardColor.panel
    layOut()

    remote.onChange = { [weak self] in self?.refresh() }
    remote.onLevels = { [weak self] in
      guard let self else { return }
      self.waveform.levels = self.remote.levels
    }
    remote.onHint = { [weak self] in self?.show(hint: $0) }
    remote.insert = { [weak self] texts in
      guard let proxy = self?.textDocumentProxy else { return }
      proxy.insertText(TextInsertion.joined(texts, after: proxy.documentContextBeforeInput))
    }
    remote.openApp = { [weak self] in self?.open(SessionLink.url, then: $0) }
  }

  override func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    // The app may have changed them meanwhile.
    refreshPickers()
    refresh()
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    // Not before: a waiting text needs the text in front of the cursor, which arrives with the keyboard.
    remote.appear()
  }

  override func viewWillDisappear(_ animated: Bool) {
    super.viewWillDisappear(animated)
    remote.disappear()
    closeLanguages()
    ticker?.invalidate()
    ticker = nil
  }

  override func viewWillLayoutSubviews() {
    super.viewWillLayoutSubviews()
    globe.isHidden = !needsInputModeSwitchKey
  }

  // MARK: - Dictating

  private func tapDictate() {
    guard hasFullAccess else { return show(hint: Self.needsFullAccess) }
    clearHint()
    remote.tapDictate()
  }

  /// A keyboard has no call of its own to open an app; its host's UIApplication, up the responder chain, has.
  private func open(_ url: URL, then done: @escaping (Bool) -> Void) {
    var responder: UIResponder? = self
    while let current = responder, !(current is UIApplication) { responder = current.next }
    guard let application = responder as? UIApplication else { return done(false) }
    application.open(url, options: [:]) { didOpen in DispatchQueue.main.async { done(didOpen) } }
  }

  private func openAppOnly() {
    guard let scheme = SessionLink.url.scheme, let url = URL(string: scheme + "://") else { return }
    open(url) { [weak self] in if !$0 { self?.show(hint: "Could not open OpenWhispr Local.") } }
  }

  // MARK: - What it shows

  private func refresh() {
    let phase = remote.phase
    let isResting = phase == .resting
    languageButton.isEnabled = isResting
    modePicker.isEnabled = isResting

    var isRecording = false
    var isBusy = false
    var title = "Dictate", symbol = "mic.fill", color = KeyboardColor.accent
    var status: String?
    switch phase {
    case .resting: break
    case .starting: (title, symbol, color, status) = ("Cancel", "xmark", KeyboardColor.key, "Starting…")
    case .recording:
      isRecording = true
      (title, symbol, color) = ("Stop", "stop.fill", KeyboardColor.stop)
    case .transcribing: (isBusy, status) = (true, "Transcribing…")
    case .cleaning: (isBusy, status) = (true, "Cleaning up…")
    }

    var pill = UIButton.Configuration.filled()
    pill.cornerStyle = .capsule
    pill.title = title
    pill.image = UIImage(systemName: symbol)
    pill.imagePadding = 5
    pill.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
    pill.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 10)
    pill.baseBackgroundColor = color
    pill.baseForegroundColor = color == KeyboardColor.accent ? KeyboardColor.panel : .white
    pill.showsActivityIndicator = isBusy
    if isBusy { pill.title = nil }
    dictateButton.configuration = pill
    dictateButton.isEnabled = !isBusy
    dictateButton.accessibilityLabel = isBusy ? status : title

    // While something runs, that is what the strip says; a hint waits until it is over.
    let text = isResting ? hint ?? (hasFullAccess ? nil : Self.needsFullAccess) : status
    message.text = text
    message.isHidden = text == nil
    waveform.isHidden = text != nil
    waveform.color = isRecording ? KeyboardColor.accent : UIColor(white: 1, alpha: 0.3)
    waveform.levels = isRecording ? remote.levels : []

    if isResting {
      ticker?.invalidate()
      ticker = nil
    } else if ticker == nil {
      ticker = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.remote.tick() }
    }
  }

  private func show(hint text: String) {
    hint = text
    hintTimer?.invalidate()
    hintTimer = Timer.scheduledTimer(withTimeInterval: Self.hintSeconds, repeats: false) { [weak self] _ in
      self?.clearHint()
    }
    refresh()
    UIAccessibility.post(notification: .announcement, argument: text)
  }

  private func clearHint() {
    hintTimer?.invalidate()
    hint = nil
    refresh()
  }

  // MARK: - The pickers

  private func refreshPickers() {
    modePicker.selectedSegmentIndex = DictationMode.allCases.firstIndex(of: settings.mode) ?? 0
    let language = DictationLanguage.find(settings.language)?.label ?? settings.language
    var configuration = UIButton.Configuration.gray()
    configuration.title = language
    configuration.image = UIImage(systemName: "chevron.up.chevron.down")
    configuration.imagePlacement = .trailing
    configuration.imagePadding = 5
    configuration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 10, weight: .semibold)
    configuration.titleLineBreakMode = .byTruncatingTail
    configuration.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 10)
    configuration.baseBackgroundColor = KeyboardColor.key
    configuration.baseForegroundColor = .white
    configuration.titleTextAttributesTransformer = .init { var a = $0; a.font = .systemFont(ofSize: 14); return a }
    languageButton.configuration = configuration
    languageButton.accessibilityLabel = "Language"
    languageButton.accessibilityValue = language
  }

  /// Ribbon 1 knows some of the languages; the rest need the person's own transcription server.
  private func languages() -> [DictationLanguage] {
    let current = settings.language
    let hasServer = settings.remoteTranscription != nil
    return DictationLanguage.all.filter { $0.onDevice || hasServer || $0.code == current }
  }

  private func openLanguages() {
    closeLanguages()
    let list = LanguageList(
      languages: languages(), current: settings.language,
      pick: { [weak self] in
        self?.settings.language = $0.code
        self?.refreshPickers()
        self?.closeLanguages()
      },
      close: { [weak self] in self?.closeLanguages() })
    list.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(list)
    let height = list.heightAnchor.constraint(equalToConstant: LanguageList.height)
    height.priority = .init(999)
    NSLayoutConstraint.activate([
      list.topAnchor.constraint(equalTo: view.topAnchor),
      list.bottomAnchor.constraint(equalTo: view.bottomAnchor),
      list.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      list.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      height,
    ])
    panelBottom?.isActive = false  // the keyboard grows to the list's height
    languageList = list
    view.layoutIfNeeded()
    list.showCurrent()
    UIAccessibility.post(notification: .screenChanged, argument: list)
  }

  private func closeLanguages() {
    guard let list = languageList else { return }
    list.removeFromSuperview()
    languageList = nil
    panelBottom?.isActive = true
    UIAccessibility.post(notification: .screenChanged, argument: languageButton)
  }

  // MARK: - Layout

  private func layOut() {
    let icon = UIButton(type: .custom, primaryAction: UIAction { [weak self] _ in self?.openAppOnly() })
    icon.setImage(AppIcon.image(side: 34), for: .normal)
    icon.layer.cornerRadius = 8
    icon.layer.cornerCurve = .continuous
    icon.layer.borderWidth = 1
    icon.layer.borderColor = UIColor(white: 1, alpha: 0.18).cgColor
    icon.clipsToBounds = true
    icon.accessibilityLabel = "Open OpenWhispr Local"

    languageButton.addAction(UIAction { [weak self] _ in self?.openLanguages() }, for: .touchUpInside)
    languageButton.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

    for (i, mode) in DictationMode.allCases.enumerated() {
      let action = UIAction(title: mode == .raw ? "Raw" : "Polished") { [weak self] _ in self?.settings.mode = mode }
      modePicker.insertSegment(action: action, at: i, animated: false)
    }

    let spacer = UIView()
    spacer.setContentHuggingPriority(.init(1), for: .horizontal)
    let top = row([icon, languageButton, spacer, modePicker])

    message.font = .systemFont(ofSize: 14)
    message.textColor = KeyboardColor.secondaryText
    message.numberOfLines = 2
    message.adjustsFontSizeToFitWidth = true
    message.minimumScaleFactor = 0.8
    dictateButton.addAction(UIAction { [weak self] _ in self?.tapDictate() }, for: .touchUpInside)
    let strip = UIView()
    strip.backgroundColor = KeyboardColor.strip
    strip.layer.cornerRadius = 14
    strip.layer.cornerCurve = .continuous
    for part in [waveform, message, dictateButton] {
      part.translatesAutoresizingMaskIntoConstraints = false
      strip.addSubview(part)
    }

    globe.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
    let marks = [
      (",", "Comma"), (".", "Period"), ("?", "Question mark"), ("!", "Exclamation mark"), ("'", "Apostrophe"),
      ("\"", "Quotation mark"),
    ].map { mark, name in
      KeyboardKey(title: mark, name: name) { [weak self] in self?.textDocumentProxy.insertText(mark) }
    }
    let space = KeyboardKey(title: "space", name: "Space") { [weak self] in self?.textDocumentProxy.insertText(" ") }
    let delete = KeyboardKey(symbol: "delete.left", name: "Delete", repeats: true) { [weak self] in
      self?.textDocumentProxy.deleteBackward()
    }
    let enter = KeyboardKey(symbol: "return", name: "Return") { [weak self] in self?.textDocumentProxy.insertText("\n") }
    let keys = row([globe] + marks + [space, delete, enter])
    keys.spacing = 5

    let stack = UIStackView(arrangedSubviews: [top, strip, keys])
    stack.axis = .vertical
    stack.spacing = 8
    stack.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(stack)
    let bottom = stack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -6)
    panelBottom = bottom
    bottom.priority = .init(999)  // iOS lays the keyboard out at other heights while it slides in
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
      stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
      stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 8),
      bottom,

      icon.widthAnchor.constraint(equalToConstant: 34),
      top.heightAnchor.constraint(equalToConstant: 34),
      modePicker.widthAnchor.constraint(equalToConstant: 156),

      strip.heightAnchor.constraint(equalToConstant: 60),
      waveform.leadingAnchor.constraint(equalTo: strip.leadingAnchor, constant: 14),
      waveform.trailingAnchor.constraint(equalTo: dictateButton.leadingAnchor, constant: -12),
      waveform.centerYAnchor.constraint(equalTo: strip.centerYAnchor),
      waveform.heightAnchor.constraint(equalToConstant: 36),
      message.leadingAnchor.constraint(equalTo: waveform.leadingAnchor),
      message.trailingAnchor.constraint(equalTo: waveform.trailingAnchor),
      message.centerYAnchor.constraint(equalTo: strip.centerYAnchor),
      dictateButton.trailingAnchor.constraint(equalTo: strip.trailingAnchor, constant: -8),
      dictateButton.centerYAnchor.constraint(equalTo: strip.centerYAnchor),
      dictateButton.heightAnchor.constraint(equalToConstant: 44),
      dictateButton.widthAnchor.constraint(equalToConstant: 116),

      keys.heightAnchor.constraint(equalToConstant: 44),
      delete.widthAnchor.constraint(equalToConstant: 42),
      enter.widthAnchor.constraint(equalToConstant: 42),
      globe.widthAnchor.constraint(equalToConstant: 34),
    ])
    for key in marks.dropFirst() { key.widthAnchor.constraint(equalTo: marks[0].widthAnchor).isActive = true }
    space.widthAnchor.constraint(equalTo: marks[0].widthAnchor, multiplier: 2.4).isActive = true
  }

  private func row(_ views: [UIView]) -> UIStackView {
    let stack = UIStackView(arrangedSubviews: views)
    stack.spacing = 8
    return stack
  }
}
