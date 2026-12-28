import UIKit

// Copied, with changes, from Dictus (https://github.com/getdictus/dictus-ios), DictusKeyboard/HostAppResolver.swift,
// commit caae337. MIT License, Copyright (c) 2026 PIVI Solutions (see NOTICE).

/// Finds out which app the keyboard is in, so that the app can send the person back there (`ReturnToHost`).
///
/// UIKit's keyboard arbiter names an app with its process ID, but it can still name the app before. The controller knows
/// the right process ID, but no name. So a name counts only when its process ID is the controller's: a late arbiter then
/// means no answer, never the wrong app.
///
/// This is private API (`HostArbiter.c` turns it on). Every name is looked up at run time and checked: when one is
/// missing there is no answer, and the person gets the swipe screen.
final class HostFinder {
  /// What the arbiter said, now or to an earlier keyboard.
  private let memory = HostMemory(defaults: AppGroup.defaults ?? .standard, startedAt: HostFinder.startOfPhone)

  /// The keyboard may be in another app now.
  func keyboardAppears() {
    // iOS drops a keyboard that leaves the screen from the arbiter's list, and puts it back too late.
    let start = NSSelectorFromString("startConnection")
    if let client, read("connection", of: client) == nil, client.responds(to: start) { _ = client.perform(start) }
    look()
  }

  /// Notes what the arbiter says now. Its news comes some tenths of a second after the keyboard.
  func look() {
    guard let client, let state = read("currentClientState", of: client) as? NSObject,
          let bundle = read("sourceBundleIdentifier", of: state) as? String, !bundle.isEmpty,
          let process = read("processIdentifier", of: state) as? NSNumber, process.intValue > 0
    else { return }
    memory.note(bundle, process: process.intValue)
  }

  /// The bundle ID of the app this keyboard is in.
  func host(of controller: UIInputViewController) -> String? {
    look()
    guard let process = read("_hostProcessIdentifier", of: controller) as? NSNumber else { return nil }
    return memory.bundle(of: process.intValue)
  }

  private static var startOfPhone: Date? {
    var time = timeval(), size = MemoryLayout<timeval>.size
    guard sysctlbyname("kern.boottime", &time, &size, nil, 0) == 0, time.tv_sec > 0 else { return nil }
    return Date(timeIntervalSince1970: TimeInterval(time.tv_sec))
  }

  private var client: NSObject? {
    let shared = NSSelectorFromString("automaticSharedArbiterClient")
    guard let type = NSClassFromString("_UIKeyboardArbiterClient") as? NSObject.Type, type.responds(to: shared)
    else { return nil }
    return type.perform(shared)?.takeUnretainedValue() as? NSObject
  }

  /// Asking for a value that is not there would end the keyboard.
  private func read(_ name: String, of object: NSObject) -> Any? {
    object.responds(to: NSSelectorFromString(name)) ? object.value(forKey: name) : nil
  }
}
