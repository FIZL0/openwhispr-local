// The header, its status pill and the cards of links follow Hex (https://github.com/anomalyco/hex),
// ios/HEXMobile/ContentView.swift (commit 609addc), with changes: our name, glyph, states and links.
// MIT License, Copyright (c) 2026 Christopher Langton. The full notice is in NOTICE.
import SwiftUI
import UIKit

/// The app's first screen: what is still missing, whether the microphone is on, the way to the other screens, and how
/// to dictate.
struct HomeView: View {
  @ViewState private var keyboard = KeyboardSetup.current
  @ViewState private var isMicrophoneAllowed = Setup.isMicrophoneAllowed

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          if TestPage.isShown {
            TestPage()  // in their place, so that the rows below stay on the screen for the tests to tap
          } else {
            HomeTop(keyboard: keyboard, isMicrophoneAllowed: isMicrophoneAllowed, refresh: refresh)
          }
          HomeLinks()
          if !TestPage.isShown { HowToDictate() }
        }
        .frame(maxWidth: HexLayout.compactColumn)
        .padding(.horizontal, HexTheme.pageMargin)
        .padding(.top, 14)
        .padding(.bottom, 28)
        .frame(maxWidth: .infinity)
      }
      .scrollBounceBehavior(.basedOnSize)
      .background(AppColors.page.ignoresSafeArea())
      .navigationTitle("OpenWhispr Local")  // for the back button
      .toolbar(.hidden, for: .navigationBar)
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

/// The part that changes: the header with its status, what is missing, and what the microphone is doing.
private struct HomeTop: View {
  @ObservedObject private var downloads = ModelDownloads.shared
  @ObservedObject private var form = SettingsForm.shared
  @ObservedObject private var session = DictationSession.shared
  @ObservedObject private var recorder = MeetingRecorder.shared
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let keyboard: KeyboardSetup
  let isMicrophoneAllowed: Bool
  let refresh: () -> Void

  var body: some View {
    let state = HomeFixture.state ?? now
    VStack(alignment: .leading, spacing: 16) {
      HomeHeader(status: state.status)
      if !state.prompts.isEmpty || state.canContinueSetup {
        HomePrompts(state: state, refresh: refresh).transition(.opacity)
      }
      HomeSession(state: state)
    }
    .animation(HexMotion.settleAnimation(reduceMotion: reduceMotion), value: state.prompts)
    .animation(HexMotion.settleAnimation(reduceMotion: reduceMotion), value: state.title)
  }

  private var now: HomeState {
    // Don't ask for a model that may be there.
    let isKnown = downloads.states[ModelItem.ribbon.id] != nil
    let cleanup = CleanupModel.allCases.map { ModelItem($0) }
    let prompts = HomePrompt.missing(
      keyboardAdded: keyboard != .notAdded, keyboardOpened: keyboard == .working, microphoneAllowed: isMicrophoneAllowed,
      hasSpeech: !isKnown || downloads.isInstalled(.ribbon) || form.settings.remoteTranscription != nil,
      isPolished: form.settings.mode == .polished,
      hasCleanup: !isKnown || form.settings.remoteCleanup != nil || cleanup.contains { downloads.isInstalled($0) })
    return HomeState(
      prompts: prompts, canContinueSetup: !Setup.shared.isDone, isKnown: isKnown,
      progress: progress(of: prompts.contains(.downloadSpeech) ? [.ribbon] : cleanup),
      phase: session.phase, failure: session.failure?.message,
      recorded: recorder.current == nil ? nil : .init(seconds: recorder.elapsed, isPaused: recorder.isPaused))
  }

  /// How far the first of these that was started is.
  private func progress(of items: [ModelItem]) -> HomeState.Progress? {
    for item in items {
      let size = ModelDownloads.size(item.bytes)
      func part(_ bytes: Int64) -> Double { min(1, Double(bytes) / Double(max(1, item.bytes))) }
      switch downloads.state(item) {
      case .downloading(let bytes): return .init(text: "Downloading: \(ModelDownloads.size(bytes)) of \(size)", fraction: part(bytes))
      case .paused(_, let message?): return .init(text: message)
      case .paused(let bytes, nil): return .init(text: "Paused at \(ModelDownloads.size(bytes)) of \(size)", fraction: part(bytes))
      case .finishing: return .init(text: "Checking the download…")
      case .absent, .installed: continue
      }
    }
    return nil
  }
}

