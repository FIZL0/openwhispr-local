import SwiftUI
import UIKit

extension RecentDictations {
  static let shared = RecentDictations(
    results: .shared, channel: IPCChannel(defaults: AppGroup.defaults ?? .standard, notifier: DarwinNotifier()))
}

private extension View {
  /// Keeps `entries` up to date while the view is on screen: the keyboard changes the list too, and a dictation
  /// joins it just by getting old enough.
  func followsRecent(_ entries: Binding<[PendingResult]>) -> some View {
    task {
      while !Task.isCancelled {
        let list = RecentFixture.entries ?? RecentDictations.shared.list()
        if list != entries.wrappedValue { entries.wrappedValue = list }
        try? await Task.sleep(nanoseconds: 2_000_000_000)
      }
    }
  }
}

private extension View {
  /// The same for the recordings that gave no text.
  func followsRecordings(_ recordings: Binding<[KeptRecording]>) -> some View {
    task {
      while !Task.isCancelled {
        let list = RecentFixture.recordings ?? KeptRecordings.shared.list()
        if list != recordings.wrappedValue { recordings.wrappedValue = list }
        try? await Task.sleep(nanoseconds: 2_000_000_000)
      }
    }
  }
}

/// The row that opens Recent, with how many there are.
struct RecentRow: View {
  @ViewState private var entries: [PendingResult] = []
  @ViewState private var recordings: [KeptRecording] = []

  var body: some View {
    NavigationLink { RecentView() } label: {
      SettingsLinkLabel(title: "Recent", icon: "clock.arrow.circlepath", value: count > 0 ? "\(count)" : nil)
    }
    .accessibilityIdentifier("openRecent")
    .followsRecent($entries)
    .followsRecordings($recordings)
  }

  private var count: Int { entries.count + recordings.count }
}

/// The dictations whose text was never confirmed as inserted, each to copy or delete.
struct RecentView: View {
  @ViewState private var entries = RecentFixture.entries ?? RecentDictations.shared.list()
  @ViewState private var recordings = RecentFixture.recordings ?? KeptRecordings.shared.list()
  @ViewState private var copied: UUID?
  @ViewState private var deleteFailed = false

  var body: some View {
    SettingsPageScaffold(title: "Recent") {
      if !recordings.isEmpty {
        KeptRecordingsSection(recordings: recordings) {
          recordings = KeptRecordings.shared.list()
          entries = RecentDictations.shared.list()
        }
      }
      if !entries.isEmpty {
        // On its own the list needs no name.
        if !recordings.isEmpty { SettingsSectionHeader(title: "Dictations") }
        ForEach(entries, id: \.dictation) { entry in
          RecentEntryView(
            entry: entry, isCopied: copied == entry.dictation, copy: { copy(entry) }, delete: { delete(entry) })
        }
        CardNote("The keyboard did not confirm that it inserted these. They stay on this iPhone until you delete them.")
      }
      if entries.isEmpty, recordings.isEmpty {
        EmptyCard(
          icon: "checkmark.circle", title: "No recent dictations",
          note: "When the keyboard can't insert a dictation, its text is kept here.")
      }
    }
    .followsRecent($entries)
    .followsRecordings($recordings)
    .alert("Could not delete the dictation. Try again.", isPresented: $deleteFailed) {}
  }

  private func copy(_ entry: PendingResult) {
    UIPasteboard.general.string = entry.recentText
    copied = entry.dictation
    UIAccessibility.post(notification: .announcement, argument: "Copied")
  }

  private func delete(_ entry: PendingResult) {
    do { try RecentDictations.shared.delete(entry.dictation) } catch { deleteFailed = true }
    withAnimation { entries = RecentDictations.shared.list() }
  }
}

private struct RecentEntryView: View {
  let entry: PendingResult
  let isCopied: Bool
  let copy: () -> Void
  let delete: () -> Void
  @ViewState private var asking = false

  var body: some View {
    RecentCard(date: entry.savedAt) {
      Text(entry.recentText).font(.body).foregroundStyle(AppColors.text).fixedSize(horizontal: false, vertical: true)
      if let raw = entry.recentRaw {
        VStack(alignment: .leading, spacing: 2) {
          Text("As it was heard").font(.footnote.weight(.medium))
          Text(raw).font(.footnote).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(AppColors.textMuted)
      }
    } buttons: {
      Button(action: copy) { Label(isCopied ? "Copied" : "Copy", systemImage: isCopied ? "checkmark" : "doc.on.doc") }
        .accessibilityLabel("\(isCopied ? "Copied" : "Copy"), \(entry.savedAt.recentName)")
        .accessibilityInputLabels(["Copy"])
        .accessibilityIdentifier("copyRecent")
        .frame(maxWidth: .infinity, alignment: .leading)
      Button(role: .destructive) { asking = true } label: { Label("Delete", systemImage: "trash") }
        .accessibilityLabel("Delete, \(entry.savedAt.recentName)")
        .accessibilityInputLabels(["Delete"])
        .accessibilityIdentifier("deleteRecent")
        // On the button: iOS points the question at the view it is attached to.
        .confirmationDialog("Delete this dictation?", isPresented: $asking, titleVisibility: .visible) {
          Button("Delete", role: .destructive, action: delete)
        } message: {
          Text("Its text can't be brought back.")
        }
    }
  }
}

extension Date {
  /// When a dictation or recording was: on its card, and for VoiceOver on its buttons, which are else all the same.
  var recentName: String { formatted(date: .abbreviated, time: .shortened) }
}

/// One dictation or recording: when it was, what there is of it, and its two buttons.
struct RecentCard<Content: View, Buttons: View>: View {
  let date: Date
  @ViewBuilder let content: Content
  @ViewBuilder let buttons: Buttons
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    SettingsCard {
      VStack(alignment: .leading, spacing: 10) {
        Text(date.recentName).font(.footnote).foregroundStyle(AppColors.textMuted)
        content
        // The largest texts have no room for both on one line.
        let layout = dynamicTypeSize.isAccessibilitySize
          ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14)) : AnyLayout(HStackLayout(spacing: 8))
        layout { buttons }.buttonStyle(CardSmallButtonStyle()).padding(.top, 2)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(16)
    }
  }
}
