import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Apple's Foundation Models, as far as both the app and the keyboard ask about it.
enum AppleModel {
  /// Whether this iPhone has it and Apple Intelligence is on. True too while iOS is still getting the model.
  static var isOn: Bool {
    if TestInput.keyboardCleanupIsMissing { return false }
    #if canImport(FoundationModels)
    if #available(iOS 26.0, *) {
      let availability = SystemLanguageModel.default.availability
      return availability == .available || availability == .unavailable(.modelNotReady)
    }
    #endif
    return false
  }
}

extension AppSettings {
  /// The person's pick, or what suits this iPhone while there is none.
  var polishedCleanup: PolishedCleanup {
    get {
      if let picked = pickedPolishedCleanup { return picked }
      let models = (AppGroup.folder ?? URL.applicationSupportDirectory).appendingPathComponent("Models", isDirectory: true)
      let downloaded = CleanupModel.downloaded(in: models)
      let limit = TextEditInKeyboard.limit(in: AppGroup.defaults ?? .standard)
      return .standard(
        hasAppleModel: AppleModel.isOn, hasTextEdit: !downloaded.isEmpty,
        hasTextEditInKeyboard: downloaded.contains(TextEditInKeyboard.model) && TextEditInKeyboard.fits(limit: limit))
    }
    set { pickedPolishedCleanup = newValue }
  }
}
