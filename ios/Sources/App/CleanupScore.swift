import Foundation

/// `-testCleanupSet` (test builds only): the app's half of the self-correction set, through Text Edit
/// (tools/cleanup-score.sh). It cleans up as a session does, with a pipeline of its own.
@MainActor
enum CleanupScore {
  static func runIfAsked() {
    let settings = AppSettings.shared
    let log: @Sendable (String) -> Void = { line in Task { @MainActor in AppLog.shared.add(line) } }
    let pipeline = DictationPipeline(
      transcriber: RibbonTranscriber.shared, cleaner: LlamaCleaner(fits: { MemoryBudget.allowsNow($0) }, log: log))
    TestInput.scoreCleanupInApp { heard in
      let model = CleanupModel.choose(
        picked: settings.cleanupModel, downloaded: ModelFiles.downloadedCleanupModels(),
        memoryBytes: ProcessInfo.processInfo.physicalMemory)
      if model == nil { AppLog.shared.add("test: no Text Edit model for the cleanup set") }
      return await pipeline.cleanUp(heard: heard, options: settings.dictationOptions)
    }
  }
}
