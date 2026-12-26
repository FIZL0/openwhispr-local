import Foundation

/// The App Group the app and the keyboard share. The build declares `group.com.ryha.openwhisprlocal`, but whoever signs
/// the app decides which groups it gets: AltStore/SideStore may rename it (they add the team ID) and list the new name
/// in Info.plist's `ALTAppGroups`; iFizBox gives the groups its profile has, under other names. So the group is found
/// at run time: the first candidate iOS gives a container for, in the same order in the app and the keyboard.
///
/// The profile's groups come before our own name on purpose. In an app iFizBox signed, asking for a group the profile
/// lacks gives a folder of the app's own (its "group fix"), which the keyboard does not get: the two would not share.
///
/// Other apps signed with the same profile can have the same group. So keep files in `folder`, never beside it, and
/// start every key in `defaults` with `keyPrefix`.
enum AppGroup {
  static let declared = "group.com.ryha.openwhisprlocal"

  static var candidates: [String] {
    var ids = (Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String]) ?? []
    ids += granted
    ids.append(declared)
    if var bid = Bundle.main.bundleIdentifier {
      if bid.hasSuffix(".keyboard") { bid.removeLast(".keyboard".count) }
      ids.append("group." + bid)
    }
    var seen = Set<String>()
    return ids.filter { seen.insert($0).inserted }
  }

  /// The App Groups in the profile this app (or keyboard) was signed with; [] without one, as in the simulator.
  /// Ours first, under its own name or a renamed one, then from the last: iFizBox itself uses a profile's first group.
  static let granted: [String] = {
    // Some signers (zsign) put the profile only in the app, not in the keyboard inside it (App.app/PlugIns/X.appex).
    let bundle = Bundle.main.bundleURL
    let places = [bundle, bundle.deletingLastPathComponent().deletingLastPathComponent()]
    guard let data = places.lazy.compactMap({ try? Data(contentsOf: $0.appendingPathComponent("embedded.mobileprovision")) }).first,
          // A signed message around a plain XML plist.
          let start = data.range(of: Data("<?xml".utf8)),
          let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
          let plist = try? PropertyListSerialization.propertyList(from: data[start.lowerBound..<end.upperBound], format: nil),
          let entitlements = (plist as? [String: Any])?["Entitlements"] as? [String: Any],
          let groups = entitlements["com.apple.security.application-groups"] as? [String] else { return [] }
    let ours = groups.filter { $0.hasPrefix(declared) }.sorted()
    return ours + groups.filter { !$0.hasPrefix(declared) }.sorted().reversed()
  }()

  /// The group's id and container, or nil when the signature carries no App Group this build knows.
  static let resolved: (id: String, url: URL)? = {
    for id in candidates {
      if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) {
        return (id, url)
      }
    }
    return nil
  }()

  /// Our own folder in the group: everything the app and the keyboard keep there goes in it.
  static var folder: URL? { resolved?.url.appendingPathComponent("OpenWhisprLocal", isDirectory: true) }

  static let keyPrefix = "owl."

  static var defaults: UserDefaults? { resolved.flatMap { UserDefaults(suiteName: $0.id) } }

  /// Spike: the keyboard stamps this each time it opens, so the app can show the group works for both.
  static let keyboardSeenKey = keyPrefix + "spike.keyboardSeenAt"
}
