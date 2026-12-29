import Foundation

/// Which languages the dictation keyboard offers at once, and which under More languages…. After Hex's
/// DictationLanguageSwitch.swift, rewritten for our own list of languages. It holds no UIKit, so
/// ios/tests/KeyboardLanguagesTests.swift runs it on Linux.
struct KeyboardLanguages {
  static let maxChoices = 5
  static let recentKey = "owl.keyboard.recentLanguages"
  static let removedKey = "owl.keyboard.removedLanguages"

  /// The language set now; nil detects it.
  private(set) var current: String?
  /// The ones to pick at once, best first: the one set now, the ones picked before, then the iPhone's own.
  private(set) var choices: [String] = []
  /// All others, by name.
  private(set) var more: [String] = []

  private let settings: AppSettings
  private let defaults: UserDefaults
  private let preferred: [String]

  init(settings: AppSettings, defaults: UserDefaults, preferred: [String] = Locale.preferredLanguages) {
    self.settings = settings
    self.defaults = defaults
    self.preferred = preferred
    reload()
  }

  static func name(_ code: String?) -> String {
    let code = code ?? DictationLanguage.auto
    return DictationLanguage.find(code)?.label ?? code
  }

  /// Nil detects the language.
  mutating func pick(_ code: String?) {
    settings.language = code ?? DictationLanguage.auto
    if let code {
      // The one before too: it stays at hand.
      set([code] + [current].compactMap { $0 } + list(Self.recentKey), Self.recentKey)
      set(list(Self.removedKey).filter { $0 != code }, Self.removedKey)
    }
    reload()
  }

  /// Takes a language off the ones to pick at once. It stays under More languages….
  mutating func remove(_ code: String) {
    set(list(Self.recentKey).filter { $0 != code }, Self.recentKey)
    set([code] + list(Self.removedKey), Self.removedKey)
    if current == code { settings.language = DictationLanguage.auto }
    reload()
  }

  /// Reads the settings again: the app may have changed them.
  mutating func reload() {
    let now = settings.language
    current = now == DictationLanguage.auto ? nil : now
    // Ribbon 1 knows some of the languages; the rest need the person's own transcription server.
    let hasServer = settings.remoteTranscription != nil
    let offered = DictationLanguage.all.filter {
      $0.code != DictationLanguage.auto && ($0.onDevice || hasServer || $0.code == now)
    }.map(\.code)
    let removed = list(Self.removedKey)

    var picks = [current].compactMap { $0 }
    for code in list(Self.recentKey) + preferred.compactMap({ Self.match($0, in: offered) })
    where picks.count < Self.maxChoices && offered.contains(code) && !removed.contains(code) && !picks.contains(code) {
      picks.append(code)
    }
    choices = picks
    more = offered.filter { !picks.contains($0) }
  }

  /// "de-CH" is our "de"; "en-AU" is the first English there is.
  private static func match(_ identifier: String, in codes: [String]) -> String? {
    let language = identifier.prefix { $0 != "-" }
    return codes.first { $0 == identifier } ?? codes.first { $0.prefix { $0 != "-" } == language }
  }

  private func list(_ key: String) -> [String] { defaults.stringArray(forKey: key) ?? [] }

  private func set(_ codes: [String], _ key: String) {
    var seen = Set<String>()
    defaults.set(codes.filter { seen.insert($0).inserted }, forKey: key)
  }
}
