import Foundation

/// Text Edit in the keyboard; `KeyboardTextEdit` is the one on the phone.
@MainActor
protocol TextEditModel: AnyObject {
  /// It is downloaded, fits in this iPhone's keyboard, and did not end the last ones.
  var isUsable: Bool { get }
  /// False while Ribbon 1 loads, which needs the room.
  var isReady: Bool { get }
  /// Loads the model, gives its reply and lets the model go again. Throws `TextEditProblem`.
  func reply(to prompt: String, raw: String, maxTokens: Int) async throws -> String
  func memoryWarning()
  func disappear()
}

enum TextEditProblem: Error {
  /// Too little free memory: it was not loaded.
  case noMemory
  /// The text and its cleaned copy do not fit the context the keyboard has room for.
  case tooLong
}

/// Cleans up a take in Polished in the keyboard: by Text Edit where that is downloaded, else by `other`, Apple's model.
/// Whatever goes wrong, the raw text comes back with a note that says why.
///
/// It holds nothing of llama.cpp, so ios/tests/KeyboardCleanupTests.swift runs it on Linux.
@MainActor
final class TextEditCleaner: TakeCleaner {
  private let model: TextEditModel
  private let other: TakeCleaner
  private let words: () -> [String]
  private let customPrompt: () -> String?
  private let timeout: (String) -> TimeInterval
  private let readyWait: () -> TimeInterval

  /// `readyWait`: how long a take waits for `isReady` before `other` gets it.
  init(
    model: TextEditModel, other: TakeCleaner, words: @escaping () -> [String], customPrompt: @escaping () -> String?,
    timeout: @escaping (String) -> TimeInterval = CleanupPrompt.timeout(for:), readyWait: @escaping () -> TimeInterval
  ) {
    self.model = model
    self.other = other
    self.words = words
    self.customPrompt = customPrompt
    self.timeout = timeout
    self.readyWait = readyWait
  }

  /// Text Edit is loaded only once the text is there: its load is short, and the recording needs memory too.
  func warm(language: String) {
    if !model.isUsable || !model.isReady { other.warm(language: language) }
  }

  /// Whether Text Edit can do it, now or in a moment.
  private func canUseModel() async -> Bool {
    guard model.isUsable else { return false }
    let start = Date(), longest = readyWait()
    while !model.isReady {
      guard !Task.isCancelled, -start.timeIntervalSinceNow < longest else { return false }
      try? await Task.sleep(nanoseconds: 50_000_000)
    }
    return true
  }

  func clean(_ text: String, language: String) async -> (text: String?, notes: [DictationNote]) {
    guard await canUseModel() else { return await other.clean(text, language: language) }
    let prompt = CleanupPrompt.onDevice(text, language: language, words: words(), customPrompt: customPrompt())
    // More than one part does not even fit the app's context.
    guard prompt.parts.count == 1, let part = prompt.parts.first else { return (nil, [.tooLongForKeyboard]) }
    let model = self.model
    do {
      // Counted in steps: iOS may suspend a hidden keyboard in the middle.
      let reply = try await withDeadline(timeout(text), step: 1) {
        try await model.reply(to: prompt.rendered(part), raw: part.raw, maxTokens: part.maxTokens)
      }
      return (try prompt.accepted([reply]), [])
    } catch TextEditProblem.tooLong {
      return (nil, [.tooLongForKeyboard])
    } catch TextEditProblem.noMemory {
      return (nil, [.noMemoryForCleanup])
    } catch {
      return (nil, [error is DeadlineExceeded ? .cleanupTimedOut : .cleanupFailed])
    }
  }

  func memoryWarning() {
    model.memoryWarning()
    other.memoryWarning()
  }

  func disappear() {
    model.disappear()
    other.disappear()
  }
}
