import Foundation

/// `-testTrip NAME`, in a test build only: what covers the app while the dictation keyboard has it open, for pictures.
/// The simulator can't start a dictation from another app.
@MainActor
enum TripFixture {
  static let screen: ReturnToHost.Screen? = {
    guard TestInput.isTestBuild, let name = UserDefaults.standard.string(forKey: "testTrip") else { return nil }
    return screens[name]
  }()

  /// `-testTripMoment SECONDS`: the go-back picture stands still at this time in its loop.
  static let moment: TimeInterval? = {
    guard TestInput.isTestBuild, let moment = UserDefaults.standard.string(forKey: "testTripMoment") else { return nil }
    return TimeInterval(moment)
  }()

  private static let screens: [String: ReturnToHost.Screen] = [
    "starting": .starting,
    "cleaning": .cleaning,
    "text-ready": .textReady(HostAppCatalog.lookup("com.apple.MobileSMS")),
    "returning": .returning(HostAppCatalog.lookup("com.apple.MobileSMS")),
    "swipe-back": .swipeBack(nil),
    "swipe-back-host": .swipeBack(HostAppCatalog.lookup("com.apple.MobileSMS")),
    "failed": .failed("Download the speech model in OpenWhispr Local first."),
  ]
}
