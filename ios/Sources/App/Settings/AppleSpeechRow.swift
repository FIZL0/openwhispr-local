import Speech
import SwiftUI

/// Apple's speech files for the dictation language: whether they are on the iPhone, and their download. Nothing is
/// downloaded before `download()`, which only a tap calls.
@available(iOS 26.0, *)
@MainActor
final class AppleSpeechFiles: ObservableObject {
  /// Outlives the page, so that a download goes on when the person leaves it.
  static let shared = AppleSpeechFiles()

  enum State: Equatable {
    case absent, installed
    /// How far it is, 0 to 1.
    case downloading(Double)
    case failed(String)
  }

  /// The language the files are for; nil when Apple does not hear the dictation language, or not on this iPhone.
  @Published private(set) var locale: Locale?
  /// The dictation language that was looked up last: what is here says nothing about another one.
  private(set) var language: String?
  @Published private var isInstalled = false
  // By language: the person may pick another one during a download.
  @Published private var downloads: [String: Double] = [:]
  @Published private var problems: [String: String] = [:]

  var state: State {
    let id = locale?.identifier(.bcp47) ?? ""
    if let part = downloads[id] { return .downloading(part) }
    if isInstalled { return .installed }
    return problems[id].map(State.failed) ?? .absent
  }

  /// Looks up what is there for the dictation language now. The keyboard changes that language too.
  func refresh() async {
    if showsTestState() { return }
    let language = AppSettings.shared.language
    // What the keyboard would use, which may be another region's.
    let installed = await KeyboardAppleSpeech.locale(for: language)
    var found = installed
    if found == nil { found = await KeyboardAppleSpeech.supportedLocale(for: language) }
    guard language == AppSettings.shared.language else { return }
    self.language = language
    locale = found
    isInstalled = installed != nil
  }

  func download() {
    guard let locale else { return }
    let id = locale.identifier(.bcp47)
    guard downloads[id] == nil else { return }
    downloads[id] = 0
    problems[id] = nil
    Task {
      do { try await install(locale, id: id) } catch { problems[id] = error.localizedDescription }
      await refresh()
      downloads[id] = nil
    }
  }

  private func install(_ locale: Locale, id: String) async throws {
    // iOS lets an app hold a few languages only: one from before makes room.
    let held = await AssetInventory.reservedLocales
    if held.count >= AssetInventory.maximumReservedLocales, !held.contains(where: { $0.identifier(.bcp47) == id }),
      let old = held.first(where: { downloads[$0.identifier(.bcp47)] == nil }) {
      await AssetInventory.release(reservedLocale: old)
    }
    // As the keyboard makes it (KeyboardAppleSpeech.transcript).
    let transcriber = SpeechTranscriber(
      locale: locale, transcriptionOptions: [], reportingOptions: [], attributeOptions: [.transcriptionConfidence])
    // nil when there is nothing left to install.
    guard let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) else { return }
    let watch = Task {
      while !Task.isCancelled {
        downloads[id] = min(1, max(0, request.progress.fractionCompleted))
        try? await Task.sleep(nanoseconds: 300_000_000)
      }
    }
    defer { watch.cancel() }
    try await request.downloadAndInstall()
  }

  /// `-testAppleSpeech NAME` (test builds only): one state of the row, for pictures. The Simulator may have no
  /// SpeechTranscriber. `absent`, `downloading`, `installed` or `failed`.
  private func showsTestState() -> Bool {
    let args = ProcessInfo.processInfo.arguments
    guard TestInput.isTestBuild, let i = args.firstIndex(of: "-testAppleSpeech"), i + 1 < args.count else { return false }
    let german = Locale(identifier: "de-DE"), id = german.identifier(.bcp47)
    language = AppSettings.shared.language
    locale = german
    isInstalled = args[i + 1] == "installed"
    downloads = args[i + 1] == "downloading" ? [id: 0.4] : [:]
    problems = args[i + 1] == "failed" ? [id: "The Internet connection appears to be offline."] : [:]
    return true
  }
}

/// The row for them in Models, with the line above it. Nothing at all for a language Apple does not hear.
@available(iOS 26.0, *)
struct AppleSpeechRow: View {
  @ObservedObject private var files = AppleSpeechFiles.shared
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  private static let title = "Apple's speech files"

  var body: some View {
    // Around the condition: an empty view would never run the task.
    VStack(alignment: .leading, spacing: 0) {
      if let locale = files.locale, files.language == AppSettings.shared.language {
        SettingsDivider()
        row(name(of: locale))
      }
    }
    .task(id: scenePhase) { await files.refresh() }
  }

  /// Without the region: the files for Italy bring Switzerland's Italian too.
  private func name(of locale: Locale) -> String {
    let language = AppSettings.shared.language
    if DictationLanguage.transcriptionCode(for: language) != nil, let chosen = DictationLanguage.find(language) { return chosen.label }
    let code = locale.language.languageCode?.identifier ?? locale.identifier
    return Locale(identifier: "en").localizedString(forLanguageCode: code) ?? code
  }

  private func row(_ language: String) -> some View {
    // As ModelRow: the largest texts need the whole width.
    let layout = dynamicTypeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
    return VStack(alignment: .leading, spacing: 10) {
      layout {
        VStack(alignment: .leading, spacing: 2) {
          Text(Self.title).font(.body).foregroundStyle(AppColors.text)
          Group {
            Text("The keyboard uses them while Ribbon 1 gets ready")
            Text("\(language), \(status)").monospacedDigit().accessibilityIdentifier("status apple-speech")
          }
          .font(.footnote)
          .foregroundStyle(AppColors.textMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        control.fixedSize()
      }
      if case .downloading(let part) = files.state { ProgressView(value: part).tint(AppColors.text) }
      if case .failed(let message) = files.state {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          Image(systemName: "exclamationmark.circle.fill").foregroundStyle(AppColors.recording).accessibilityHidden(true)
          Text(message).foregroundStyle(AppColors.text)
        }
        .font(.footnote)
      }
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
  }

  private var status: String {
    switch files.state {
    case .absent, .failed: return "not downloaded"
    case .downloading(let part): return "\(Int(part * 100))%"
    case .installed: return "on this iPhone"
    }
  }

  @ViewBuilder
  private var control: some View {
    switch files.state {
    case .absent, .failed:
      Button("Download") { files.download() }
        .buttonStyle(CardSmallButtonStyle(isInRow: true))
        .accessibilityLabel("Download \(Self.title)")
    case .downloading:
      ProgressView()
    case .installed:
      Image(systemName: "checkmark.circle.fill").font(.title3).foregroundStyle(AppColors.text).accessibilityHidden(true)
    }
  }
}
