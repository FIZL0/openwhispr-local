import Foundation

/// The App Group the app and the keyboard share. The build declares `group.com.ryha.openwhisprlocal`, but
/// AltStore/SideStore re-sign with the user's Apple ID and may rename the group (they add the team ID) and list the
/// new name in Info.plist's `ALTAppGroups`. So the group is found at run time: the first candidate iOS gives a
/// container for.
enum AppGroup {
  static let declared = "group.com.ryha.openwhisprlocal"

  static var candidates: [String] {
    var ids = (Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String]) ?? []
    ids.append(declared)
    if var bid = Bundle.main.bundleIdentifier {
      if bid.hasSuffix(".keyboard") { bid.removeLast(".keyboard".count) }
      ids.append("group." + bid)
    }
    var seen = Set<String>()
    return ids.filter { seen.insert($0).inserted }
  }

  /// The group's id and container, or nil when the signature carries no App Group this build knows.
  static let resolved: (id: String, url: URL)? = {
    for id in candidates {
      if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) {
        return (id, url)
      }
    }
    return nil
  }()

  static var defaults: UserDefaults? { resolved.flatMap { UserDefaults(suiteName: $0.id) } }

  /// Spike: the keyboard stamps this each time it opens, so the app can show the group works for both.
  static let keyboardSeenKey = "spike.keyboardSeenAt"
}
