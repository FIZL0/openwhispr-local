import Combine
import UIKit

/// Gets Ribbon 1 ready before anybody dictates: it is loaded once when its download is checked, or at the next opening
/// of the app when that did not get done, and let go again.
@MainActor
final class RibbonReadiness: ObservableObject {
  static let shared = RibbonReadiness()

  /// Whether Ribbon 1 is here and loads fast.
  @Published private(set) var isReady = false
  /// Its first load is running.
  @Published private(set) var isGettingReady = false

  private var isInstalled = false
  private var watching: Set<AnyCancellable> = []

  /// Called at launch.
  func start() {
    guard watching.isEmpty else { return }
    // Fires before the views see the change, so "downloaded" does not flash up ahead of "Getting ready…".
    ModelDownloads.shared.$states.map { $0[ModelItem.ribbon.id] == .installed }.removeDuplicates()
      .sink { [weak self] installed in
        MainActor.assumeIsolated {
          self?.isInstalled = installed
          self?.look()
        }
      }.store(in: &watching)
    NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
      .sink { [weak self] _ in MainActor.assumeIsolated { self?.look() } }.store(in: &watching)
  }

  /// Looks whether Ribbon 1 is ready, and gets it ready when it is not.
  private func look() {
    guard !isGettingReady else { return }
    isReady = isInstalled && RibbonTranscriber.firstLoad.isDone
    guard isInstalled, !isReady else { return }
    isGettingReady = true
    let release = stayAwake("get Ribbon 1 ready")
    Task {
      let start = Date()
      do {
        try await RibbonTranscriber.shared.getReady()
        AppLog.shared.add(String(format: "Ribbon 1 is ready, after %.2f s, ", -start.timeIntervalSinceNow) + memory())
      } catch { AppLog.shared.add("Ribbon 1 not made ready: \(error)") }  // the next opening tries again
      isGettingReady = false
      isReady = isInstalled && RibbonTranscriber.firstLoad.isDone
      release()
    }
  }

  /// A dictation has loaded Ribbon 1, which makes it ready as well.
  func didLoad() {
    if !isGettingReady { isReady = isInstalled && RibbonTranscriber.firstLoad.isDone }
  }
}
