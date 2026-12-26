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
  static func ribbonNeed(countsNeuralEngine: Bool) -> UInt64 { (countsNeuralEngine ? 800 : 300) * megabyte }

  static func allows(_ model: CleanupModel, available: UInt64, ribbonLoaded: Bool, countsNeuralEngine: Bool) -> Bool {
    available >= need(model) + margin + (ribbonLoaded ? 0 : ribbonNeed(countsNeuralEngine: countsNeuralEngine))
  }
}
