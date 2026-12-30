import AVFAudio
import SwiftUI
import UIKit
import os

/// The dictation keyboard: Hex's layout (`KeyboardSurface.swift`) on the system's background, and no letter keys.
/// `DictationRemote` has the app do the dictating, `KeyboardDictation` records in the keyboard itself, and
/// `DictationStateMachine` says what to show.
@objc(KeyboardViewController)
final class KeyboardViewController: UIInputViewController {
  private let settings = AppSettings.shared
  private lazy var remote = DictationRemote(
    channel: IPCChannel(defaults: AppGroup.defaults ?? .standard, notifier: DarwinNotifier()),
    defaults: AppGroup.defaults ?? .standard, settings: settings, results: .shared)

  /// Records here, when no session is live in the app.
  private let transcriber = KeyboardTranscriber.shared
  private lazy var own = KeyboardDictation(recordings: .shared, results: .shared, transcriber: transcriber, cleaner: TextEditCleaner.onPhone(settings: settings))

  private let model = KeyboardViewModel()
  /// The letter keys, when the setting is on.
  private var full: FullKeyboard?
  private var bar: UIViewController?
  private var barHeight: NSLayoutConstraint?
  private lazy var languages = KeyboardLanguages(settings: settings, defaults: AppGroup.defaults ?? .standard)

  private var machine = DictationStateMachine()
  private var said: String?
  private let hostFinder = HostFinder()
  private var ticker: Timer?
  private let buzz = UIImpactFeedbackGenerator(style: .medium)
  private lazy var spaceFeedback = SpaceTrackpadFeedback { [weak self] in self?.hasFullAccess == true }

  // MARK: - Coming and going

  override func loadView() {
    super.loadView()
    let root = KeyboardInputView(replacing: inputView)
    inputView = root
    if viewIfLoaded !== root { view = root }
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    AppGroup.defaults?.set(Date().timeIntervalSince1970, forKey: AppGroup.keyboardSeenKey)
    let available = MemoryProbe.availableBytes()
    if available > 0 {
      KeyboardTextEdit.shared.note(limit: Int(MemoryProbe.footprintBytes() + available))
    }
    connectSurface()
    showSurface()

    remote.onChange = { [weak self] in self?.followDictation() }
    remote.onLevels = { [weak self] in self.map { $0.show(levels: $0.remote.levels) } }
    remote.onHint = { [weak self] in self?.show(hint: $0) }
    remote.onError = { [weak self] error in
      self?.machine.fail(error, now: Date())
      self?.refresh()
      UIAccessibility.post(notification: .announcement, argument: error.message)
    }
    remote.insert = { [weak self] in self?.insert($0) }
    remote.openApp = { [weak self] purpose, done in
      guard let self else { return }
      self.open(SessionLink.url(from: self.hostFinder.host(of: self), for: purpose), then: done)
    }

    own.onChange = { [weak self] in self?.followDictation() }
    own.onLevels = { [weak self] in self?.show(levels: $0) }
    own.onHint = { [weak self] in self?.show(hint: $0) }
    own.onCannotRecord = { [weak self] why in
      self?.transcriber.note("Dictate opens the app: \(why)")
      self?.remote.tapDictate()
    }
    own.makeCapture = { [weak self] in
      if TestInput.keyboardMicrophoneIsShut { return KeyboardShutMicrophone() }
      if let wav = TestInput.keyboardWav { return self.map { KeyboardTestCapture(wav: wav, beside: KeyboardWebCapture(host: $0.view)) } }
      return self.map { KeyboardWebCapture(host: $0.view) }
    }
    own.insert = { [weak self] in self?.insert([$0]) }
    own.cleansInApp = { [settings] in settings.polishedCleanup == .inApp }
    own.handOver = { [weak self] in self?.remote.handOver($1, dictation: $0.dictation, language: $0.language) ?? false }
    own.words = { [settings] in settings.wordList }
    own.onCleaned = { $0.save(in: AppGroup.defaults ?? .standard) }
  }

