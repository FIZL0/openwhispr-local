import UIKit

// Copied, with changes, from OpenWhispr (https://github.com/OpenWhispr/openwhispr), openwhispr-mobile/modules/
// app-group-storage/ios/HostAppObserver.swift, commit 41454d8. MIT License, Copyright (c) 2026 Gizmo Labs Inc.
// (see NOTICE).

/// Learns which app the dictation keyboard was in when it opened this one.
///
/// The keyboard finds that out itself (`HostFinder`); this is for when it can't. UIKit in this app can get the bundle ID
/// of the keyboard's app in `_UIRemoteKeyboards.currentState`, about a second after the keyboard opened it. iOS clears
/// the value again soon, so it is watched from launch on. Upstream saw this on iOS 26.4; on the test iPhone (iOS 27) it
/// never named the app.
///
/// This is private API. Every step is checked: when one is missing nothing is ever found, and the person gets the
/// swipe screen.
final class HostAppObserver: NSObject {
  static let shared = HostAppObserver()

  private var remoteKeyboards: NSObject?
  private var last: (bundle: String, at: Date)?

  /// On the main thread, once UIKit is up.
  func start() {
    guard remoteKeyboards == nil else { return }
    let sharedSelector = NSSelectorFromString("sharedRemoteKeyboards")
    guard let type = NSClassFromString("_UIRemoteKeyboards") as? NSObject.Type, type.responds(to: sharedSelector),
          let shared = type.perform(sharedSelector)?.takeUnretainedValue() as? NSObject,
          shared.responds(to: NSSelectorFromString("currentState"))
    else {
      Task { @MainActor in AppLog.shared.add("return: iOS does not say which app the keyboard is in") }
      return
    }
    remoteKeyboards = shared
    shared.addObserver(self, forKeyPath: "currentState", options: [.new, .initial], context: nil)
  }

  /// The app the keyboard was last seen in, if that was after `date`. Main thread.
  func latest(since date: Date) -> String? {
    guard let last, last.at >= date else { return nil }
    return last.bundle
  }

  override func observeValue(
    forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey: Any]?,
    context: UnsafeMutableRawPointer?
  ) {
    // A cleared state is NSNull, which does not respond, so it reads as nil.
    let state = change?[.newKey] as? NSObject
    let source = NSSelectorFromString("sourceBundleIdentifier")
    guard let state, state.responds(to: source),
          let bundle = state.perform(source)?.takeUnretainedValue() as? String,
          !bundle.isEmpty, !HostAppCatalog.isContainingApp(bundle, appBundle: Bundle.main.bundleIdentifier ?? "")
    else { return }
    DispatchQueue.main.async { self.last = (bundle, Date()) }
  }
}
