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
        let list = RecentDictations.shared.list()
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
        let list = KeptRecordings.shared.list()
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
      LabeledContent { if count > 0 { Text("\(count)") } } label: {
        Label("Recent", systemImage: "clock.arrow.circlepath")
      }
    }
    .accessibilityIdentifier("openRecent")
    .followsRecent($entries)
    .followsRecordings($recordings)
  }

  private var count: Int { entries.count + recordings.count }
}

/// The dictations whose text was never confirmed as inserted, each to copy or delete.
struct RecentView: View {
  @ViewState private var entries = RecentDictations.shared.list()
  @ViewState private var recordings = KeptRecordings.shared.list()
  @ViewState private var copied: UUID?
  @ViewState private var deleteFailed = false

  var body: some View {
    List {
      if !recordings.isEmpty {
        KeptRecordingsSection(recordings: recordings) {
          recordings = KeptRecordings.shared.list()
          entries = RecentDictations.shared.list()
        }
      }
      if !entries.isEmpty {
        Section {
          ForEach(entries, id: \.dictation) { entry in
            RecentEntryView(
              entry: entry, isCopied: copied == entry.dictation, copy: { copy(entry) }, delete: { delete(entry) })
          }
        } footer: {
          Text("The keyboard did not confirm that it inserted these. They stay on this iPhone until you delete them.")
        }
      }
    }
    .overlay {
      if entries.isEmpty, recordings.isEmpty {
        ContentUnavailableView(
          "No recent dictations", systemImage: "checkmark.circle",
          description: Text("When the keyboard can't insert a dictation, its text is kept here."))
      }
    }
    .navigationTitle("Recent")
    .navigationBarTitleDisplayMode(.inline)
    .followsRecent($entries)
    .followsRecordings($recordings)
    .alert("Could not delete the dictation. Try again.", isPresented: $deleteFailed) {}
  }

  private func copy(_ entry: PendingResult) {
    UIPasteboard.general.string = entry.recentText
    copied = entry.dictation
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
    VStack(alignment: .leading, spacing: 8) {
      Text(entry.savedAt.formatted(date: .abbreviated, time: .shortened)).font(.footnote).foregroundStyle(.secondary)
      Text(entry.recentText).fixedSize(horizontal: false, vertical: true)
      if let raw = entry.recentRaw {
        VStack(alignment: .leading, spacing: 2) {
          Text("As it was heard").font(.caption).foregroundStyle(.secondary)
          Text(raw).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
      }
      HStack {
        Button(action: copy) { Label(isCopied ? "Copied" : "Copy", systemImage: isCopied ? "checkmark" : "doc.on.doc") }
          .accessibilityIdentifier("copyRecent")
        Spacer()
        Button(role: .destructive) { asking = true } label: { Label("Delete", systemImage: "trash") }
          .accessibilityIdentifier("deleteRecent")
          // On the button: iOS points the question at the view it is attached to.
          .confirmationDialog("Delete this dictation?", isPresented: $asking, titleVisibility: .visible) {
            Button("Delete", role: .destructive, action: delete)
          } message: {
            Text("Its text can't be brought back.")
          }
      }
      .font(.subheadline)
      // Without it a tap anywhere in the row presses both.
      .buttonStyle(.borderless)
      .padding(.top, 4)
    }
    .padding(.vertical, 4)
  }
}
