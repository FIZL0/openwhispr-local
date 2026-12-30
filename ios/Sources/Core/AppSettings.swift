import Foundation

enum DictationMode: String, Codable, CaseIterable, Sendable {
  /// The words as they were heard.
  case raw
  /// Cleaned up before they are inserted.
  case polished
}

/// The settings the app and the keyboard share. Each is its own key in the App Group's defaults and is read afresh,
/// so a change made in one process is seen in the other and never overwrites a different setting.
final class AppSettings: @unchecked Sendable {  // UserDefaults is thread-safe
  static let defaultIdleTimeout: TimeInterval = 5 * 60
  static let defaultCleanupIdleTimeout: TimeInterval = 5 * 60
  /// The choices of `staysReadyFor`; 0 is off.
  static let readyTimes: [TimeInterval] = [0, 15 * 60, 3600, 8 * 3600]
  static let defaultReadyTime: TimeInterval = 3600

  private let defaults: UserDefaults

  init(defaults: UserDefaults) { self.defaults = defaults }

  private enum Key: String {
    case summaryModel, remoteTranscriptionModel
    case language, mode, cleanupPrompt, wordList, idleTimeout, cleanupIdleTimeout, cleanupModel, returnsToHost
    case cleansWhileTalking, usesFullKeyboard, polishedCleanup, staysReadyFor
    case remoteCleanupURL, remoteCleanupKey, remoteCleanupModel
    case remoteTranscriptionURL, remoteTranscriptionKey
    var name: String { "owl.settings." + rawValue }
  }

  private func string(_ key: Key) -> String { defaults.string(forKey: key.name) ?? "" }
  private func set(_ value: Any?, _ key: Key) {
    if let value { defaults.set(value, forKey: key.name) } else { defaults.removeObject(forKey: key.name) }
  }

  /// A `DictationLanguage` code; "auto" detects the language.
  var language: String {
    get { let code = string(.language); return code.isEmpty ? DictationLanguage.auto : code }
    set { set(newValue, .language) }
  }

  var mode: DictationMode {
    get { DictationMode(rawValue: string(.mode)) ?? .polished }
    set { set(newValue.rawValue, .mode) }
  }

  /// The prompt Settings shows. Saving blank text or the unedited default stores nothing, so the default stays in use.
  var cleanupPrompt: String {
    get { customCleanupPrompt ?? CleanupPrompt.upstreamDefault }
    set {
      let blank = newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      set(blank || newValue == CleanupPrompt.upstreamDefault ? nil : newValue, .cleanupPrompt)
    }
  }

  /// The person's own prompt, or nil while the default is in use (each model then gets the default made for it).
  var customCleanupPrompt: String? {
    let prompt = string(.cleanupPrompt)
    return prompt.isEmpty ? nil : prompt
  }

  func resetCleanupPrompt() { set(nil, .cleanupPrompt) }

  /// Names and terms whose spelling cleanup keeps.
  var wordList: [String] {
    get { defaults.stringArray(forKey: Key.wordList.name) ?? [] }
    set { set(newValue, .wordList) }
  }

  /// How long a session stays open with no dictation, in seconds.
  var idleTimeout: TimeInterval {
    get { let t = defaults.double(forKey: Key.idleTimeout.name); return t > 0 ? t : Self.defaultIdleTimeout }
    set { set(newValue, .idleTimeout) }
  }

  /// How long the cleanup model stays in memory with no dictation, in seconds. It never outlasts the session.
  var cleanupIdleTimeout: TimeInterval {
    get { let t = defaults.double(forKey: Key.cleanupIdleTimeout.name); return t > 0 ? t : Self.defaultCleanupIdleTimeout }
    set { set(newValue, .cleanupIdleTimeout) }
  }

  /// Whether each stretch of speech is worked on during the recording ("Clean up while I talk").
  var cleansWhileTalking: Bool {
    get { defaults.bool(forKey: Key.cleansWhileTalking.name) }
    set { set(newValue, .cleansWhileTalking) }
  }

  /// Whether the dictation keyboard has letter keys too ("Full keyboard"). Off unless the person turns it on.
  var usesFullKeyboard: Bool {
    get { defaults.bool(forKey: Key.usesFullKeyboard.name) }
    set { set(newValue, .usesFullKeyboard) }
  }

  /// Where Polished text is cleaned up with the app closed, once the person picked; nil: `PolishedCleanup.standard`.
  var pickedPolishedCleanup: PolishedCleanup? {
    get { PolishedCleanup(rawValue: string(.polishedCleanup)) }
    set { set(newValue?.rawValue, .polishedCleanup) }
  }

  /// How long the app keeps running after its last cleanup for the keyboard, in seconds, so that it is not opened for the
  /// next one; 0 is not at all.
  var staysReadyFor: TimeInterval {
    get { defaults.object(forKey: Key.staysReadyFor.name) as? Double ?? Self.defaultReadyTime }
    set { set(newValue, .staysReadyFor) }
  }

  /// Whether the app sends the person back to the app they were in, once the keyboard has opened it.
  var returnsToHost: Bool {
    get { defaults.object(forKey: Key.returnsToHost.name) as? Bool ?? true }
    set { set(newValue, .returnsToHost) }
  }

  /// The on-device cleanup model the person picked; nil uses the one recommended for the phone.
  var cleanupModel: CleanupModel? {
    get { CleanupModel(rawValue: string(.cleanupModel)) }
    set { set(newValue?.rawValue, .cleanupModel) }
  }

  /// The on-device model the person picked for meeting summaries; nil uses the one recommended for the phone.
  var summaryModel: SummaryModel? {
    get { SummaryModel(rawValue: string(.summaryModel)) }
    set { set(newValue?.rawValue, .summaryModel) }
  }

  var remoteCleanupURL: String {
    get { string(.remoteCleanupURL) }
    set { set(newValue, .remoteCleanupURL) }
  }
  var remoteCleanupKey: String {
    get { string(.remoteCleanupKey) }
    set { set(newValue, .remoteCleanupKey) }
  }
  var remoteCleanupModel: String {
    get { string(.remoteCleanupModel) }
    set { set(newValue, .remoteCleanupModel) }
  }
  var remoteTranscriptionURL: String {
    get { string(.remoteTranscriptionURL) }
    set { set(newValue, .remoteTranscriptionURL) }
  }
  var remoteTranscriptionKey: String {
    get { string(.remoteTranscriptionKey) }
    set { set(newValue, .remoteTranscriptionKey) }
  }
  /// Empty sends `RemoteClient.defaultTranscriptionModel`.
  var remoteTranscriptionModel: String {
    get { string(.remoteTranscriptionModel) }
    set { set(newValue, .remoteTranscriptionModel) }
  }

  /// The servers as the pipeline uses them; nil while the address is empty or not one.
  var remoteCleanup: RemoteServer? {
    RemoteServer(address: remoteCleanupURL, apiKey: remoteCleanupKey, model: remoteCleanupModel)
  }
  var remoteTranscription: RemoteServer? {
    RemoteServer(address: remoteTranscriptionURL, apiKey: remoteTranscriptionKey, model: remoteTranscriptionModel)
  }
}

#if os(iOS)
extension AppSettings {
  /// The App Group's settings. Without an App Group (a signature that carries none) each process has its own.
  static let shared = AppSettings(defaults: AppGroup.defaults ?? .standard)
}
#endif
