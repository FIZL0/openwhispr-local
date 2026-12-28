import FluidAudio
import Foundation

/// Where the downloaded models are: in our folder of the App Group, or in the app's own when it has no App Group. They
/// are left out of backups. Whoever downloads a model puts it exactly here.
enum ModelFiles {
  static var folder: URL {
    let base = AppGroup.folder ?? URL.applicationSupportDirectory
    var folder = base.appendingPathComponent("Models", isDirectory: true)
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try? folder.setResourceValues(values)
    return folder
  }

  static func cleanup(_ model: CleanupModel) -> URL { folder.appendingPathComponent(model.fileName) }

  /// The cleanup models that are here whole. A download is moved here only once it is checked, so its size will do.
  static func downloadedCleanupModels() -> Set<CleanupModel> {
    Set(CleanupModel.allCases.filter { model in
      let attributes = try? FileManager.default.attributesOfItem(atPath: cleanup(model).path)
      return (attributes?[.size] as? NSNumber)?.int64Value == model.sizeBytes
    })
  }

  /// Ribbon 1's unpacked Core ML files.
  static var ribbon: URL { folder.appendingPathComponent("openwhispr-ribbon-1", isDirectory: true) }
  /// Written last, once Ribbon 1 is unpacked whole.
  static var ribbonMark: URL { ribbon.appendingPathComponent(".unpacked") }
  static var hasRibbon: Bool { FileManager.default.fileExists(atPath: ribbonMark.path) }

  /// Whether Ribbon 1's files are all there. When not, it counts as not downloaded from here on, so that Settings offers
  /// the download again: nothing is fetched before the person taps it.
  static func checkRibbon() -> Bool {
    let missing = RibbonFiles.missing(
      in: ribbon,
      models: [
        ModelNames.ASR.preprocessorFile, ModelNames.ASR.encoderFile, ModelNames.ASR.decoderFile, ModelNames.ASR.jointV3File,
      ], vocabulary: ModelNames.ASR.vocabularyFile)
    guard !missing.isEmpty else { return true }
    try? FileManager.default.removeItem(at: ribbonMark)
    Task { @MainActor in
      AppLog.shared.add("Ribbon 1 is damaged and has to be downloaded again: \(missing.joined(separator: ", "))")
      ModelDownloads.shared.lookAgain(at: .ribbon)
    }
    return false
  }

  /// FluidAudio's models that tell the voices in a meeting apart. Optional.
  static var speakers: URL { folder.appendingPathComponent(ModelItem.speakersFolder, isDirectory: true) }

  /// The summary models that are here whole.
  static func downloadedSummaryModels() -> Set<SummaryModel> {
    Set(SummaryModel.allCases.filter { ModelItem($0).isInstalled(in: folder) })
  }

  /// FluidAudio's voice detector (Silero), from FluidInference/silero-vad-coreml. Optional.
  static var voiceDetector: URL { folder.appendingPathComponent(ModelNames.VAD.sileroVadFile, isDirectory: true) }
  static var hasVoiceDetector: Bool {
    FileManager.default.fileExists(atPath: voiceDetector.appendingPathComponent("coremldata.bin").path)
  }
}
