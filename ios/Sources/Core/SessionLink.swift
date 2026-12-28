import Foundation

/// The link the keyboard opens when no session is live (`SessionHeartbeat.route` says `.openApp`). iOS lets only the
/// app itself, in front, turn the microphone on, so the first dictation of a session has to go through it.
///
/// The keyboard sends its `StartDictation` first, then opens the link. Any app or web page can open a link too: the
/// link alone only opens the session, and only a fresh start message from the keyboard starts a recording.
enum SessionLink {
  static let url = URL(string: "openwhisprlocal://dictate")!

  static func matches(_ url: URL) -> Bool {
    url.scheme?.lowercased() == Self.url.scheme && url.host?.lowercased() == Self.url.host
  }

  /// The link that also says which app (a bundle ID) the keyboard is in, for the way back.
  static func url(from app: String?) -> URL {
    app.map { url.appending(queryItems: [URLQueryItem(name: "from", value: $0)]) } ?? url
  }

  static func app(in url: URL) -> String? {
    URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "from" }?.value
  }
}