private struct HomeHeader: View {
  @ScaledMetric(relativeTo: .title3) private var glyphSize: CGFloat = 22
  @ScaledMetric(relativeTo: .subheadline) private var dotSize: CGFloat = 6.5
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  let status: HomeState.Status?

  var body: some View {
    // Large text has no room for both on one line.
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 9) {
        name.fixedSize()
        Spacer(minLength: 8)
        pill.fixedSize()
      }
      // Rather a shorter word than a header that jumps to two lines, on an iPhone SE.
      if status == .microphoneOn {
        HStack(spacing: 9) {
          name.fixedSize()
          Spacer(minLength: 8)
          live("Mic on", AppColors.microphone).fixedSize().accessibilityElement().accessibilityLabel("Microphone on")
        }
      }
      VStack(alignment: .leading, spacing: 10) {
        name
        pill
      }
    }
    .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
  }

  private var name: some View {
    HStack(spacing: 9) {
      // The largest texts need the width, or the name is broken in two.
      if !dynamicTypeSize.isAccessibilitySize { AppGlyph(size: glyphSize, color: AppColors.text) }
      Text("OpenWhispr Local").font(.title3.weight(.semibold)).tracking(-0.2).foregroundStyle(AppColors.text)
        .accessibilityAddTraits(.isHeader)
    }
  }

  @ViewBuilder
  private var pill: some View {
    switch status {
    case .notSetUp: plain("Not set up", "circle.dotted")
    case .ready: plain("Ready", "checkmark.circle.fill")
    case .microphoneOn: live("Microphone on", AppColors.microphone)
    case .listening: live("Listening", AppColors.recording)
    case .writing: live("Writing", AppColors.microphone)
    case .meeting(let seconds): live(meetingClock(seconds), AppColors.recording).accessibilityLabel("Meeting, \(meetingClock(seconds))")
    case .meetingPaused: live("Paused", AppColors.microphone)
    case nil: EmptyView()
    }
  }

  private func plain(_ text: String, _ icon: String) -> some View {
    HStack(spacing: 6) {
      Image(systemName: icon).accessibilityHidden(true)
      Text(text)
    }
    .font(.subheadline.weight(.medium))
    .foregroundStyle(AppColors.textMuted)
  }

  private func live(_ text: String, _ dot: Color) -> some View {
    HStack(spacing: 6) {
      HexStatusDot(color: dot, size: dotSize)
      Text(text).font(.subheadline.weight(.medium)).monospacedDigit().foregroundStyle(AppColors.text)
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 4)
    .frame(minHeight: 28)
    .background(AppColors.pill, in: Capsule())
  }
}

