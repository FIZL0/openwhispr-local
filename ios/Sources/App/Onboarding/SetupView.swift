import SwiftUI
import UIKit

/// The app's first screen: the setup until it is done or left, then the home screen. It is no sheet, so that the swipe
/// screen can cover it.
struct FirstView: View {
  @ObservedObject private var setup = Setup.shared

  var body: some View {
    switch setup.screen {
    case .looking: ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
    case .step(let step): SetupView(step: step)
    case .home: HomeView()
    }
  }
}

private struct SetupView: View {
  @ObservedObject private var setup = Setup.shared
  let step: SetupStep

  var body: some View {
    VStack(spacing: 0) {
      HStack {
        dots
        Spacer()
        Button(setup.isDone ? "Close" : "Set up later") { setup.leave() }.accessibilityIdentifier("setupLater")
      }
      .padding(.horizontal, 24)
      .padding(.vertical, 12)
      switch step {
      case .welcome: WelcomeStep()
      case .microphone: MicrophoneStep()
      case .keyboard: KeyboardStep()
      case .tryIt: TryItStep()
      }
    }
    .background(Color(uiColor: .systemBackground))
    .onChange(of: step) { UIAccessibility.post(notification: .screenChanged, argument: nil) }
  }

  private var dots: some View {
    let steps = SetupStep.allCases, now = steps.firstIndex(of: step) ?? 0
    return HStack(spacing: 6) {
      ForEach(steps.indices, id: \.self) { i in
        Capsule().fill(i <= now ? Color.accentColor : Color(uiColor: .systemFill)).frame(width: i == now ? 20 : 8, height: 8)
      }
    }
    .accessibilityElement()
    .accessibilityLabel("Step \(now + 1) of \(steps.count)")
  }
}

/// How each step looks: what it is about, which scrolls when the text is large, above its one large button.
struct SetupPage<Content: View>: View {
  let icon: String
  let title: String
  let text: String
  var button: String?
  var action: () -> Void = {}
  /// A smaller button below the large one.
  var other: String?
  var otherAction: () -> Void = {}
  var showsDownload = true
  @ViewBuilder let content: Content

  var body: some View {
    ScrollView {
      VStack(spacing: 16) {
        Image(systemName: icon).font(.system(size: 52)).foregroundStyle(Color.accentColor).frame(height: 72)
          .accessibilityHidden(true)
        Text(title).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
        Text(text).foregroundStyle(.secondary)
        content
      }
      .multilineTextAlignment(.center)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, 24)
      .padding(.top, 24)
      .padding(.bottom, 16)
    }
    .scrollBounceBehavior(.basedOnSize)
    .safeAreaInset(edge: .bottom) {
      VStack(spacing: 12) {
        if showsDownload { SetupDownloadBar() }
        if let button {
          Button(action: action) { Text(button).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6) }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .accessibilityIdentifier("setupNext")
        }
        if let other { Button(other, action: otherAction).accessibilityIdentifier("setupOther") }
      }
      .padding(.horizontal, 24)
      .padding(.vertical, 12)
      .background(Color(uiColor: .systemBackground))
    }
  }
}

/// How far the models are, below every step after the welcome until they are here.
struct SetupDownloadBar: View {
  @ObservedObject private var setup = Setup.shared
  @ObservedObject private var downloads = ModelDownloads.shared
  @ObservedObject private var readiness = RibbonReadiness.shared
  @ObservedObject private var connection = Connection.shared

  var body: some View {
    let download = setup.download
    if !download.isInstalled {
      VStack(alignment: .leading, spacing: 6) {
        ProgressView(value: min(1, Double(download.here) / Double(max(1, download.total))))
        HStack(alignment: .firstTextBaseline) {
          Text(line(download)).monospacedDigit().foregroundStyle(problem(download) == nil ? Color.secondary : Color.red)
            .accessibilityIdentifier("setupDownload")
          Spacer()
          if !download.stopped.isEmpty {
            Button("Try again") { setup.startMissing() }.fontWeight(.semibold).accessibilityIdentifier("setupTryAgain")
          }
        }
      }
      .font(.footnote)
    } else if readiness.isGettingReady {
      HStack(spacing: 8) {
        ProgressView()
        Text("Getting ready…").foregroundStyle(.secondary)
      }
      .font(.footnote)
    }
  }

  private func problem(_ download: SetupDownload) -> String? { setup.noSpace ?? download.problem }

  private func line(_ download: SetupDownload) -> String {
    let amount = "\(ModelDownloads.size(download.here)) of \(ModelDownloads.size(download.total))"
    if let problem = problem(download) { return problem }
    if !download.stopped.isEmpty { return "Download stopped at \(amount)" }
    if download.isChecking { return "Checking the download…" }
    return connection.isOffline ? "No internet connection. The download goes on when there is one." : "Downloading: \(amount)"
  }
}

private struct WelcomeStep: View {
  @ObservedObject private var setup = Setup.shared
  @ObservedObject private var downloads = ModelDownloads.shared
  @ObservedObject private var connection = Connection.shared

