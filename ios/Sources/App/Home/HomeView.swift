import SwiftUI
import UIKit

/// The app's first screen: what is still missing, whether the microphone is on and how to dictate, and the way to the
/// other screens.
struct HomeView: View {
  @ViewState private var keyboard = KeyboardSetup.current
  @ViewState private var isMicrophoneAllowed = Setup.isMicrophoneAllowed

  var body: some View {
    NavigationStack {
      List {
        if TestPage.isShown {
          TestPage()  // in their place, so that the rows below stay on the screen for the tests to tap
        } else {
          HomePrompts(keyboard: keyboard, isMicrophoneAllowed: isMicrophoneAllowed, refresh: refresh)
          HomeSession()
        }
        Section {
          SettingsRow()
          NavigationLink { MeetingsView() } label: { Label("Meetings", systemImage: "person.2") }
            .accessibilityIdentifier("openMeetings")
          RecentRow()
          NavigationLink { DebugView() } label: { Label("Debug", systemImage: "ladybug") }
            .accessibilityIdentifier("openDebug")
        }
      }
      .navigationTitle("OpenWhispr Local")
      .onAppear(perform: refresh)
      .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in refresh() }
    }
  }

  /// Neither iOS nor the keyboard tells the app what changed there.
  private func refresh() {
    keyboard = .current
    isMicrophoneAllowed = Setup.isMicrophoneAllowed
    SettingsForm.shared.refresh()
  }
}

/// A row for each thing that is missing, which opens the screen where it is done. Nothing when all is set up.
private struct HomePrompts: View {
  @ObservedObject private var downloads = ModelDownloads.shared
  @ObservedObject private var form = SettingsForm.shared
  let keyboard: KeyboardSetup
  let isMicrophoneAllowed: Bool
  let refresh: () -> Void

  var body: some View {
    let prompts = missing
    if !prompts.isEmpty || !Setup.shared.isDone {
      Section("Finish setting up") {
        if !Setup.shared.isDone {
          Button { Setup.shared.open() } label: {
            label("Continue setup", "checklist", "Step by step, up to your first dictation.")
          }.accessibilityIdentifier("continueSetup")
        }
        ForEach(prompts, id: \.self) { row($0) }
      }
    }
  }

  private var missing: [HomePrompt] {
    // Just after launch nothing is known about the models yet. Don't ask for one that is there.
    let isKnown = downloads.states[ModelItem.ribbon.id] != nil
    return HomePrompt.missing(
      keyboardAdded: keyboard != .notAdded, keyboardOpened: keyboard == .working, microphoneAllowed: isMicrophoneAllowed,
      hasSpeech: !isKnown || downloads.isInstalled(.ribbon) || form.settings.remoteTranscription != nil,
      isPolished: form.settings.mode == .polished,
      hasCleanup: !isKnown || form.settings.remoteCleanup != nil
        || CleanupModel.allCases.contains { downloads.isInstalled(ModelItem($0)) })
  }

  @ViewBuilder
  private func row(_ prompt: HomePrompt) -> some View {
    switch prompt {
    case .addKeyboard:
      NavigationLink { KeyboardSetupView() } label: {
        label("Add the keyboard", "keyboard", "You dictate with it in any app.")
      }.accessibilityIdentifier("promptKeyboard")
    case .openKeyboard:
      NavigationLink { KeyboardSetupView() } label: {
        label("Finish the keyboard", "keyboard", "Allow Full Access, then open it once.")
      }.accessibilityIdentifier("promptKeyboard")
    case .allowMicrophone:
      Button { Task { await Setup.allowMicrophone(); refresh() } } label: {
        label("Allow the microphone", "mic", "Without it the app can't hear you.")
      }.accessibilityIdentifier("promptMicrophone")
    case .downloadSpeech:
      NavigationLink { ModelsView() } label: {
        label("Download Ribbon 1", "arrow.down.circle", progress(of: [.ribbon]) ?? "Turns speech into text on this iPhone. \(ModelDownloads.size(ModelItem.ribbon.bytes)).")
      }.accessibilityIdentifier("promptModel")
    case .downloadCleanup:
      NavigationLink { ModelsView() } label: {
        label(
          "Download a cleanup model", "arrow.down.circle",
          progress(of: CleanupModel.allCases.map { ModelItem($0) }) ?? "Polished needs one. Until then you get the words as they were heard.")
      }.accessibilityIdentifier("promptModel")
    }
  }

  private func label(_ title: String, _ icon: String, _ note: String) -> some View {
    Label {
      VStack(alignment: .leading, spacing: 2) {
        Text(title).font(.headline)
        Text(note).font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
      }
    } icon: {
      Image(systemName: icon)
    }
    .padding(.vertical, 4)
  }

  /// How far the first of these that was started is.
  private func progress(of items: [ModelItem]) -> String? {
    for item in items {
      switch downloads.state(item) {
      case .downloading(let bytes): return "Downloading: \(ModelDownloads.size(bytes)) of \(ModelDownloads.size(item.bytes))"
      case .paused(_, let message?): return message
      case .paused(let bytes, nil): return "Paused at \(ModelDownloads.size(bytes)) of \(ModelDownloads.size(item.bytes))"
      case .finishing: return "Checking the download…"
      case .absent, .installed: continue
      }
    }
    return nil
  }
}

/// Whether the microphone is on, and how to dictate.
private struct HomeSession: View {
  @ObservedObject private var session = DictationSession.shared
  @ObservedObject private var recorder = MeetingRecorder.shared

  /// A meeting has the microphone on without a session.
  private var isMeeting: Bool { session.phase == .off && recorder.current != nil }

  var body: some View {
    Section {
      Label {
        VStack(alignment: .leading, spacing: 2) {
          Text(title).font(.headline)
          Text(note).font(.subheadline).foregroundStyle(.secondary)
        }
      } icon: {
        Image(systemName: session.phase == .off && !isMeeting ? "mic.slash" : "mic.fill")
      }
      .padding(.vertical, 4)
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("homeSession")
      VStack(alignment: .leading, spacing: 10) {
        step(1, "Tap a text field in any app.")
        step(2, "Hold the globe key and pick OpenWhispr Local.")
        step(3, "Tap Dictate, speak, then tap Done.")
      }
      .padding(.vertical, 4)
    } header: {
      Text("Dictation")
    }
  }

  private func step(_ number: Int, _ text: String) -> some View {
    Label { Text(text) } icon: { Image(systemName: "\(number).circle.fill") }
  }

  private var title: String {
    if isMeeting { return recorder.isPaused ? "Meeting paused" : "Recording a meeting" }
    switch session.phase {
    case .off: return "The microphone is off"
    case .ready: return "Ready to dictate"
    case .recording: return "Listening"
    case .transcribing, .cleaning: return "Writing your text"
    }
  }

  private var note: String {
    if isMeeting { return "Open Meetings to see it or end it." }
    switch session.phase {
    case .off: return session.failure?.message ?? "Your first dictation opens this app to turn it on."
    case .ready: return "The microphone is on. It turns off by itself after a while without a dictation."
    case .recording: return "Tap Done on the keyboard when you have finished."
    case .transcribing, .cleaning: return "The keyboard inserts it when it is done."
    }
  }
}
