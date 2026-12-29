// Copied, with changes, from Hex (https://github.com/anomalyco/hex),
// ios/HEXShared/FullKeyboard/View/FullKeyboardView+Emoji.swift (commit d4d2827). MIT License, Copyright (c) 2026
// Christopher Langton. The full notice is in NOTICE.
// Left out: typing logs, and Hex's experiments (shortcodes, ABC under the emoji key).
import UIKit

/// What the emoji key, its panel and its search keep between calls.
@MainActor
final class FullKeyboardEmoji {
  /// The field, or the emoji search while one is open: what the letter keys type into.
  let target: EmojiRoutedTarget
  /// Which emoji the person picks, and in which skin tone. Kept in the keyboard's own settings, on this iPhone.
  lazy var usage = EmojiUsageStore()
  /// The names and keywords, read from the framework on the first use, and given back on a memory warning.
  var library: EmojiLibrary?
  var libraryLanguage: KeyboardLanguage?
  var panel: EmojiPanelView?
  var searchField: EmojiSearchField?
  var results: EmojiRowView?
  var resultEntries: [Int] = []
  /// The room above the keys that the search's results take.
  var searchLift: CGFloat = 0
  /// The suggestions offer emoji in this field.
  var suggests = false
  /// The last suggestions with emoji, and what they were made from: the keys ask at every touch.
  var shown: (words: [KeyboardSuggestion], before: String?, with: [KeyboardSuggestion])?

  init(field: KeyboardTextTarget) { target = EmojiRoutedTarget(document: field) }

  var isSearching: Bool { target.isSearching }
}

extension FullKeyboardView {
  /// Emoji where a field takes any text: not in web addresses, email addresses or ASCII-only fields.
  func refreshEmojiKey() {
    let settings = FullKeyboardSettings()
    let type = emoji.target.document.keyboardType
    let takesEmoji: Bool = {
      guard case .keys(let kind, _) = KeyboardFieldRouting.route(for: type), kind.takesWords else { return false }
      return type != .asciiCapable
    }()
    emoji.suggests = settings.emojiSuggestions && takesEmoji
    let shows = settings.emojiKey && takesEmoji
    if !shows { closeEmojiPanel() }  // the person went on to another field
    guard engine.showsEmoji != shows else { return }
    engine.showsEmoji = shows
    plane.setNeedsDisplay()
    setNeedsLayout()
  }

  func loadEmojiLibrary() -> EmojiLibrary? {
    // The panel keeps the names it was opened with; after a switch of language the next one has the new names.
    if emoji.library == nil || (emoji.panel == nil && emoji.libraryLanguage != engine.language) {
      emoji.libraryLanguage = engine.language
      emoji.library = EmojiLibrary.bundled(language: engine.language.rawValue, bundle: .fullKeyboard)
    }
    return emoji.library
  }

  func forgetEmojiLibrary() {
    emoji.panel?.glyphs.purge()
    guard emoji.panel == nil else { return }
    emoji.library = nil
    EmojiLibrary.evictCached()
  }

  func paintEmoji(_ palette: FullKeyboardPalette) {
    emoji.panel?.palette = palette
    emoji.searchField?.palette = palette
    emoji.results?.palette = palette
  }

  // MARK: - The panel

  func emojiKeyTapped() {
    if emoji.isSearching { return endEmojiSearch() }
    guard isStripHidden else { return openEmojiPanel() }
    // A message in the dictation strip gives way, as it does to typing. A dictation under way does not.
    host?.fullKeyboardTyped()
    DispatchQueue.main.async { [weak self] in
      guard let self, !self.isStripHidden else { return }
      self.openEmojiPanel()
    }
  }

  private func openEmojiPanel() {
    guard emoji.panel == nil, let palette, let library = loadEmojiLibrary() else { return }
    engine.commitHangulComposition()
    plane.cancelAllTouches()
    let panel = EmojiPanelView(library: library, usage: emoji.usage)
    panel.lettersTitle = engine.language.lettersKeyLabel
    panel.palette = palette
    panel.showsKeyPopups = engine.showsKeyPopups
    panel.onKeyDown = { [weak self] in self?.keyFeedback() }
    panel.onSelectionStep = { [weak self] in self?.selectionFeedback() }
    panel.onInsert = { [weak self] text, entry, source in self?.insertEmoji(text, entry: entry, source: source) }
    panel.onDelete = { [weak self] in self?.engine.deleteBackward(source: "emoji") }
    panel.onDeleteRepeat = { [weak self] held in self?.engine.repeatDelete(heldFor: held) }
    panel.onLetters = { [weak self] in self?.closeEmojiPanel() }
    panel.onSearch = { [weak self] in self?.beginEmojiSearch() }
    insertSubview(panel, belowSubview: callout)
    emoji.panel = panel
    for view in [plane, strip, dictateKey] as [UIView] { view.isHidden = true }
    hidePopup()
    accentCallout.isHidden = true
    fillEmojiPanel()
    setNeedsLayout()
    layoutIfNeeded()
  }

