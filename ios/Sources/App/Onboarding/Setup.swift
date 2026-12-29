import AVFoundation
import Combine
import Network
import UIKit

/// The first-run setup: whether it is on the screen, and at which step. What is done comes from the iPhone itself; only
/// that the person finished it or left it is kept.
@MainActor
final class Setup: ObservableObject {
  static let shared = Setup()

  enum Screen: Equatable {
    /// Just after launch: iOS has not said yet what is downloaded.
    case looking
    case step(SetupStep)
    case home
  }

  @Published private(set) var screen: Screen
  /// Why the Download button did nothing.
  @Published private(set) var noSpace: String?

  private static let doneKey = AppGroup.keyPrefix + "setup.done"
  private static let leftKey = AppGroup.keyPrefix + "setup.left"
  private let defaults = AppGroup.defaults ?? .standard
  private let downloads = ModelDownloads.shared
  /// Tapped, though iOS may not have said yet that it downloads.
  private var hasTappedDownload = false
  private var watching: AnyCancellable?

  /// Whether a dictation has landed in the try-it field, now or on an earlier run.
  var isDone: Bool { SetupFixture.current?.tryIt == .landed || defaults.bool(forKey: Self.doneKey) }

  private init() {
    if let fixture = SetupFixture.current {
      screen = .step(fixture.step)
      return
    }
    if TestPage.isShown || HomeFixture.state != nil || defaults.bool(forKey: Self.doneKey) || defaults.bool(forKey: Self.leftKey) {
      screen = .home
      return
    }
    screen = .looking
    watching = downloads.$states.first { $0.count == ModelItem.all.count }.map { _ in }
      .merge(with: Just(()).delay(for: .seconds(3), scheduler: DispatchQueue.main))  // rather than an empty screen for ever
      .first().receive(on: DispatchQueue.main)
      .sink { [weak self] in MainActor.assumeIsolated { self?.begin() } }
  }

  private func begin() {
    guard screen == .looking else { return }
    advance()
  }

  // MARK: - Going on

  /// To the first step that is not done, or to the home screen after the last one.
  func advance() {
    show(SetupStep.next(facts(hasDictated: false)))
  }

  /// From Settings or the home screen. With all else done it opens at the try-it field.
  func open() {
    defaults.removeObject(forKey: Self.leftKey)
    hasTappedDownload = false
    advance()
  }

  /// "Set up later": the home screen then shows what is missing.
  func leave() {
    defaults.set(true, forKey: Self.leftKey)
    screen = .home
  }

  /// A dictation has landed: from here on the setup does not open by itself any more.
  func dictated() {
    objectWillChange.send()
    defaults.set(true, forKey: Self.doneKey)
  }

  func finish() { show(SetupStep.next(facts(hasDictated: true))) }

  private func show(_ step: SetupStep?) {
    noSpace = nil
    screen = step.map(Screen.step) ?? .home
  }

  private func facts(hasDictated: Bool) -> SetupStep.Facts {
    .init(
      hasAskedForModels: hasTappedDownload || download.isBegun, isMicrophoneAllowed: Self.isMicrophoneAllowed,
      isKeyboardAdded: KeyboardSetup.current != .notAdded, hasDictated: hasDictated)
  }

  // MARK: - The models

  var download: SetupDownload {
    if let fixture = SetupFixture.current { return fixture.download }
    let settings = AppSettings.shared
    let items = SetupDownload.items(
      hasSpeechServer: settings.remoteTranscription != nil, hasCleanupServer: settings.remoteCleanup != nil,
      memoryBytes: ProcessInfo.processInfo.physicalMemory, state: { self.state(of: $0).0 })
    return SetupDownload(parts: items.map {
      let (state, here) = state(of: $0)
      return .init(item: $0, state: state, here: here)
    })
  }

  private func state(of item: ModelItem) -> (SetupDownload.State, Int64) {
    switch downloads.state(item) {
    case .absent: return (.absent, 0)
    case .downloading(let here): return (.running, here)
    case .paused(let here, let message): return (.stopped(message), here)
    case .finishing: return (.checking, item.bytes)
    case .installed: return (.installed, item.bytes)
    }
  }

  /// The welcome's button.
  func startDownload() {
    guard startMissing() else { return }
    hasTappedDownload = true
    advance()
  }

  /// Starts every model that is not on its way. False when there is no room for all of them together: each download
  /// looks only at its own.
  @discardableResult
  func startMissing() -> Bool {
    let download = download
    let needed = download.neededSpace, free = Self.freeSpace
    guard free >= needed else {
      noSpace = "Not enough free space: it needs \(ModelDownloads.size(needed)), and this iPhone has \(ModelDownloads.size(free))."
      return false
    }
    noSpace = nil
    for part in download.stopped { downloads.start(part.item) }
    return true
  }

  private static var freeSpace: Int64 {
    // `-testFreeSpace BYTES`, in a test build only: a test can't fill the iPhone.
    if TestInput.isTestBuild, UserDefaults.standard.object(forKey: "testFreeSpace") != nil {
      return Int64(UserDefaults.standard.integer(forKey: "testFreeSpace"))
    }
    return (try? ModelFiles.folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
      .volumeAvailableCapacityForImportantUsage ?? .max
  }

  /// Whether all the person says stays here, as neither transcription nor cleanup has a server.
  static var staysOnThisIPhone: Bool {
    AppSettings.shared.remoteTranscription == nil && AppSettings.shared.remoteCleanup == nil
  }

  // MARK: - The microphone

  static var isMicrophoneAllowed: Bool { AVAudioApplication.shared.recordPermission == .granted }
  static var isMicrophoneDenied: Bool { SetupFixture.current?.isMicrophoneDenied ?? (AVAudioApplication.shared.recordPermission == .denied) }

  /// Asks once; iOS never asks a second time, so after a no it opens Settings.
  static func allowMicrophone() async {
    if isMicrophoneDenied { KeyboardSetup.openSettings() } else { _ = await AVAudioApplication.requestRecordPermission() }
  }
}

/// Whether the iPhone has a network. It only listens to iOS and sends nothing.
final class Connection: ObservableObject {
  static let shared = Connection()

  @Published private(set) var isOffline = false
  private let monitor = NWPathMonitor()

  private init() {
    monitor.pathUpdateHandler = { [weak self] path in self?.isOffline = path.status != .satisfied }
    monitor.start(queue: .main)
  }
}