  override func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    hostFinder.keyboardAppears()
    // The app may have changed them meanwhile.
    languages.reload()
    if settings.usesFullKeyboard != (full != nil) { showSurface() }
    full?.appear(words: settings.wordList)
    refreshPickers()
    followField()
    model.isOnScreen = true
    machine.appear()
    refresh(animated: false)
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    // Not before: a waiting text needs the text in front of the cursor, which arrives with the keyboard.
    remote.appear()
    transcriber.onChange = { [weak self] in self?.refresh() }  // the newest keyboard of this process shows it
    own.appear()
    if canRecord { own.prepare() }
    TestInput.onMemoryWarning { [weak self] in self?.didReceiveMemoryWarning() }
    TestInput.scoreCleanupInKeyboard(warm: { [own, settings] in own.warmCleanup(language: settings.language) }) { [own, settings, transcriber] in
      while transcriber.isLoading { try? await Task.sleep(nanoseconds: 100_000_000) }  // Text Edit waits for no load
      return await own.cleanUp($0, language: settings.language)
    }
    hostFinder.look()
    full?.part.didAppear()
  }

  override func textDidChange(_ textInput: UITextInput?) {
    super.textDidChange(textInput)
    hostFinder.look()
    followField()
    model.spaceTrackpad.fieldChanged(at: ProcessInfo.processInfo.systemUptime)
    full?.part.textDidChange()
  }

  /// The globe and the return key as the field has them. The colours are iOS's to say: it gives the keyboard the look of
  /// the field, while a field's `keyboardAppearance` can be out of date (Safari's after the iPhone changed its look).
  private func followField() {
    if model.needsGlobeKey != needsInputModeSwitchKey { model.needsGlobeKey = needsInputModeSwitchKey }
    let returnKey = ReturnKeyStyle(textDocumentProxy.returnKeyType)
    if model.returnKey != returnKey { model.returnKey = returnKey }
    let isEnabled = ReturnKeyStyle.isEnabled(
      automatically: textDocumentProxy.enablesReturnKeyAutomatically, hasText: textDocumentProxy.hasText)
    if model.returnKeyEnabled != isEnabled { model.returnKeyEnabled = isEnabled }
  }

  override func viewWillDisappear(_ animated: Bool) {
    super.viewWillDisappear(animated)
    own.disappear()
    remote.disappear()
    model.isOnScreen = false
    model.activeTray = .none
    model.showsPickers = false
    full?.part.disappear()
    ticker?.invalidate()
    ticker = nil
  }

  override func didReceiveMemoryWarning() {
    super.didReceiveMemoryWarning()
    own.memoryWarning()
    full?.part.memoryWarning()
  }

  override func viewWillLayoutSubviews() {
    super.viewWillLayoutSubviews()
    followField()
  }

  // MARK: - Dictating

  /// One of the two dictates at a time.
  private func followDictation() {
    let phase = own.phase == .resting ? remote.phase : own.phase
    switch own.phase {
    case .transcribing, .cleaning:
      if !model.savesMemory, settings.mode == .polished, settings.polishedCleanup == .inKeyboard, KeyboardTextEdit.shared.isUsable {
        model.savesMemory = true
      }
    case .starting, .recording: if model.savesMemory { model.savesMemory = false }
    // Not when it has just ended: the dots still show for a moment.
    case .resting: if model.savesMemory, remote.phase != .resting { model.savesMemory = false }
    }
    machine.follow(phase, now: Date())
    if case .starting = phase { buzz.prepare() }
    refresh()
  }

  private var canRecord: Bool { appReason == nil }

  private var appReason: KeyboardDictation.AppReason? {
    KeyboardDictation.Conditions(
      iOS: ProcessInfo.processInfo.operatingSystemVersion.majorVersion, hasFullAccess: hasFullAccess,
      isMicrophoneAllowed: AVAudioApplication.shared.recordPermission == .granted, mode: settings.mode,
      hasCleanupServer: settings.remoteCleanup != nil, ribbonProblem: transcriber.ribbonProblem(),
      appleHears: transcriber.appleHears, freeMemory: TestInput.keyboardFreeMemory ?? Int(os_proc_available_memory())).appReason
  }

  private func tapDictate() {
    if own.phase != .resting { return own.stop() }
    // A live session records and cleans up in the app.
    guard remote.phase == .resting, !remote.isAppAlive else { return remote.tapDictate() }
    if let appReason {
      transcriber.note("Dictate opens the app: \(appReason)")
      return remote.tapDictate()
    }
    remote.forgetError()
    // Else iOS mutes the haptic, which comes when the recording has begun. It can take long, so not on this thread.
    DispatchQueue.global(qos: .userInitiated).async {
      try? AVAudioSession.sharedInstance().setAllowHapticsAndSystemSoundsDuringRecording(true)
    }
    own.start(language: settings.language, mode: settings.mode)
  }

  private func tapMain() {
    switch machine.mainButton {
    case .openSettings:
      remote.forgetError()  // back from Settings it may be allowed
      openSettings()
    case .dictate, .retry, .stop:
      machine.clearMessages()
      tapDictate()
      refresh()
    case .discard, .cancel, .undo, nil: break
    }
  }

  private func tapSide() {
    switch machine.sideButton {
    case .discard: if own.phase == .resting { remote.discard() } else { own.discard() }
    case .cancel: if own.phase == .resting { remote.cancel() } else { own.cancel() }
    case .undo: undo()
    default: break
    }
  }

  /// Also when a finger that held Dictate lifts: by then the dictation may have failed to start.
  private func tapStop() {
    if machine.mainButton == .stop { tapMain() }
  }

  private func show(levels: [Float]) {
    if machine.hear() {
      buzz.impactOccurred()
      refresh()
    }
    model.dots.hear(levels)
  }

  // MARK: - The text

  private func insert(_ results: [PendingResult]) {
    let field = InsertionFormatter.Field(textDocumentProxy)
    let text = InsertionFormatter.format(results.map(\.text), in: field)
    textDocumentProxy.insertText(text)
    full?.part.dictationChangedText()
    machine.inserted(
      .init(text: text, raw: InsertionFormatter.format(results.map(\.raw), in: field)), now: Date(),
      voiceOver: UIAccessibility.isVoiceOverRunning)
    refresh()
  }

  /// Puts what was heard in place of the text that was inserted, unless the field has changed since.
  private func undo() {
    guard let insertion = machine.undo else { return }
    machine.endUndo()
    guard insertion.isStillThere(before: textDocumentProxy.documentContextBeforeInput) else {
      return show(hint: "The text has changed, so it was left as it is.", saidAfter: Self.speechDelay)
    }
    for _ in insertion.text { textDocumentProxy.deleteBackward() }
    textDocumentProxy.insertText(insertion.raw)
    full?.part.dictationChangedText()
    refresh()
  }

  /// One of the keyboard's own keys.
  private func type(_ text: String) {
    endUndo()
    textDocumentProxy.insertText(text)
    followField()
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

  private func refresh(animated: Bool = true) {
    machine.hasFullAccess = hasFullAccess
    machine.isGettingReady = transcriber.isGettingReady
    let undoGoes = model.sideButton == .undo && machine.sideButton != .undo && VoiceOverCursor.isOn("Undo")
    let dictateGoes = model.mainButton == .dictate && machine.mainButton == .stop && VoiceOverCursor.isOn("Dictate")
    model.follow(machine, now: Date(), animated: animated)
    // On the full keyboard a message can be where Dictate is, with only Close beside it.
    if undoGoes { VoiceOverCursor.move(to: ["Dictate", "Close"], in: view) }
    if dictateGoes { VoiceOverCursor.move(to: ["Done"], in: view) }
    sayAloud(machine.spoken)

    if !machine.needsTime {
      ticker?.invalidate()
      ticker = nil
    } else if ticker == nil {
      ticker = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
    }
  }

  private func tick() {
    remote.tick()
    own.tick()
    let before = machine.state
    machine.advance(to: Date())
    if machine.state != before || !machine.needsTime || machine.state == .listening { refresh() }
  }

  private func sayAloud(_ text: String?) {
    guard text != said else { return }
    said = text
    guard let text else { return }
    guard machine.state == .canUndo else { return announceQueued(text) }
    DispatchQueue.main.asyncAfter(deadline: .now() + Self.speechDelay) { [weak self] in
      if self?.machine.state == .canUndo { self?.announceQueued(text) }
    }
  }

  /// VoiceOver starts to read an inserted text, or the button its cursor was moved to, a moment later, and drops what
  /// was queued before that.
  private static let speechDelay: TimeInterval = 1.5

  private func announceQueued(_ text: String) {
    // After what VoiceOver is saying: the tap has just changed the name of the button it is on.
    let queued = NSAttributedString(string: text, attributes: [.accessibilitySpeechQueueAnnouncement: true])
    UIAccessibility.post(notification: .announcement, argument: queued)
  }

  private func show(hint text: String, saidAfter delay: TimeInterval = 0) {
    machine.show(hint: text, now: Date())
    refresh()
    guard delay > 0 else { return UIAccessibility.post(notification: .announcement, argument: text) }
    DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.announceQueued(text) }
  }

  // MARK: - The surface

  private func refreshPickers() {
    model.style = settings.mode
    model.dictationLanguage = languages.current
    model.languageChoices = languages.choices
    model.moreLanguages = languages.more
    transcriber.followLanguage()
    full?.part.languagesChanged()
  }

  private func connectSurface() {
    model.inputViewController = self
    model.dictatesInPlace = { [weak self] in self.map { $0.remote.isAppAlive || $0.canRecord } ?? false }
    model.onDictateTap = { [weak self] in self?.tapMain() }
    model.onStopTap = { [weak self] in self?.tapStop() }
    model.onCancelTap = { [weak self] in self?.tapSide() }
    model.onUndoTap = { [weak self] in self?.tapSide() }
    model.onCloseStrip = { [weak self] in
      self?.model.showsPickers = false
      self?.forgetMessages()
    }
    model.onOpenApp = { [weak self] in self?.openAppOnly() }
    model.onStyleSelected = { [weak self] in
      self?.settings.mode = $0
      self?.refreshPickers()
      if self?.canRecord == true { self?.own.prepare() }
    }
    model.onLanguageSelected = { [weak self] in
      self?.languages.pick($0)
      self?.refreshPickers()
    }
    model.onLanguageRemoved = { [weak self] in
      self?.languages.remove($0)
      self?.refreshPickers()
    }
    model.onInsertText = { [weak self] in self?.type($0) }
    model.onReturn = { [weak self] in self?.type("\n") }
    model.onDelete = { [weak self] in
      self?.endUndo()
      self?.textDocumentProxy.deleteBackward()
      self?.followField()
    }
    connectSpaceBar()
  }

  private func connectSpaceBar() {
    let space = model.spaceTrackpad
    space.onSpace = { [weak self] in self?.type(" ") }
    space.onMove = { [weak self] in self?.textDocumentProxy.adjustTextPosition(byCharacterOffset: $0) }
    space.field = { [weak self] in
      guard let proxy = self?.textDocumentProxy else { return .init(hasText: false) }
      return .init(before: proxy.documentContextBeforeInput, after: proxy.documentContextAfterInput, hasText: proxy.hasText)
    }
    space.measure = { [weak self] in .init(keyboardWidth: self?.view.bounds.width ?? 0) }
    space.onHaptic = { [spaceFeedback] in spaceFeedback.handle($0) }
    space.onQuietMove = { [spaceFeedback] in spaceFeedback.quietMove(at: $0) }
    space.onEnd = { [spaceFeedback] in spaceFeedback.end() }
  }

  /// The surface's own height, as Hex adds it up: 4 pt, the top row 40, 2, the strip 44, 8, the keys 42, and 6 below
  /// them, which keeps them off the screen's edge on an iPhone with a Home button.
  private static let height: CGFloat = 146

  private func showSurface() {
    if settings.usesFullKeyboard, full == nil, let keyboard = FullKeyboard(in: self, model: model, host: self) {
      removeBar()
      full = keyboard
    } else if !settings.usesFullKeyboard || full == nil {
      full?.remove()
      full = nil
      if bar == nil { showBar() }
    }
  }

  private func removeBar() {
    bar?.willMove(toParent: nil)
    bar?.view.removeFromSuperview()
    bar?.removeFromParent()
    bar = nil
    barHeight?.isActive = false
  }

  private func showBar() {
    let hosting = UIHostingController(rootView: KeyboardSurfaceView(model: model))
    addChild(hosting)
    let surface: UIView = hosting.view
    surface.backgroundColor = .clear
    surface.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(surface)
    hosting.didMove(toParent: self)
    let height = view.heightAnchor.constraint(equalToConstant: Self.height)
    height.priority = .init(999)  // iOS lays the keyboard out at other heights while it slides in
    NSLayoutConstraint.activate([
      surface.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      surface.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      surface.topAnchor.constraint(equalTo: view.topAnchor),
      surface.bottomAnchor.constraint(equalTo: view.bottomAnchor),
      height,
    ])
    bar = hosting
    barHeight = height
  }
}

extension KeyboardViewController: FullKeyboardHost {
  func fullKeyboardDictates() { tapMain() }
  func fullKeyboardStopsDictating() { tapStop() }
  func fullKeyboardShowsPickers() { if model.canPick { model.showsPickers = true } }
  func fullKeyboardHeightChanged() { full?.followHeight() }
  var fullKeyboardDictationLanguage: String { settings.language }
  var fullKeyboardLanguageChoices: [String] { languages.choices }

  func fullKeyboardPicked(language: String) {
    languages.pick(language)
    refreshPickers()
  }

  func fullKeyboardTyped() {
    model.showsPickers = false
    forgetMessages()
    followField()
  }

  /// What the strip says gives way to the suggestions.
  private func forgetMessages() {
    guard machine.phase == .resting, model.coversSuggestions else { return }
    machine.clearMessages()
    machine.endUndo()
    refresh()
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