  /// The panel's suggestions for the text before the cursor, and the emoji the person uses most.
  private func fillEmojiPanel() {
    emoji.panel?.fill(before: engine.typingContext ?? emoji.target.document.documentContextBeforeInput)
  }

  func closeEmojiPanel() {
    endEmojiSearch()
    guard let panel = emoji.panel else { return }
    panel.tearDown()
    panel.removeFromSuperview()
    emoji.panel = nil
    for view in [plane, strip, dictateKey] as [UIView] { view.isHidden = false }
    engine.textDidChange()
    refreshReturnKey()
    refreshStrip()
    setNeedsLayout()
  }

  private func insertEmoji(_ text: String, entry: Int, source: String) {
    engine.commitHangulComposition()
    if emoji.isSearching {
      // The keys type into the search, but the emoji goes into the field.
      emoji.target.document.insertText(text)
      host?.fullKeyboardTyped()
    } else {
      engine.insertEmoji(text, source: "emoji_\(source)")
    }
    if let library = emoji.library, entry < library.entries.count { emoji.usage.record(library.entries[entry].emoji) }
  }

  /// An emoji picked from the suggestions counts as one from the panel does.
  func recordEmojiUse(_ text: String) {
    guard let library = loadEmojiLibrary(), let entry = library.entryByEmoji[text] else { return }
    emoji.usage.record(library.entries[entry].emoji)
  }

  // MARK: - The search

  private func beginEmojiSearch() {
    guard let panel = emoji.panel, let palette, !emoji.isSearching else { return }
    emoji.target.query = ""
    panel.isHidden = true

    let field = EmojiSearchField()
    field.palette = palette
    field.onClose = { [weak self] in self?.endEmojiSearch() }
    addSubview(field)
    emoji.searchField = field
    let results = EmojiRowView()
    results.renderer = panel.glyphs
    results.palette = palette
    results.fontSize = panel.rowFontSize
    results.emptyText = "No emoji"
    results.onPick = { [weak self] index in
      guard let self, index < self.emoji.resultEntries.count, let panel = self.emoji.panel else { return }
      self.keyFeedback()
      let entry = self.emoji.resultEntries[index]
      self.insertEmoji(panel.display(for: entry), entry: entry, source: "search")
    }
    addSubview(results)
    emoji.results = results

    plane.isHidden = false
    emoji.searchLift = engine.layout.metrics.stripHeight
    host?.fullKeyboardHeightChanged()
    engine.configureForField()
    refreshReturnKey()
    refreshEmojiSearch()
    setNeedsLayout()
    layoutIfNeeded()
  }

  /// The results for what is typed; the panel's suggestions while that is nothing.
  func refreshEmojiSearch() {
    guard let panel = emoji.panel, let query = emoji.target.query else { return }
    emoji.searchField?.query = query
    let library = panel.library
    var boost: [Int: Float] = [:]
    for (text, score) in panel.usage.ranked(limit: 32) {
      if let entry = library.entryByEmoji[text] { boost[entry] = score }
    }
    emoji.resultEntries = query.trimmingCharacters(in: .whitespaces).isEmpty
      ? panel.suggestions : EmojiSuggester.search(query, library: library, usage: boost)
    emoji.results?.setItems(emoji.resultEntries.map { (panel.display(for: $0), library.name(of: $0)) })
  }

  func endEmojiSearch() {
    guard emoji.isSearching else { return }
    emoji.target.query = nil
    plane.cancelAllTouches()
    emoji.searchField?.removeFromSuperview()
    emoji.searchField = nil
    emoji.results?.removeFromSuperview()
    emoji.results = nil
    emoji.resultEntries = []
    emoji.searchLift = 0
    host?.fullKeyboardHeightChanged()
    engine.configureForField()
    refreshReturnKey()
    plane.isHidden = true
    emoji.panel?.isHidden = false
    fillEmojiPanel()
    setNeedsLayout()
    refreshEmojiKey()  // the field may have changed meanwhile
  }

