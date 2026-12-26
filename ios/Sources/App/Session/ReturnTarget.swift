import Foundation

// Copied, with changes, from OpenWhispr (https://github.com/OpenWhispr/openwhispr), openwhispr-mobile/modules/
// app-group-storage/ios/ReturnTargetResolver.swift, commit 41454d8. MIT License, Copyright (c) 2026 Gizmo Labs Inc.
// (see NOTICE).

/// An app the person can be sent back to after the dictation keyboard opened this one.
struct HostApp: Equatable {
  /// Opens the app where the person left it.
  let returnUrl: String
  let name: String
}

enum HostAppCatalog {
  static let entries: [String: HostApp] = [
    "com.whatsapp.WhatsApp": HostApp(returnUrl: "whatsapp://send", name: "WhatsApp"),
    "net.whatsapp.WhatsApp": HostApp(returnUrl: "whatsapp://send", name: "WhatsApp"),
    "net.whatsapp.WhatsAppSMB": HostApp(returnUrl: "whatsapp-business://", name: "WhatsApp Business"),
    "com.burbn.instagram": HostApp(returnUrl: "instagram://", name: "Instagram"),
    "com.atebits.Tweetie2": HostApp(returnUrl: "twitter://", name: "X"),
    "com.facebook.Facebook": HostApp(returnUrl: "fb://", name: "Facebook"),
    "com.facebook.Messenger": HostApp(returnUrl: "fb-messenger://", name: "Messenger"),
    "com.tinyspeck.chatlyio": HostApp(returnUrl: "slack://", name: "Slack"),
    "com.skype.skype": HostApp(returnUrl: "skype://", name: "Skype"),
    "ph.telegra.Telegraph": HostApp(returnUrl: "tg://", name: "Telegram"),
    "org.whispersystems.signal": HostApp(returnUrl: "sgnl://", name: "Signal"),
    "com.viber": HostApp(returnUrl: "viber://", name: "Viber"),
    "jp.naver.line": HostApp(returnUrl: "line://", name: "LINE"),
    "com.google.Gmail": HostApp(returnUrl: "googlegmail://", name: "Gmail"),
    "com.google.Docs": HostApp(returnUrl: "googledocs://", name: "Google Docs"),
    "com.microsoft.Office.Outlook": HostApp(returnUrl: "ms-outlook://", name: "Outlook"),
    "com.microsoft.skype.teams": HostApp(returnUrl: "msteams://", name: "Teams"),
    "com.apple.mobilemail": HostApp(returnUrl: "message://", name: "Mail"),
    "com.apple.MobileSMS": HostApp(returnUrl: "sms://", name: "Messages"),
    "com.apple.mobilenotes": HostApp(returnUrl: "mobilenotes://", name: "Notes"),
    "com.microsoft.teams": HostApp(returnUrl: "msteams://", name: "Teams"),
    "notion.id": HostApp(returnUrl: "notion://", name: "Notion"),
    "com.discord.Discord": HostApp(returnUrl: "discord://", name: "Discord"),
    "com.linkedin.LinkedIn": HostApp(returnUrl: "linkedin://", name: "LinkedIn"),
    "com.reddit.Reddit": HostApp(returnUrl: "reddit://", name: "Reddit"),
    "com.hammerandchisel.discord": HostApp(returnUrl: "discord://", name: "Discord"),
    "us.zoom.videomeetings": HostApp(returnUrl: "zoomus://", name: "Zoom"),
    "com.openai.chat": HostApp(returnUrl: "chatgpt://", name: "ChatGPT"),
    "com.google.chrome.ios": HostApp(returnUrl: "googlechrome://", name: "Chrome"),
    "com.apple.mobilesafari": HostApp(returnUrl: "x-web-search://", name: "Safari"),
    "com.zhiliaoapp.musically": HostApp(returnUrl: "snssdk1128://", name: "TikTok"),
    "com.snapchat.snapchat": HostApp(returnUrl: "snapchat://", name: "Snapchat"),
    "com.toyopagroup.picaboo": HostApp(returnUrl: "snapchat://", name: "Snapchat"),
  ]

  private static let normalizedEntries = Dictionary(
    entries.map { ($0.key.lowercased(), $0.value) }, uniquingKeysWith: { first, _ in first })

  static func lookup(_ bundle: String?) -> HostApp? {
    guard let bundle = bundle?.trimmingCharacters(in: .whitespacesAndNewlines), !bundle.isEmpty else { return nil }
    return entries[bundle] ?? normalizedEntries[bundle.lowercased()]
  }

  /// This app and its extensions are never a place to go back to.
  static func isContainingApp(_ bundle: String, appBundle: String) -> Bool {
    let host = bundle.lowercased(), app = appBundle.lowercased()
    guard !app.isEmpty else { return false }
    return host == app || host.hasPrefix(app + ".")
  }
}
