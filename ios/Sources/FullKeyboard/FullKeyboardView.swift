// After Hex (https://github.com/anomalyco/hex), ios/HEXShared/FullKeyboard/View/FullKeyboardView.swift and
// FullKeyboardView+Settings.swift (commit d4d2827). MIT License, Copyright (c) 2026 Christopher Langton. The full notice
// is in NOTICE.
// Hex's keys, suggestions and pop-ups, put together for this keyboard: our Dictate key, and the dictation strip is the
// dictation keyboard's own. Left out: typing logs, the clipboard, learning how a person types, live words, themes and
// Hex's experiments.
import UIKit

@MainActor
final class FullKeyboardView: UIView {
  let engine: FullKeyboardEngine
  let plane: KeyboardKeyPlaneView
  private let keyElements: KeyElements
  let emoji: FullKeyboardEmoji
  let strip = KeyboardStripView()
  let callout = KeyCalloutView()
  let accentCallout = AccentCalloutView()
  let dictateKey = DictateKey()
  private let globe = UIButton(type: .custom)
  private let globeTouch = InputModeListTouch()
  private weak var controller: UIInputViewController?
  var inputController: UIInputViewController? { controller }
  weak var host: FullKeyboardHost?
  var languages: KeysLanguages?

  private let settings = FullKeyboardSettings()
  var palette: FullKeyboardPalette?
  private var padOrientation: KeyboardOrientation?
  private var ticks: CoreHapticsKeyTickDriver?
  private let selectionTick = UISelectionFeedbackGenerator()
  private lazy var trackpadFeedback = SpaceTrackpadFeedback { [weak self] in self?.allowsHaptics == true }
  private var hasWarmedUp = false
  var isStripHidden = false

  init(controller: UIInputViewController, host: FullKeyboardHost) {
    self.controller = controller
    self.host = host
    emoji = FullKeyboardEmoji(field: DocumentProxyTextTarget { [weak controller] in controller?.textDocumentProxy })
    engine = FullKeyboardEngine(target: emoji.target)
    plane = KeyboardKeyPlaneView(engine: engine)
    keyElements = KeyElements(plane: plane)
    super.init(frame: .zero)
    backgroundColor = .clear
    for view in [strip, plane, dictateKey, globe, callout, accentCallout] as [UIView] { addSubview(view) }
    accentCallout.isHidden = true

    strip.onSelectSuggestion = { [weak self] in
      self?.keyFeedback()
      if $0.kind == .emoji { self?.recordEmojiUse($0.replacement) }
      self?.engine.acceptSuggestion($0)
    }
    dictateKey.onDictate = { [weak self] in self?.host?.fullKeyboardDictates() }
    dictateKey.onRelease = { [weak self] in self?.host?.fullKeyboardStopsDictating() }
    dictateKey.onSlide = { [weak self] in self?.host?.fullKeyboardShowsPickers() }
    globe.isAccessibilityElement = true
    globe.accessibilityLabel = "Next keyboard"
    globe.addTarget(self, action: #selector(globeTouched(_:with:)), for: .allTouchEvents)

    plane.onKeyDown = { [weak self] _ in self?.keyFeedback() }
    plane.onAccentMenuOpened = { [weak self] in self?.selectionFeedback() }
    engine.onSelectionStep = { [weak self] in self?.selectionFeedback() }
    engine.trackpadSelectionState.onHaptic = { [weak self] in self?.trackpadFeedback.handle($0) }
    engine.trackpadSelectionState.onMovementKeepWarm = { [weak self] in self?.trackpadFeedback.quietMove(at: $0) }
    engine.onChange = { [weak self] in self?.engineChanged() }
    engine.onEdit = { [weak self] in
      guard let self else { return }
      if self.emoji.isSearching { return self.refreshEmojiSearch() }
      self.refreshReturnKey()
      self.refreshStrip()
      self.host?.fullKeyboardTyped()
    }
    engine.onEmojiKey = { [weak self] in self?.emojiKeyTapped() }
    emoji.target.onSearchReturn = { [weak self] in self?.endEmojiSearch() }
    engine.onLanguageSwipe = { [weak self] in self?.switchLanguage(by: $0) }
    engine.onDismissKey = { [weak self] in self?.controller?.dismissKeyboard() }

    engine.performBatchUpdates {
      engine.autocorrect.isEnabled = settings.autocorrect
      engine.autocorrect.allowsSwearing = settings.suggestSwearWords
      engine.autoCapitalizes = settings.autoCapitalization
      engine.showsKeyPopups = settings.keyPopups
      engine.periodPunctuation = settings.periodPunctuation
      engine.trackpadSelectionState.enabled = false  // Hex's two-thumb selection
      engine.trackpadSelectionState.hapticsEnabled = settings.trackpadHaptics
      syncLanguage()
    }
    registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitVerticalSizeClass.self]) { (view: FullKeyboardView, _) in
      view.applyAppearance()
      view.setNeedsLayout()
    }
    applyAppearance()
    // The person's text replacements and the names in their contacts. iOS calls back on a thread of its own: without
    // @Sendable, Swift takes this for main-thread code and ends the keyboard.
    controller.requestSupplementaryLexicon { @Sendable [weak self] lexicon in
      nonisolated(unsafe) let lexicon = lexicon
      DispatchQueue.main.async {
        self?.engine.autocorrect.loadLexicon(lexicon)
        self?.engine.refreshSuggestions()
      }
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }

