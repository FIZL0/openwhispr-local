import UIKit

/// Sends the person back to the app they were dictating in, after the dictation keyboard opened this one to turn the
/// microphone on, or to have a text cleaned up. When it can't, `SwipeBackView` tells them how to go back themselves.
@MainActor
final class ReturnToHost: ObservableObject {
  static let shared = ReturnToHost()

  enum Screen: Equatable {
    /// The microphone is being turned on.
    case starting
    /// A text the keyboard heard itself is being cleaned up.
    case cleaning
    case returning(HostApp?)
    /// The person goes back themselves; the app gets a button when it is known.
    case swipeBack(HostApp?)
    /// The same, once a text is cleaned up.
    case textReady(HostApp?)
    /// Nothing is recording, so there is nothing to go back for yet.
    case failed(String)
  }

  /// How long before the link the keyboard's app may have been seen (upstream).
  private static let lookBack: TimeInterval = 5
  /// How long to wait for it after the microphone is on (upstream).
  private static let hostWait: TimeInterval = 2
  /// iOS may ask first, or never answer: from then on the person sees how to go back.
  private static let openWait: TimeInterval = 3

  /// nil when the keyboard did not open the app.
  @Published private(set) var screen: Screen?

  private var purpose = SessionLink.Purpose.dictate
  private var linkAt = Date.distantPast
  private var keyboardApp: String?
  private var activeSince: Date?
  private var trip: Task<Void, Never>?

  private init() {
    let center = NotificationCenter.default
    func on(_ name: Notification.Name, _ act: @escaping @MainActor () -> Void) {
      center.addObserver(forName: name, object: nil, queue: .main) { _ in MainActor.assumeIsolated(act) }
    }
    on(UIApplication.didFinishLaunchingNotification) { HostAppObserver.shared.start() }
    on(UIApplication.didBecomeActiveNotification) { [weak self] in self?.activeSince = Date() }
    on(UIApplication.willResignActiveNotification) { [weak self] in self?.activeSince = nil }
    on(UIApplication.didEnterBackgroundNotification) { [weak self] in self?.close() }
  }

  /// The keyboard's link opened the app. `app` is the bundle ID of the app the keyboard is in, when it could tell.
  func linkOpened(from app: String?, for purpose: SessionLink.Purpose, sessionIsOn: Bool) {
    // The keyboard was used in this app itself, which was on screen already.
    if let activeSince, Date().timeIntervalSince(activeSince) > 1 { return }
    close()
    linkAt = Date()
    keyboardApp = app
    self.purpose = purpose
    screen = purpose == .cleanUp ? .cleaning : .starting
    if sessionIsOn { self.sessionIsOn() }
  }

  /// The text is where the keyboard finds it when it is back.
  func textIsReady() {
    guard screen == .cleaning, trip == nil else { return }
    trip = Task { await goBack() }
  }

  func nothingToCleanUp() { if screen == .cleaning { close() } }

  /// The microphone is on, and stays on when the app leaves the screen.
  func sessionIsOn() {
    guard screen == .starting, trip == nil else { return }
    // A failure right behind this one, such as a missing speech model, still cancels it.
    trip = Task { await goBack() }
  }

  func sessionFailed(_ message: String) {
    guard screen != nil else { return }
    close()
    screen = .failed(message)
  }

  func close() {
    trip?.cancel()
    trip = nil
    screen = nil
  }

  /// The "Back to …" button.
  func open(_ host: HostApp) {
    trip?.cancel()
    trip = Task { await open(host) }
  }

  private func goBack() async {
    let isAutomatic = AppSettings.shared.returnsToHost
    guard !Task.isCancelled else { return }
    screen = isAutomatic ? .returning(nil) : wayBack(to: nil)
    let host = await findHost()
    guard !Task.isCancelled else { return }
    guard isAutomatic, let host else {
      screen = wayBack(to: host)
      return
    }
    // iOS can refuse to open another app while this one is still coming up.
    await wait(Self.openWait) { UIApplication.shared.applicationState == .active }
    guard !Task.isCancelled else { return }
    await open(host)
  }

  private func findHost() async -> HostApp? {
    if let keyboardApp {
      let host = HostAppCatalog.lookup(keyboardApp)
      if host == nil { AppLog.shared.add("return: no way back to \(keyboardApp)") }
      return host
    }
    // From iOS 26.4 on, UIKit may tell the app itself. On the test iPhone (iOS 27) it did not.
    let since = linkAt.addingTimeInterval(-Self.lookBack)
    var host: HostApp?
    await wait(Self.hostWait) {
      host = HostAppCatalog.lookup(HostAppObserver.shared.latest(since: since))
      return host != nil
    }
    if host == nil {
      AppLog.shared.add("return: no way back to \(HostAppObserver.shared.latest(since: since) ?? "an unknown app")")
    }
    return host
  }

  private func open(_ host: HostApp) async {
    guard let url = URL(string: host.returnUrl) else { return }
    screen = .returning(host)
    var didOpen: Bool?
    UIApplication.shared.open(url, options: [:]) { didOpen = $0 }
    await wait(Self.openWait) { didOpen != nil }
    AppLog.shared.add("return: \(host.name) " + (didOpen.map { $0 ? "opened" : "refused" } ?? "not answered"))
    guard !Task.isCancelled, didOpen != true else { return }
    screen = wayBack(to: host)
  }

  private func wayBack(to host: HostApp?) -> Screen { purpose == .cleanUp ? .textReady(host) : .swipeBack(host) }

  private func wait(_ seconds: TimeInterval, until isDone: () -> Bool) async {
    let end = Date().addingTimeInterval(seconds)
    while !isDone(), !Task.isCancelled, Date() < end { try? await Task.sleep(nanoseconds: 50_000_000) }
  }
}
