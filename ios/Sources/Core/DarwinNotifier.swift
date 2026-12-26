#if canImport(Darwin)
import Foundation

/// Darwin notifications: the ones that reach another process. Handlers run on the main queue.
final class DarwinNotifier: IPCNotifier {
  private var handlers: [String: [() -> Void]] = [:]

  func post(_ name: String) {
    CFNotificationCenterPostNotification(
      CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(name as CFString), nil, nil, true)
  }

  /// Call on the main thread.
  func observe(_ name: String, _ handler: @escaping () -> Void) {
    handlers[name, default: []].append(handler)
    guard handlers[name]?.count == 1 else { return }
    CFNotificationCenterAddObserver(
      CFNotificationCenterGetDarwinNotifyCenter(), Unmanaged.passUnretained(self).toOpaque(),
      { _, observer, name, _, _ in
        guard let observer, let name = name?.rawValue as String? else { return }
        // Taken here, on the notifying thread, so the notifier stays alive until the block has run.
        let notifier = Unmanaged<DarwinNotifier>.fromOpaque(observer).takeUnretainedValue()
        DispatchQueue.main.async { notifier.handlers[name]?.forEach { $0() } }
      }, name as CFString, nil, .deliverImmediately)
  }

  deinit {
    CFNotificationCenterRemoveEveryObserver(
      CFNotificationCenterGetDarwinNotifyCenter(), Unmanaged.passUnretained(self).toOpaque())
  }
}
#endif