/// A row for each thing that is missing, which opens the screen where it is done.
private struct HomePrompts: View {
  let state: HomeState
  let refresh: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      SettingsSectionHeader(title: "Finish setting up")
      SettingsCard {
        // The setup goes through all of the rows, so it is the one filled button.
        if state.canContinueSetup {
          VStack(alignment: .leading, spacing: 12) {
            SettingsRowLabel(title: "Set up step by step", detail: "Up to your first dictation.")
            Button("Continue setup") { Setup.shared.open() }
              .buttonStyle(CardPrimaryButtonStyle())
              .accessibilityIdentifier("continueSetup")
          }
          .padding(16)
        }
        ForEach(state.prompts, id: \.self) { prompt in
          if state.canContinueSetup || prompt != state.prompts.first { SettingsIconDivider() }
          row(prompt).buttonStyle(.plain)
        }
      }
    }
  }

  @ViewBuilder
  private func row(_ prompt: HomePrompt) -> some View {
    switch prompt {
    case .addKeyboard:
      NavigationLink { KeyboardSetupView() } label: {
        HomeRow(title: "Add the keyboard", icon: "keyboard", note: "You dictate with it in any app.")
      }.accessibilityIdentifier("promptKeyboard")
    case .openKeyboard:
      NavigationLink { KeyboardSetupView() } label: {
        HomeRow(title: "Finish the keyboard", icon: "keyboard", note: "Allow Full Access, then open it once.")
      }.accessibilityIdentifier("promptKeyboard")
    case .allowMicrophone:
      Button { Task { await Setup.allowMicrophone(); refresh() } } label: {
        HomeRow(title: "Allow the microphone", icon: "mic", note: "Without it the app can't hear you.")
      }.accessibilityIdentifier("promptMicrophone")
    case .downloadSpeech:
      model("Download Ribbon 1", "Turns speech into text on this iPhone. \(ModelDownloads.size(ModelItem.ribbon.bytes)).")
    case .downloadCleanup:
      model("Download a cleanup model", "Polished needs one. Until then you get the words as they were heard.")
    }
  }

  private func model(_ title: String, _ note: String) -> some View {
    NavigationLink { ModelsView() } label: {
      HomeRow(title: title, icon: "arrow.down.circle", note: state.progress?.text ?? note, fraction: state.progress?.fraction)
    }.accessibilityIdentifier("promptModel")
  }
}

/// What the microphone is doing.
private struct HomeSession: View {
  let state: HomeState

  var body: some View {
    SettingsCard {
      HomeRow(
        title: state.title, icon: state.isProblem ? "exclamationmark.circle.fill" : state.isMicrophoneOn ? "mic.fill" : "mic",
        note: state.note, isProblem: state.isProblem, opensSomething: false)
    }
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("homeSession")
  }
}

/// An icon, a title and a note below it, with a download's bar when there is one.
private struct HomeRow: View {
  @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 24
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  let title: String
  let icon: String
  let note: String
  var fraction: Double?
  var isProblem = false
  var opensSomething = true

  var body: some View {
    HStack(spacing: 12) {
      if !dynamicTypeSize.isAccessibilitySize {
        Image(systemName: icon).font(.body).foregroundStyle(isProblem ? AppColors.recording : AppColors.textMuted)
          .frame(width: iconWidth).accessibilityHidden(true)
      }
      VStack(alignment: .leading, spacing: 6) {
        SettingsRowLabel(title: title, detail: note).monospacedDigit()
        if let fraction { ProgressView(value: fraction).tint(AppColors.text).accessibilityHidden(true) }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      if opensSomething {
        Image(systemName: "chevron.right").font(.subheadline.weight(.medium)).foregroundStyle(AppColors.textMuted)
          .accessibilityHidden(true)
      }
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
    .contentShape(Rectangle())
  }
}

private struct HomeLinks: View {
  var body: some View {
    Group {
      SettingsCard {
        NavigationLink { MeetingsView() } label: { SettingsLinkLabel(title: "Meetings", icon: "person.2") }
          .accessibilityIdentifier("openMeetings")
        SettingsIconDivider()
        RecentRow()
      }
      SettingsCard {
        SettingsRow()
        SettingsIconDivider()
        NavigationLink { DebugView() } label: { SettingsLinkLabel(title: "Debug", icon: "ladybug") }
          .accessibilityIdentifier("openDebug")
      }
    }
    .buttonStyle(.plain)
  }
}

private struct HowToDictate: View {
  @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 24

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      SettingsSectionHeader(title: "How to dictate")
      SettingsCard {
        VStack(alignment: .leading, spacing: 12) {
          step(1, "Tap a text field in any app.")
          step(2, "Hold the globe key and pick OpenWhispr Local.")
          step(3, "Tap Dictate, speak, then tap Done.")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
      }
    }
  }

  private func step(_ number: Int, _ text: String) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 12) {
      Image(systemName: "\(number).circle").foregroundStyle(AppColors.textMuted).frame(width: iconWidth)
      Text(text).foregroundStyle(AppColors.text)
    }
    .font(.body)
    .accessibilityElement(children: .combine)
  }
}