  // MARK: - Coming and going

  func appear(words: [String]) {
    strip.appearing = true
    closeEmojiPanel()
    if engine.autocorrect.vocabulary != words { engine.autocorrect.setVocabulary(words) }
    plane.cancelAllTouches()
    syncLanguage()
    syncSwipeTyping()
    engine.configureForField()
    refreshEmojiKey()
    applyAppearance()
    refreshReturnKey()
    refreshStrip()
    if allowsHaptics {
      let ticks = self.ticks ?? CoreHapticsKeyTickDriver()
      self.ticks = ticks
      ticks.prepare()
    }
  }

  func didAppear() {
    strip.appearing = false
    guard !hasWarmedUp else { return }
    hasWarmedUp = true
    // After the first frame: iOS's spelling checker takes a moment to start.
    DispatchQueue.main.async { [weak self] in
      (self?.engine.autocorrect.checker as? SystemTextChecker)?.warmUp()
      self?.engine.refreshSuggestions()
    }
  }

  func disappear() {
    closeEmojiPanel()
    plane.cancelAllTouches()
    hidePopup()
    ticks?.tearDown()
    ticks = nil
  }

  func memoryWarning() {
    KeyboardKeyPlaneView.purgeCaches()
    forgetEmojiLibrary()
    ticks?.tearDown()
    ticks = nil
  }

  /// The field or its text changed, by these keys or not.
  func textDidChange() {
    applyAppearance()
    // The keys type into the search, whatever happens in the field.
    if emoji.isSearching { return }
    if engine.didSwitchField {
      plane.cancelAllTouches()
      engine.configureForField()
      refreshEmojiKey()
    } else {
      engine.textDidChange()
    }
    refreshReturnKey()
    refreshStrip()
  }

  func dictationChangedText() {
    engine.forgetTextAroundKeys()
    engine.textDidChange()
    refreshReturnKey()
    refreshStrip()
  }

  /// Not `isHidden`: the finger that holds Dictate is still on the key.
  func setStripHidden(_ hidden: Bool) {
    isStripHidden = hidden
    if hidden { closeEmojiPanel() }  // a dictation's strip would lie over it
    for view in [strip, dictateKey] as [UIView] {
      view.alpha = hidden ? 0 : 1
      view.accessibilityElementsHidden = hidden
    }
    dictateKey.isAccessibilityElement = !hidden
  }