  func layoutEmoji(lift: CGFloat) {
    let layout = engine.layout, metrics = layout.metrics, inset = layout.horizontalInset
    if let panel = emoji.panel {
      // At one height, also while the search's room comes and goes: a new height would move its emoji sideways.
      let height = min(bounds.height, keysHeight)
      panel.frame = CGRect(x: 0, y: bounds.height - height, width: bounds.width, height: height)
      panel.metrics = metrics
      panel.horizontalInset = inset
    }
    let band = metrics.stripLineBand
    emoji.searchField?.frame = CGRect(
      x: inset, y: metrics.stripTop + lift + band.top, width: bounds.width - 2 * inset, height: band.height)
    emoji.results?.frame = CGRect(
      x: inset + metrics.side, y: 0, width: bounds.width - 2 * (inset + metrics.side), height: lift)
  }

  // MARK: - Among the suggestions

  /// The suggestions with emoji: for the word just finished ("pizza " offers 🍕), or for the one being typed.
  func withEmoji(_ suggestions: [KeyboardSuggestion]) -> [KeyboardSuggestion] {
    guard emoji.suggests, emoji.panel == nil else { return suggestions }
    let before = engine.typingContext ?? engine.textBefore
    if let shown = emoji.shown, shown.words == suggestions, shown.before == before { return shown.with }
    let result = addEmoji(to: suggestions)
    emoji.shown = (suggestions, before, result)
    return result
  }

  private func addEmoji(to suggestions: [KeyboardSuggestion]) -> [KeyboardSuggestion] {
    guard suggestions.isEmpty || suggestions.first?.kind == .nextWord else {
      return withTypedWordEmoji(suggestions) ?? suggestions
    }
    let found = emojiForFinishedWord()
    guard !found.isEmpty else { return suggestions }
    // Next words fill the other slots; one emoji takes the middle.
    let words = Array(suggestions.prefix(max(0, 3 - found.count)))
    return found.count == 1 && words.count == 2 ? [words[0], found[0], words[1]] : found + words
  }

  private func emojiForFinishedWord() -> [KeyboardSuggestion] {
    guard engine.target.autocorrectionType != .no,
      let before = engine.typingContext ?? emoji.target.document.documentContextBeforeInput,
      before.hasSuffix(" "), !before.hasSuffix("  "), let library = loadEmojiLibrary()
    else { return [] }
    return EmojiSuggester.forFinishedWord(before, library: library).map { suggestion($0, in: library) }
  }

  /// The emoji of a whole word that is being typed: in the next empty slot, else in place of the runner-up. Never in
  /// place of what was typed, of what space puts in, or of the person's own words. Nil leaves the suggestions alone.
  private func withTypedWordEmoji(_ suggestions: [KeyboardSuggestion]) -> [KeyboardSuggestion]? {
    guard fieldTakesTypedWordEmoji, !suggestions.contains(where: { $0.kind == .swiped }),
      let token = AutocorrectEngine.currentToken(in: engine.typingContext ?? engine.textBefore),
      token.count >= 2, token.allSatisfy(\.isLetter),
      !(engine.target.documentContextAfterInput?.first.map { $0.isLetter || $0.isNumber } ?? false),
      !suggestions.contains(where: {
        $0.willAutoReplace && $0.replacement.caseInsensitiveCompare(token) != .orderedSame
      }),
      let library = loadEmojiLibrary(),
      let entry = EmojiSuggester.forWord(EmojiText.fold(token), library: library, limit: 1).first
    else { return nil }
    let chip = suggestion(entry, in: library)
    if suggestions.count < 3 { return suggestions + [chip] }
    let autocorrect = engine.autocorrect
    func keeps(_ item: KeyboardSuggestion) -> Bool {
      item.kind == .keepLiteral || item.kind == .revert || item.willAutoReplace
        || autocorrect.isVocabularySpelling(item.replacement) || autocorrect.isOwnSpelling(item.replacement)
        || autocorrect.vocabularyCompletion(for: token) == item.replacement
    }
    guard let slot = [2, 1].first(where: { !keeps(suggestions[$0]) }) else { return nil }
    var changed = suggestions
    changed[slot] = chip
    return changed
  }

  private var fieldTakesTypedWordEmoji: Bool {
    let refused: Set<UITextContentType> = [.password, .newPassword, .oneTimeCode, .username, .emailAddress, .URL]
    return engine.target.autocorrectionType != .no && engine.target.isSecureTextEntry != true
      && !(engine.target.textContentType.map(refused.contains) ?? false)
  }

  /// In the skin tone the person picked for it.
  private func suggestion(_ entry: Int, in library: EmojiLibrary) -> KeyboardSuggestion {
    let item = library.entries[entry]
    let tone = item.hasTones ? emoji.usage.tone(for: item.emoji) : 0
    let text = tone > 0 ? item.tones[tone - 1] : item.emoji
    return KeyboardSuggestion(displayText: text, replacement: text, kind: .emoji)
  }
}