  var body: some View {
    let download = setup.download
    SetupPage(
      icon: "waveform", title: "Speak instead of typing",
      text: "OpenWhispr Local is a keyboard that writes down what you say, in any app, and cleans it up for you.",
      button: "Download \(ModelDownloads.size(download.total - download.here))", action: setup.startDownload, showsDownload: false
    ) {
      VStack(alignment: .leading, spacing: 14) {
        ForEach(download.parts, id: \.item.id) { part in
          row(part.item == .ribbon ? "text.bubble" : "wand.and.stars", part.item.title,
            part.item == .ribbon ? "Turns your speech into text" : "Fixes punctuation, slips and filler words")
        }
        row("lock.iphone", "On this iPhone", "Both run here, with no account. They come from Hugging Face.")
      }
      .padding(.top, 8)
      if let problem = setup.noSpace {
        Text(problem + " Free some space, then try again.").foregroundStyle(.red).accessibilityIdentifier("setupProblem")
      } else if connection.isOffline {
        Text("This iPhone has no internet connection. The download starts when there is one.").foregroundStyle(.red)
          .accessibilityIdentifier("setupProblem")
      }
      Text("Unofficial: not affiliated with OpenWhispr or Gizmo Labs.").font(.footnote).foregroundStyle(.secondary)
        .padding(.top, 8)
    }
  }

  private func row(_ icon: String, _ title: String, _ note: String) -> some View {
    HStack(spacing: 14) {
      Image(systemName: icon).font(.title2).foregroundStyle(Color.accentColor).frame(width: 36).accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        Text(title).font(.headline)
        Text(note).font(.subheadline).foregroundStyle(.secondary)
      }
      Spacer(minLength: 0)
    }
    .multilineTextAlignment(.leading)
    .accessibilityElement(children: .combine)
  }
}

private struct MicrophoneStep: View {
  @ViewState private var isDenied = Setup.isMicrophoneDenied

  var body: some View {
    SetupPage(
      icon: isDenied ? "mic.slash" : "mic", title: isDenied ? "The microphone is off" : "Allow the microphone",
      text: isDenied
        ? "OpenWhispr Local can't hear you without it. Open Settings and turn on Microphone, then come back here."
        : "It turns on when you dictate, and off again by itself after a while. What you say stays on this iPhone.",
      button: isDenied ? "Open Settings" : "Allow Microphone",
      action: { Task { await Setup.allowMicrophone(); look() } }
    ) {}
    .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in look() }
  }

  private func look() {
    isDenied = Setup.isMicrophoneDenied
    if Setup.isMicrophoneAllowed { Setup.shared.advance() }
  }
}

private struct KeyboardStep: View {
  @ViewState private var keyboard = KeyboardSetup.current

  var body: some View {
    let isAdded = keyboard != .notAdded
    SetupPage(
      icon: isAdded ? "checkmark.circle.fill" : "keyboard", title: isAdded ? "The keyboard is on" : "Add the keyboard",
      text: isAdded
        ? "Is Allow Full Access on too? Without it the keyboard can't reach the app."
        : "Open Settings, tap Keyboards, and turn on both switches.",
      button: isAdded ? "Continue" : "Open Settings",
      action: isAdded ? Setup.shared.advance : KeyboardSetup.openSettings,
      other: isAdded ? "Open Settings" : nil, otherAction: KeyboardSetup.openSettings
    ) {
      KeyboardPicture(isKeyboardOn: isAdded, hasFullAccess: keyboard == .working)
      Text("Full Access lets the keyboard start the dictation and get the text back. It keeps nothing you type and sends nothing anywhere.")
        .font(.footnote).foregroundStyle(.secondary)
    }
    .task {
      // iOS does not tell the app when the keyboard was added.
      while !Task.isCancelled {
        let now = KeyboardSetup.current
        if (now == .notAdded) != (keyboard == .notAdded), now != .notAdded {
          UIAccessibility.post(notification: .announcement, argument: "The keyboard is on")
        }
        keyboard = now
        try? await Task.sleep(for: .seconds(1))
      }
    }
  }
}

/// What to turn on in the app's page in Settings, drawn the way Settings looks. A tick takes the place of a switch once
/// the app knows that it is on.
struct KeyboardPicture: View {
  let isKeyboardOn: Bool
  let hasFullAccess: Bool

  var body: some View {
    VStack(spacing: 10) {
      card {
        line(1, "Keyboards") { Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(.tertiary) }
      }
      Image(systemName: "arrow.down").font(.footnote.bold()).foregroundStyle(.secondary)
      card {
        line(2, "OpenWhispr Local") { mark(isKeyboardOn) }
        Divider().padding(.leading, 48)
        line(3, "Allow Full Access") { mark(hasFullAccess) }
      }
    }
    .padding(14)
    .background(Color(uiColor: .systemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
    .accessibilityElement()
    .accessibilityLabel("In Settings: tap Keyboards, turn on OpenWhispr Local, then turn on Allow Full Access.")
  }

  private func card(@ViewBuilder _ lines: () -> some View) -> some View {
    VStack(spacing: 0, content: lines)
      .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
  }

  private func line(_ number: Int, _ title: String, @ViewBuilder _ end: () -> some View) -> some View {
    HStack(spacing: 12) {
      Image(systemName: "\(number).circle.fill").font(.title3).foregroundStyle(Color.accentColor)
      Text(title)
      Spacer()
      end()
    }
    .padding(.horizontal, 14)
    .frame(minHeight: 46)
  }

  @ViewBuilder
  private func mark(_ isOn: Bool) -> some View {
    if isOn {
      Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(.green)
    } else {
      Capsule().fill(.green).frame(width: 46, height: 28)
        .overlay(alignment: .trailing) { Circle().fill(.white).padding(2) }
    }
  }
}
