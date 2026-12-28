import Foundation

/// Whether a cleanup model fits in the memory iOS still allows the app, beside Ribbon 1.
///
/// The model's file is mapped, not copied, so iOS does not count its weights: what counts is llama.cpp's own working
/// memory. From iOS 27 on the Neural Engine's memory counts as the app's too, so Ribbon 1 weighs more there.
enum MemoryBudget {
  private static let megabyte: UInt64 = 1_048_576
  /// Left free whatever else is loaded: the recording, the audio system, and a warning before iOS ends the app.
  static let margin = 200 * megabyte

  /// llama.cpp's working memory with the model loaded, rounded up from what was measured on the iPhone 15 Pro
  /// (journal of F2); 4B is an estimate.
  static func need(_ model: CleanupModel) -> UInt64 {
    switch model {
    case .textEdit08B: return 300 * megabyte
    case .textEdit2B: return 500 * megabyte
    case .textEdit4B: return 800 * megabyte
    }
  }

  /// What to keep free for Ribbon 1 while it is not loaded yet: its peak, measured on the iPhone 15 Pro.
  /// On the CPU alone (`RibbonUnits`) it is Dictus's figure, 440 to 510 MB on an A12X, rounded up.
  static func ribbonNeed(countsNeuralEngine: Bool, onCPU: Bool = false) -> UInt64 {
    (onCPU ? 600 : countsNeuralEngine ? 800 : 300) * megabyte
  }

  /// Whether Ribbon 1 may be loaded ahead of its use. A dictation that waits for it loads it in any case.
  static func allowsRibbon(available: UInt64, countsNeuralEngine: Bool, onCPU: Bool = false) -> Bool {
    available >= ribbonNeed(countsNeuralEngine: countsNeuralEngine, onCPU: onCPU) + margin
  }

  static func allows(
    _ model: CleanupModel, available: UInt64, ribbonLoaded: Bool, countsNeuralEngine: Bool, ribbonOnCPU: Bool = false
  ) -> Bool {
    available >= need(model) + margin
      + (ribbonLoaded ? 0 : ribbonNeed(countsNeuralEngine: countsNeuralEngine, onCPU: ribbonOnCPU))
  }
}
