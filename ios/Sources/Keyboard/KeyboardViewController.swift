import UIKit

/// The dictation keyboard: greys on the system's background, and no letter keys. From the top: the app's icon and the
/// language and mode pickers, a capsule with the waveform and its buttons, and a row of keys. `DictationRemote` does the dictating, and
/// `DictationStateMachine` says what to show of it.
@objc(KeyboardViewController)
final class KeyboardViewController: UIInputViewController {
  private let settings = AppSettings.shared
  private lazy var remote = DictationRemote(
    channel: IPCChannel(defaults: AppGroup.defaults ?? .standard, notifier: DarwinNotifier()),
    defaults: AppGroup.defaults ?? .standard, settings: settings, results: .shared)

  private let languageButton = UIButton(type: .system)
  private let modePicker = UISegmentedControl()
  private lazy var modeBox = row([modePicker])
  private let waveform = WaveformView()
  private let message = FadingStack()
  private let sideButton = FadingButton(fixed: .leading)
  private let dictateButton = FadingButton(fixed: .trailing)
  private let strip = UIView()
  private lazy var sideWidth = sideButton.widthAnchor.constraint(equalToConstant: KeyboardShape.stripButton)
  private lazy var dictateWidth = dictateButton.widthAnchor.constraint(equalToConstant: KeyboardShape.stripButton)
  private lazy var waveformStart = waveform.leadingAnchor.constraint(equalTo: strip.leadingAnchor)
  private let globe = KeyboardKey(symbol: "globe", name: "Next keyboard")

  private var languageList: LanguageList?
  private let panel = UIStackView()
  private var panelBottom: NSLayoutConstraint?

  /// The width the waveform was last drawn for.
  private var waveformWidth: CGFloat = 0
  /// Around the strip's buttons.
  private static let stripMargin = (KeyboardShape.stripHeight - KeyboardShape.stripButton) / 2

  private var machine = DictationStateMachine()
  private var said: String?
  private let hostFinder = HostFinder()
  private var ticker: Timer?
  private let buzz = UIImpactFeedbackGenerator(style: .medium)

  // MARK: - Coming and going

  override func viewDidLoad() {
    super.viewDidLoad()
    AppGroup.defaults?.set(Date().timeIntervalSince1970, forKey: AppGroup.keyboardSeenKey)
    layOut()

    remote.onChange = { [weak self] in
      guard let self else { return }
      self.machine.follow(self.remote.phase, now: Date())
      if case .starting = self.remote.phase { self.buzz.prepare() }
      self.refresh()
    }
    remote.onLevels = { [weak self] in self?.showLevels() }
    remote.onHint = { [weak self] in self?.show(hint: $0) }
    remote.onError = { [weak self] error in
      self?.machine.fail(error, now: Date())
      self?.refresh()
      UIAccessibility.post(notification: .announcement, argument: error.message)
    }
    remote.insert = { [weak self] in self?.insert($0) }
    remote.openApp = { [weak self] done in
      guard let self else { return }
      self.open(SessionLink.url(from: self.hostFinder.host(of: self)), then: done)
    }
  }

