// The call to Apple's model follows OpenWhispr (https://github.com/OpenWhispr/openwhispr), openwhispr-mobile/plugins/
// keyboard-extension/ios/KeyboardAppleCleanupRunner.swift, commit 2de8469, with changes: the app's own prompt, parts and
// checks, and a model that is warmed. MIT License, Copyright (c) 2026 Gizmo Labs Inc. See NOTICE.
import Foundation
#if canImport(FoundationModels)
import FoundationModels
import os
#endif

/// A model that can run beside the keyboard; `AppleCleanupModel` is the one on the phone.
@MainActor
protocol KeyboardCleanupModel: AnyObject {
  /// Why it can't clean up this language now; nil when it can.
  func problem(language: String) -> DictationNote?
  /// Gets ready for a request with this system prompt.
  func warm(system: String)
  func reply(to part: CleanupPrompt.Part, system: String) async throws -> String
}

/// Cleans up a take in Polished with the app closed, with the app's cleanup prompt for a general model. Whatever goes
/// wrong, the raw text comes back with a note that says why.
///
/// Without its model part it holds nothing of Apple's, so ios/tests/KeyboardCleanupTests.swift runs it on Linux.
@MainActor
final class KeyboardCleaner: TakeCleaner {
  /// Apple's model shortens a long text: of 600 words it left out a fifth, of 150 next to nothing (F40, iPhone 15 Pro).
  static let maxPartWords = 150

  private let model: KeyboardCleanupModel?
  private let words: () -> [String]
  private let customPrompt: () -> String?
  private let timeout: (String) -> TimeInterval

  init(
    model: KeyboardCleanupModel?, words: @escaping () -> [String], customPrompt: @escaping () -> String?,
    timeout: @escaping (String) -> TimeInterval = CleanupPrompt.timeout(for:)
  ) {
    self.model = model
    self.words = words
    self.customPrompt = customPrompt
    self.timeout = timeout
  }

  func warm(language: String) {
    guard let model, model.problem(language: language) == nil else { return }
    model.warm(system: prompt("", language: language).system)
  }

  func clean(_ text: String, language: String) async -> (text: String?, notes: [DictationNote]) {
    guard let model else { return (nil, [.noAppleIntelligence]) }
    if let problem = model.problem(language: language) { return (nil, [problem]) }
    let prompt = prompt(text, language: language)
    do {
      // Counted in steps: iOS may suspend a hidden keyboard in the middle.
      let replies = try await withDeadline(timeout(text), step: 1) {
        var replies: [String] = []
        for part in prompt.parts { replies.append(try await model.reply(to: part, system: prompt.system)) }
        return replies
      }
      return (try prompt.accepted(replies.map(Self.withoutTags)), [])
    } catch {
      return (nil, [error is DeadlineExceeded ? .cleanupTimedOut : .cleanupFailed])
    }
  }

  /// The model at times gives the text back in the tags it came in.
  private static func withoutTags(_ reply: String) -> String {
    var text = reply.trimmingCharacters(in: .whitespacesAndNewlines)
    if let tag = text.range(of: "<transcript>", options: [.anchored, .caseInsensitive]) { text.removeSubrange(tag) }
    if let tag = text.range(of: "</transcript>", options: [.anchored, .backwards, .caseInsensitive]) {
      text.removeSubrange(tag)
    }
    return text.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  /// The prompt a general model gets on a server, but in parts: Apple's model has room for 4,096 tokens, as Text Edit has
  /// in the app.
  private func prompt(_ text: String, language: String) -> CleanupPrompt {
    let words = CleanupPrompt.capped(words()), custom = customPrompt()
    func whole(_ text: String) -> CleanupPrompt {
      .remote(text, model: nil, language: language, words: words, customPrompt: custom)
    }
    let first = whole(text)
    let parts = TextChunks.split(
      text, maxWords: Self.maxPartWords,
      maxChars: min(Self.maxPartWords * 6, CleanupPrompt.maxChunkChars(text, system: first.system)))
    return CleanupPrompt(system: first.system, parts: parts.flatMap { whole($0).parts }, keepsWords: first.keepsWords)
  }
}

#if canImport(FoundationModels)
/// Apple's Foundation Models. The model runs in a process of iOS, so it takes next to nothing of the keyboard's memory.
@available(iOS 26.0, *)
@MainActor
final class AppleCleanupModel: KeyboardCleanupModel {
  /// iOS's usual guardrails refuse harmless words of the person's own; these are for changing a given text.
  private let model = SystemLanguageModel(guardrails: .permissiveContentTransformations)
  private var warmed: (system: String, session: LanguageModelSession)?
  /// Only for a test build (docs/device-testing.md). Never the text.
  private let log = TestInput.isTestBuild ? Logger(subsystem: "OpenWhisprLocal", category: "speech") : nil

  func problem(language: String) -> DictationNote? {
    if TestInput.keyboardCleanupIsMissing { return .noAppleIntelligence }
    guard model.isAvailable else {
      log?.notice("Apple's model: \(String(describing: self.model.availability), privacy: .public)")
      return model.availability == .unavailable(.modelNotReady) ? .appleModelNotReady : .noAppleIntelligence
    }
    if language != DictationLanguage.auto, !language.isEmpty, !model.supportsLocale(Locale(identifier: language)) {
      return .languageNotCleanedUp
    }
    return nil
  }

  func warm(system: String) {
    let session = LanguageModelSession(model: model, instructions: system)
    session.prewarm(promptPrefix: Prompt("<transcript>\n"))
    warmed = (system, session)
  }

  func reply(to part: CleanupPrompt.Part, system: String) async throws -> String {
    // A session remembers what it was asked, so each part has its own.
    let isWarm = warmed?.system == system
    let session = isWarm ? warmed!.session : LanguageModelSession(model: model, instructions: system)
    warmed = nil
    let start = Date()
    do {
      if TestInput.keyboardCleanupFails { throw CancellationError() }
      let reply = try await session.respond(
        to: part.user,
        options: GenerationOptions(temperature: CleanupPrompt.temperature, maximumResponseTokens: part.maxTokens)
      ).content
      log?.notice(
        "cleaned \(part.raw.count) characters to \(reply.count) in \(-start.timeIntervalSinceNow, format: .fixed(precision: 2)) s, warmed: \(isWarm)")
      return reply
    } catch {
      log?.notice("not cleaned after \(-start.timeIntervalSinceNow, format: .fixed(precision: 2)) s: \(String(describing: type(of: error)), privacy: .public)")
      throw error
    }
  }
}
#endif

extension KeyboardCleaner {
  /// With Apple's model, where there is one.
  static func onPhone(settings: AppSettings) -> KeyboardCleaner {
    var model: KeyboardCleanupModel?
    #if canImport(FoundationModels)
    if #available(iOS 26.0, *) { model = AppleCleanupModel() }
    #endif
    return KeyboardCleaner(
      model: model, words: { settings.wordList }, customPrompt: { settings.customCleanupPrompt })
  }
}