  /// VoiceOver's order. By place it would go from the first suggestion to the letters and come back for the others: the
  /// view of the keys lies over the suggestions too.
  override var accessibilityElements: [Any]? {
    get {
      let views: [UIView?] = [strip, dictateKey, emoji.searchField, emoji.results, emoji.panel, plane, globe]
      return views.compactMap { $0 }.filter { !$0.isHidden && !$0.accessibilityElementsHidden }
    }
    set {}
  }

  // MARK: - Size

  /// The iPhone Duo. `InputModeListTouch` and `KeyboardPosture` ask for it here.
  static let isFoldable: Bool = {
    var system = utsname()
    uname(&system)
    let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"]
    let model = withUnsafeBytes(of: &system.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    return KeyboardPosture.foldableModels.contains(simulated ?? model)
  }()

  private var orientation: KeyboardOrientation {
    padOrientation ?? (traitCollection.verticalSizeClass == .compact ? .landscape : .portrait)
  }

  var preferredHeight: CGFloat { keysHeight + emoji.searchLift }

  /// Without the room that the emoji search takes above the keys.
  var keysHeight: CGFloat {
    KeyboardLayout.height(
      for: orientation, posture: engine.posture, phoneSize: engine.phoneSize, pad: engine.pad, numberRow: engine.hasNumberRow)
  }

  /// How much of the emoji search's room the view has so far: iOS gives it a moment later.
  private var lift: CGFloat { max(0, min(emoji.searchLift, bounds.height - keysHeight)) }

  /// The emoji panel has none; its search, which has the letter keys, does.
  private var showsGlobe: Bool { engine.layout.key(.globe) != nil && (emoji.panel == nil || emoji.isSearching) }

  /// Which iPhone, and how it is held, from the keyboard's window.
  private func followScreen() {
    guard let screen = window?.windowScene?.screen ?? window?.screen else { return }
    let size = screen.bounds.size
    let posture = KeyboardPosture.current(screenSize: size, isFoldable: Self.isFoldable)
    let pad = traitCollection.userInterfaceIdiom == .pad
      ? KeyboardPadPlacement.current(screenSize: size, keyboardWidth: bounds.width) : nil
    engine.posture = posture
    engine.phoneSize = KeyboardPhoneSize.current(screenSize: size)
    engine.windowInset = posture == .phone ? 0 : max(0, (size.width - bounds.width) / 2)
    engine.pad = pad
    padOrientation = pad.map {
      KeyboardPadPlacement.orientation(screenSize: size, placement: $0, keyboardWidth: bounds.width)
    }
    engine.showsGlobe = controller?.needsInputModeSwitchKey == true && pad != .floating
    // At every layout: when the iPhone is turned, `preferredHeight` has changed before this runs. The same height again
    // does nothing (FullKeyboard.followHeight).
    host?.fullKeyboardHeightChanged()
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    engine.performBatchUpdates {
      followScreen()
      engine.orientation = orientation
      engine.horizontalInset = orientation == .landscape ? max(safeAreaInsets.left, safeAreaInsets.right) : 0
      engine.width = bounds.width
      engine.availableHeight = bounds.height - self.lift
    }
    let lift = self.lift
    let layout = engine.layout
    let metrics = layout.metrics
    if emoji.isSearching, emoji.searchLift != metrics.stripHeight {  // the iPhone was turned
      emoji.searchLift = metrics.stripHeight
      host?.fullKeyboardHeightChanged()
    }
    let content = CGRect(x: 0, y: lift, width: bounds.width, height: bounds.height - lift)
    for view in [plane, callout, accentCallout] as [UIView] { view.frame = content }

    let origin = layout.stripFrame.origin
    func inStrip(_ frame: CGRect) -> CGRect { frame.offsetBy(dx: -origin.x, dy: -origin.y) }
    strip.frame = layout.stripFrame.offsetBy(dx: 0, dy: lift)
    strip.slotFrames = layout.stripSlotFrames.map(inStrip)
    strip.pillInset = metrics.stripInset
    strip.textCenterY = metrics.stripTextCenter
    strip.chipHeight = metrics.stripChipHeight
    strip.appleBar = metrics.appleBar
    strip.dividerBesideHex = metrics.appleBar
    strip.barMidX = layout.stripBarFrame.midX - origin.x

    if let key = layout.key(.hex) {
      dictateKey.frame = key.hitFrame.offsetBy(dx: 0, dy: lift)
      dictateKey.centerY = metrics.stripTop + metrics.stripTextCenter - key.hitFrame.minY
    }
    globe.isHidden = !showsGlobe
    if let key = layout.key(.globe) { globe.frame = key.hitFrame.offsetBy(dx: 0, dy: lift) }
    layoutEmoji(lift: lift)
    plane.setNeedsDisplay()
    keyElements.sync()
    updatePopup()
  }

  // MARK: - What it shows

  private func applyAppearance() {
    let next = FullKeyboardPalette(isDark: FullKeyboardPalette.isDark(traits: traitCollection))
    guard next != palette else { return }
    palette = next
    strip.palette = next
    plane.palette = next
    callout.palette = next
    callout.setNeedsDisplay()
    accentCallout.palette = next
    dictateKey.palette = next
    paintEmoji(next)
  }

  func refreshReturnKey() {
    plane.returnStyle = ReturnKeyStyle(engine.target.returnKeyType)
    plane.returnIsEnabled = ReturnKeyStyle.isEnabled(
      automatically: engine.target.enablesReturnKeyAutomatically, hasText: engine.target.hasText)
  }

  func refreshStrip() {
    strip.update(
      suggestions: withEmoji(engine.suggestions), showsUndo: false, statusText: nil, clipboard: nil, fullAccessHint: false,
      notice: nil, showsClipboardHistory: false)
  }

  private func engineChanged() {
    if !engine.isTrackpadActive { trackpadFeedback.end() }
    plane.invalidateChanges()
    keyElements.sync()
    updatePopup()
    refreshStrip()
    if globe.isHidden == showsGlobe || dictateKey.frame != engine.layout.key(.hex)?.hitFrame.offsetBy(dx: 0, dy: lift) {
      setNeedsLayout()
    }
  }

  // MARK: - The letter over a pressed key

  private var popupKey: KeyKind?
  private var popupLinger: DispatchWorkItem?

  private func updatePopup() {
    if let menu = engine.activeAccentMenu {
      hidePopup()
      accentCallout.show(menu)
      return
    }
    accentCallout.show(nil)
    if engine.showsKeyPopups, let key = engine.previewKey, let balloon = engine.layout.balloon(for: key) {
      hidePopup()
      let label = KeyboardKeyPlaneView.keycapLabel(engine.displayLabel(for: key))
      callout.show(balloon, label: label, style: KeyCalloutView.style(for: label))
      popupKey = key.kind
    } else if let popupKey, engine.touches.isEmpty {
      // It stays a moment after the finger lifts, as Apple's does.
      guard popupLinger == nil else { return }
      plane.lingeringKind = popupKey
      let work = DispatchWorkItem { [weak self] in self?.hidePopup() }
      popupLinger = work
      DispatchQueue.main.asyncAfter(deadline: .now() + KeyCalloutView.linger, execute: work)
    } else if popupLinger == nil {
      hidePopup()
    }
  }

  func hidePopup() {
    popupLinger?.cancel()
    popupLinger = nil
    popupKey = nil
    plane.lingeringKind = nil
    callout.show(nil, label: "")
  }

  // MARK: - Touches

  private var allowsHaptics: Bool { controller?.hasFullAccess == true && settings.haptics }

  /// A click and a tick, on every key. The click is iOS's to play or not (KeyboardInputView.swift).
  func keyFeedback() {
    UIDevice.current.playInputClick()
    if allowsHaptics { ticks?.tick(strength: settings.hapticStrength) }
  }

  func selectionFeedback() {
    if allowsHaptics { selectionTick.selectionChanged() }
  }

  @objc private func globeTouched(_ sender: UIButton, with event: UIEvent) {
    if let controller { globeTouch.forward(sender, with: event, to: controller) }
  }
}