  override func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    hostFinder.keyboardAppears()
    followField()
    // The app may have changed them meanwhile.
    refreshPickers()
    machine.appear()
    refresh(animated: false)
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    // Not before: a waiting text needs the text in front of the cursor, which arrives with the keyboard.
    remote.appear()
    hostFinder.look()
  }

  override func textDidChange(_ textInput: UITextInput?) {
    super.textDidChange(textInput)
    hostFinder.look()
    followField()
  }

  /// A field can ask for a dark or a light keyboard; without that the system's look counts.
  private func followField() {
    let style: UIUserInterfaceStyle
    switch textDocumentProxy.keyboardAppearance ?? .default {
    case .dark: style = .dark
    case .light: style = .light
    default: style = .unspecified
    }
    if overrideUserInterfaceStyle != style { overrideUserInterfaceStyle = style }
  }

  override func viewWillDisappear(_ animated: Bool) {
    super.viewWillDisappear(animated)
    remote.disappear()
    waveform.stop()
    closeLanguages()
    ticker?.invalidate()
    ticker = nil
  }

  override func viewWillLayoutSubviews() {
    super.viewWillLayoutSubviews()
    globe.isHidden = !needsInputModeSwitchKey
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    if waveform.bounds.width != waveformWidth {
      waveformWidth = waveform.bounds.width
      waveform.setNeedsDisplay()
    }
  }

  // MARK: - Dictating

  private func tapMain() {
    switch machine.mainButton {
    case .openSettings:
      remote.forgetError()  // back from Settings it may be allowed
      openSettings()
    case .dictate, .retry, .stop:
      machine.clearMessages()
      remote.tapDictate()
      refresh()
    case .discard, .undo, nil: break
    }
  }

  private func tapSide() {
    switch machine.sideButton {
    case .discard: remote.discard()
    case .undo: undo()
    default: break
    }
  }

  private func showLevels() {
    if machine.hear() {
      buzz.impactOccurred()
      refresh()
    }
    waveform.hear(remote.levels)
  }

  // MARK: - The text

  private func insert(_ results: [PendingResult]) {
    let field = InsertionFormatter.Field(textDocumentProxy)
    let text = InsertionFormatter.format(results.map(\.text), in: field)
    textDocumentProxy.insertText(text)
    machine.inserted(.init(text: text, raw: InsertionFormatter.format(results.map(\.raw), in: field)), now: Date())
    refresh()
  }

  /// Puts what was heard in place of the text that was inserted, unless the field has changed since.
  private func undo() {
    guard let insertion = machine.undo else { return }
    machine.endUndo()
    guard insertion.isStillThere(before: textDocumentProxy.documentContextBeforeInput) else {
      return show(hint: "The text has changed, so it was left as it is.")
    }
    for _ in insertion.text { textDocumentProxy.deleteBackward() }
    textDocumentProxy.insertText(insertion.raw)
    refresh()
  }

  /// One of the keyboard's own keys.
  private func type(_ text: String) {
    endUndo()
    textDocumentProxy.insertText(text)
  }

  private func endUndo() {
    guard machine.undo != nil else { return }
    machine.endUndo()
    refresh()
  }

  // MARK: - Opening the app and Settings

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

  /// The app's page in Settings has the microphone switch, and Keyboards with Full Access.
  /// From a keyboard, iOS's own link (`openSettingsURLString`) stops at the list of apps, so it comes second.
  private func openSettings() {
    let app = (Bundle.main.bundleIdentifier ?? "").split(separator: ".").dropLast().joined(separator: ".")
    let links = ["App-prefs:" + app, UIApplication.openSettingsURLString].compactMap(URL.init(string:))
    openFirst(of: links[...])
  }

  private func openFirst(of links: ArraySlice<URL>) {
    guard let link = links.first else {
      return show(hint: "Open Settings yourself, then Apps, then OpenWhispr Local.")
    }
    open(link) { [weak self] in if !$0 { self?.openFirst(of: links.dropFirst()) } }
  }

  // MARK: - What it shows

  /// Everything keeps its place: words, colours and what is visible fade, and in the strip the widths glide.
  private func refresh(animated: Bool = true) {
    machine.hasFullAccess = hasFullAccess
    letPick(machine.canPick)

    if animated, UIAccessibility.isReduceMotionEnabled {
      // Nothing glides: the strip as it was fades into the strip as it will be.
      UIView.transition(
        with: strip, duration: Fade.duration, options: [.transitionCrossDissolve, .allowUserInteraction],
        animations: { self.showStrip(animated: false) })
    } else {
      showStrip(animated: animated)
    }
    sayAloud(machine.spoken)

    if !machine.needsTime {
      ticker?.invalidate()
      ticker = nil
    } else if ticker == nil {
      ticker = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.tick() }
    }
  }

  private func showStrip(animated: Bool) {
    let main = mainFace(machine.mainButton, isLive: machine.state == .listening)
    dictateButton.show(main, animated: animated)
    dictateButton.isEnabled = machine.mainButton != nil
    dictateButton.accessibilityValue = machine.mainButton == nil ? nil : machine.spoken
    let side = sideFace(machine.sideButton)
    sideButton.show(side, animated: animated)
    // Before the message, so that its words are laid out once, at the width they get.
    setWidths(main: main, side: side, animated: animated)

    let text = machine.message
    let bars = machine.bars
    message.show(text, animated: animated) { bars == nil ? messageLabel(text) : captionView(text) }
    waveform.show(bars, animated: animated)
  }

  private func tick() {
    remote.tick()
    let before = machine.state
    machine.advance(to: Date())
    if machine.state != before || !machine.needsTime { refresh() }
  }

  private func mainFace(_ button: DictationStateMachine.Button?, isLive: Bool) -> FadingButton.Face {
    switch button {
    case .dictate: return .init(title: "Dictate", symbol: "mic.fill")
    case .retry: return .init(title: "Retry", symbol: "arrow.clockwise")
    case .openSettings: return .init(title: "Open Settings")
    // Brighter only once the microphone is heard, so that it never looks on too early.
    case .stop: return .init(title: "Done", color: isLive ? KeyboardColor.live : KeyboardColor.button)
    case .discard, .undo, nil: return .init(name: machine.message ?? machine.spoken)
    }
  }

  private func sideFace(_ button: DictationStateMachine.Button?) -> FadingButton.Face? {
    switch button {
    case .undo: return .init(title: "Undo")
    case .discard: return .init(symbol: "xmark", name: "Discard")
    default: return nil
    }
  }

  /// The strip's buttons are as wide as what they say, and the waveform has the rest.
  private func setWidths(main: FadingButton.Face, side: FadingButton.Face?, animated: Bool) {
    let mainWidth = FadingButton.width(of: main)
    // A side button that fades away keeps its width meanwhile.
    let newSideWidth = side.map(FadingButton.width(of:)) ?? sideWidth.constant
    let start = side == nil ? 20 : Self.stripMargin + newSideWidth + 10
    guard (dictateWidth.constant, sideWidth.constant, waveformStart.constant) != (mainWidth, newSideWidth, start) else { return }
    // One that comes in has its width at once.
    if sideWidth.constant != newSideWidth, waveformStart.constant == 20 {
      sideWidth.constant = newSideWidth
      UIView.performWithoutAnimation { strip.layoutIfNeeded() }
    }
    dictateWidth.constant = mainWidth
    sideWidth.constant = newSideWidth
    waveformStart.constant = start
    waveform.setNeedsDisplay()
    Fade.run(animated: animated) { self.strip.layoutIfNeeded() }
  }

  /// One line below the bars, which are low while a dictation is processed.
  private func captionView(_ text: String?) -> UIView {
    let label = messageLabel(text)
    label.font = .systemFont(ofSize: 12)
    label.numberOfLines = 1
    label.translatesAutoresizingMaskIntoConstraints = false
    let whole = UIView()
    whole.addSubview(label)
    NSLayoutConstraint.activate([
      label.leadingAnchor.constraint(equalTo: whole.leadingAnchor),
      label.trailingAnchor.constraint(equalTo: whole.trailingAnchor),
      label.bottomAnchor.constraint(equalTo: whole.bottomAnchor, constant: 1),
    ])
    return whole
  }

  private func messageLabel(_ text: String?) -> UILabel {
    let label = UILabel()
    label.text = text
    label.font = .systemFont(ofSize: 13)
    label.textColor = KeyboardColor.secondaryText
    label.numberOfLines = 3
    label.adjustsFontSizeToFitWidth = true
    label.minimumScaleFactor = 0.8
    label.contentMode = .left  // not stretched while its width glides
    return label
  }

  private func sayAloud(_ text: String?) {
    guard text != said else { return }
    said = text
    guard let text else { return }
    // After what VoiceOver is saying: the tap has just changed the name of the button it is on.
    let queued = NSAttributedString(string: text, attributes: [.accessibilitySpeechQueueAnnouncement: true])
    UIAccessibility.post(notification: .announcement, argument: queued)
  }

  private func show(hint text: String) {
    machine.show(hint: text, now: Date())
    refresh()
    UIAccessibility.post(notification: .announcement, argument: text)
  }

  // MARK: - The pickers

  /// During a dictation they look the same but take no taps, and VoiceOver says that they are dimmed.
  private func letPick(_ can: Bool) {
    languageButton.isUserInteractionEnabled = can
    languageButton.accessibilityTraits = can ? .button : [.button, .notEnabled]
    modePicker.isUserInteractionEnabled = can
    // Its two halves stay elements of their own whatever is set on the picker, so what is around it speaks for them.
    modeBox.isAccessibilityElement = !can
    modeBox.accessibilityLabel = "Mode"
    modeBox.accessibilityValue = modePicker.titleForSegment(at: max(0, modePicker.selectedSegmentIndex))
    modeBox.accessibilityTraits = [.button, .notEnabled]
  }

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
    configuration.cornerStyle = .fixed
    configuration.background.cornerRadius = KeyboardShape.radius
    configuration.baseBackgroundColor = KeyboardColor.key
    configuration.baseForegroundColor = KeyboardColor.text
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
    panel.isHidden = true  // the list has no background of its own
    panelBottom?.isActive = false  // the keyboard grows to the list's height
    languageList = list
    UIAccessibility.post(notification: .screenChanged, argument: list)
  }

  private func closeLanguages() {
    guard let list = languageList else { return }
    list.removeFromSuperview()
    languageList = nil
    panel.isHidden = false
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
    let top = row([icon, languageButton, spacer, modeBox])

    // While its width glides the bars are not stretched, but come out from the left.
    waveform.contentMode = .right
    waveform.clipsToBounds = true
    message.isUserInteractionEnabled = false
    dictateButton.addAction(UIAction { [weak self] _ in self?.tapMain() }, for: .touchUpInside)
    sideButton.addAction(UIAction { [weak self] _ in self?.tapSide() }, for: .touchUpInside)
    strip.backgroundColor = KeyboardColor.strip
    strip.layer.cornerRadius = KeyboardShape.stripHeight / 2
    strip.layer.cornerCurve = .continuous
    for part in [waveform, message, sideButton, dictateButton] {
      part.translatesAutoresizingMaskIntoConstraints = false
      strip.addSubview(part)
    }

    globe.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
    let marks = [
      (",", "Comma"), (".", "Period"), ("?", "Question mark"), ("!", "Exclamation mark"),
      ("'", "Apostrophe"), ("\"", "Quotation mark"),
    ].map { mark, name in
      let key = KeyboardKey(title: mark, name: name) { [weak self] in self?.type(mark) }
      key.balloonHost = view
      return key
    }
    let space = KeyboardKey(title: "space", name: "Space") { [weak self] in self?.type(" ") }
    space.setTitleColor(KeyboardColor.secondaryText, for: .normal)
    let delete = KeyboardKey(symbol: "delete.left", name: "Delete", repeats: true) { [weak self] in
      self?.endUndo()
      self?.textDocumentProxy.deleteBackward()
    }
    let enter = KeyboardKey(symbol: "return", name: "Return") { [weak self] in self?.type("\n") }
    let keys = row([globe] + marks + [space, delete, enter])
    keys.spacing = KeyboardShape.gap

    let stack = panel
    for part in [top, strip, keys] { stack.addArrangedSubview(part) }
    stack.axis = .vertical
    stack.spacing = KeyboardShape.rowGap
    stack.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(stack)
    let bottom = stack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: KeyboardShape.isGlass ? 0 : -4)
    panelBottom = bottom
    bottom.priority = .init(999)  // iOS lays the keyboard out at other heights while it slides in
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: KeyboardShape.side),
      stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -KeyboardShape.side),
      stack.topAnchor.constraint(equalTo: view.topAnchor, constant: KeyboardShape.top),
      bottom,

      icon.widthAnchor.constraint(equalToConstant: 34),
      top.heightAnchor.constraint(equalToConstant: 34),
      modePicker.widthAnchor.constraint(equalToConstant: 156),

      strip.heightAnchor.constraint(equalToConstant: KeyboardShape.stripHeight),
      waveformStart,
      waveform.trailingAnchor.constraint(equalTo: dictateButton.leadingAnchor, constant: -10),
      waveform.centerYAnchor.constraint(equalTo: strip.centerYAnchor),
      waveform.heightAnchor.constraint(equalToConstant: 32),
      message.leadingAnchor.constraint(equalTo: waveform.leadingAnchor),
      message.trailingAnchor.constraint(equalTo: waveform.trailingAnchor),
      message.topAnchor.constraint(equalTo: strip.topAnchor, constant: 2),
      message.bottomAnchor.constraint(equalTo: strip.bottomAnchor, constant: -2),
      sideButton.leadingAnchor.constraint(equalTo: strip.leadingAnchor, constant: Self.stripMargin),
      dictateButton.trailingAnchor.constraint(equalTo: strip.trailingAnchor, constant: -Self.stripMargin),
      sideWidth, dictateWidth,

      keys.heightAnchor.constraint(equalToConstant: KeyboardShape.keyHeight),
      delete.widthAnchor.constraint(equalToConstant: 44),
      enter.widthAnchor.constraint(equalToConstant: 48),
      globe.widthAnchor.constraint(equalToConstant: 34),
    ])
    for button in [sideButton, dictateButton] {
      button.centerYAnchor.constraint(equalTo: strip.centerYAnchor).isActive = true
      button.heightAnchor.constraint(equalToConstant: KeyboardShape.stripButton).isActive = true
    }
    for key in marks.dropFirst() { key.widthAnchor.constraint(equalTo: marks[0].widthAnchor).isActive = true }
    space.widthAnchor.constraint(equalTo: marks[0].widthAnchor, multiplier: 7 / 3).isActive = true
  }

  private func row(_ views: [UIView]) -> UIStackView {
    let stack = UIStackView(arrangedSubviews: views)
    stack.spacing = 8
    return stack
  }
}

private extension InsertionFormatter.Field {
  init(_ proxy: UITextDocumentProxy) {
    self.init(before: proxy.documentContextBeforeInput, after: proxy.documentContextAfterInput)
    if proxy.keyboardType == .URL || proxy.textContentType == .URL { kind = .url }
    if proxy.keyboardType == .emailAddress || proxy.textContentType == .emailAddress { kind = .email }
    switch proxy.autocapitalizationType ?? .sentences {
    case .none: capitalization = .none
    case .words: capitalization = .words
    case .allCharacters: capitalization = .allCharacters
    default: capitalization = .sentences
    }
  }
}
