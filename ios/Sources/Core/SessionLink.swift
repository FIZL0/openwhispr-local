import Foundation

/// The link the keyboard opens when no session is live (`SessionHeartbeat.route` says `.openApp`). iOS lets only the
/// app itself, in front, turn the microphone on, so the first dictation of a session has to go through it.
///
/// The keyboard sends its `StartDictation` first, then opens the link. Any app or web page can open a link too: the
/// link alone only opens the session, and only a fresh start message from the keyboard starts a recording.
enum SessionLink {
  static let url = URL(string: "openwhisprlocal://dictate")!

  enum Purpose { case dictate, cleanUp }

  static func matches(_ url: URL) -> Bool {
    url.scheme?.lowercased() == Self.url.scheme && url.host?.lowercased() == Self.url.host
  }

  /// The link that also says which app (a bundle ID) the keyboard is in, for the way back.
  static func url(from app: String?, for purpose: Purpose = .dictate) -> URL {
    var items = app.map { [URLQueryItem(name: "from", value: $0)] } ?? []
    if purpose == .cleanUp { items.append(URLQueryItem(name: "for", value: "cleanup")) }
    return items.isEmpty ? url : url.appending(queryItems: items)
  }

  /// `.cleanUp`: the keyboard has the words already, so the microphone stays off.
  static func purpose(of url: URL) -> Purpose { item("for", in: url) == "cleanup" ? .cleanUp : .dictate }

  static func app(in url: URL) -> String? { item("from", in: url) }

  private static func item(_ name: String, in url: URL) -> String? {
    URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == name }?.value
  }
}
