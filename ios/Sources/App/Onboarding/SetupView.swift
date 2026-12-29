// The pages follow Hex (https://github.com/anomalyco/hex), ios/HEXMobile/Onboarding.swift (commit c9dc162), rewritten for our
// own steps. MIT License, Copyright (c) 2026 Christopher Langton. The full notice is in NOTICE.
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
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.horizontalSizeClass) private var sizeClass
  let step: SetupStep

  var body: some View {
    VStack(spacing: 0) {
      SetupTopBar(
        showsDownload: step == .microphone || step == .keyboard, leaveTitle: setup.isDone ? "Close" : "Set up later",
        leave: setup.leave)
      ZStack {
        switch step {
        case .welcome: WelcomeStep().transition(transition)
        case .microphone: MicrophoneStep().transition(transition)
        case .keyboard: KeyboardStep().transition(transition)
        case .tryIt: TryItStep().transition(transition)
        }
      }
      .frame(maxHeight: .infinity)
    }
    .animation(HexMotion.settleAnimation(reduceMotion: reduceMotion), value: step)
    .frame(maxWidth: HexLayout.column(for: sizeClass))
    .padding(.horizontal, HexTheme.pageMargin)
    .frame(maxWidth: .infinity)
    .background(AppColors.page.ignoresSafeArea())
    .onChange(of: step) { UIAccessibility.post(notification: .screenChanged, argument: nil) }
  }

  private var transition: AnyTransition { SetupMotion.page(reduceMotion: reduceMotion) }
}

/// How each step looks: a title and what it is about in the middle, which scrolls when the text is large, above its one
/// large button.
struct SetupPage<Content: View>: View {
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  var showsGlyph = false
  let title: String
  var isDone = false
  let text: String
  var button: String?
  var action: () -> Void = {}
  /// A quiet button below the large one.
  var other: String?
  var otherAction: () -> Void = {}
  var showsProblem = true
  @ViewBuilder let content: Content

  var body: some View {
    VStack(spacing: 0) {
      GeometryReader { space in
        ScrollView {
          VStack(spacing: 24) {
            VStack(spacing: 10) {
              if showsGlyph, !dynamicTypeSize.isAccessibilitySize { AppGlyph(size: 56, color: AppColors.text).padding(.bottom, 10) }
              SetupTitle(title: title, isDone: isDone)
              Text(text).font(.body).foregroundStyle(AppColors.textMuted)
            }
            .setupStagger(0)
            content
            // The largest texts leave no room for it below, beside the buttons.
            if showsProblem, dynamicTypeSize.isAccessibilitySize { SetupDownloadProblem() }
          }
          .multilineTextAlignment(.center)
          .padding(.vertical, 16)
          .frame(maxWidth: .infinity, minHeight: space.size.height)
        }
        .scrollBounceBehavior(.basedOnSize)
      }
      VStack(spacing: 10) {
        if showsProblem, !dynamicTypeSize.isAccessibilitySize { SetupDownloadProblem() }
        if let button { Button(button, action: action).buttonStyle(CardPrimaryButtonStyle()).accessibilityIdentifier("setupNext") }
        if let other { SetupQuietButton(title: other, action: otherAction).accessibilityIdentifier("setupOther") }
      }
      .padding(.top, 8)
      .padding(.bottom, 12)
      .setupStagger(4)
    }
  }
}

private struct WelcomeStep: View {
  @ObservedObject private var setup = Setup.shared
  @ObservedObject private var downloads = ModelDownloads.shared
  @ObservedObject private var connection = Connection.shared

  var body: some View {
    let download = setup.download
    SetupPage(
      showsGlyph: true, title: "Speak instead of typing",
      text: "OpenWhispr Local is a keyboard that writes down what you say, in any app, and cleans it up for you.",
      button: "Download \(ModelDownloads.size(download.total - download.here))", action: setup.startDownload, showsProblem: false
    ) {
      SettingsCard {
        ForEach(download.parts, id: \.item.id) { part in
          if part != download.parts.first { SettingsIconDivider() }
          model(part)
        }
      }
      .setupStagger(1)
      VStack(spacing: 10) {
        if let problem = setup.noSpace {
          self.problem(problem + " Free some space, then try again.")
        } else if connection.isOffline, SetupFixture.current == nil {
          self.problem("This iPhone has no internet connection. The download starts when there is one.")
        }
        SetupPrivacyLine(text: "They come from Hugging Face and run on this iPhone, with no account.")
        Text("Unofficial: not affiliated with OpenWhispr or Gizmo Labs.").font(.footnote).foregroundStyle(AppColors.textMuted)
      }
      .setupStagger(2)
    }
  }

  private func model(_ part: SetupDownload.Part) -> some View {
    let isSpeech = part.item == .ribbon
    return SetupNeedRow(
      icon: isSpeech ? "text.bubble" : "wand.and.stars", title: part.item.title,
      detail: isSpeech ? "Turns your speech into text" : "Fixes punctuation, slips and filler words"
    ) {
      if part.state == .installed {
        SetupMark(isDone: true)
      } else {
        Text(ModelDownloads.size(part.item.bytes)).font(.subheadline).monospacedDigit().foregroundStyle(AppColors.textMuted)
      }
    }
  }

  private func problem(_ text: String) -> some View {
    SetupNote(icon: "exclamationmark.circle.fill", isProblem: true, text: Text(text), identifier: "setupProblem")
  }
}

private struct MicrophoneStep: View {
  @ViewState private var isDenied = Setup.isMicrophoneDenied
  @ViewState private var isAllowed = false

  var body: some View {
    SetupPage(
      title: isDenied ? "The microphone is off" : "Allow the microphone",
      text: isDenied
        ? "OpenWhispr Local can't hear you without it. Open Settings and turn on Microphone, then come back here."
        : "It turns on when you dictate, and off again by itself after a while.",
      button: isDenied ? "Open Settings" : "Continue",
      action: { Task { await Setup.allowMicrophone(); look() } }
    ) {
      SettingsCard {
        SetupNeedRow(icon: isDenied ? "mic.slash" : "mic", title: "Microphone", detail: "For dictation and meetings") {
          SetupMark(isDone: isAllowed)
        }
        SettingsIconDivider()
        let isAdded = KeyboardSetup.current != .notAdded
        SetupNeedRow(icon: "keyboard", title: "Keyboard", detail: isAdded ? "It is on" : "With Full Access, in the next step") {
          SetupMark(isDone: isAdded)
        }
      }
      .setupStagger(1)
      SetupPrivacyLine(
        text: Setup.staysOnThisIPhone ? "What you say stays on this iPhone." : "What you say goes only to the server you set up."
      )
      .setupStagger(2)
    }
    .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in look() }
    .task(id: isAllowed) {
      guard isAllowed else { return }
      try? await Task.sleep(for: .seconds(0.6))  // long enough to see the tick
      if !Task.isCancelled { Setup.shared.advance() }
    }
  }

  private func look() {
    isDenied = Setup.isMicrophoneDenied
    isAllowed = Setup.isMicrophoneAllowed
  }
}

private struct KeyboardStep: View {
  @ViewState private var keyboard = SetupFixture.current?.keyboard ?? .current
  @ViewState private var showsOtherWay = false

  var body: some View {
    let isAdded = keyboard != .notAdded
    SetupPage(
      title: isAdded ? "The keyboard is on" : "Add the keyboard", isDone: isAdded,
      text: isAdded
        ? "Is Allow Full Access on too? Without it the keyboard can't reach the app."
        : "Open Settings, tap Keyboards, and turn on both switches.",
      button: isAdded ? "Continue" : "Open Settings",
      action: isAdded ? Setup.shared.advance : KeyboardSetup.openSettings,
      other: isAdded ? "Open Settings" : nil, otherAction: KeyboardSetup.openSettings
    ) {
      VStack(spacing: 14) {
        KeyboardPicture(isKeyboardOn: isAdded, hasFullAccess: keyboard == .working)
        if !isAdded { otherWay }
      }
      .setupStagger(1)
      Text("Full Access lets the keyboard start the dictation and get the text back. It keeps nothing you type and sends nothing anywhere.")
        .font(.footnote).foregroundStyle(AppColors.textMuted)
        .setupStagger(2)
    }
    .task {
      guard SetupFixture.current == nil else { return }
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

  private var otherWay: some View {
    VStack(spacing: 4) {
      Button { withAnimation(HexMotion.reducedFade) { showsOtherWay.toggle() } } label: {
        Text("Don't see Keyboards?").underline().frame(minHeight: 44).contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("setupOtherWay")
      if showsOtherWay {
        Text("General › Keyboard › Keyboards › Add New Keyboard › OpenWhispr Local. Then tap it in that list to allow Full Access.")
          .transition(.opacity)
      }
    }
    .font(.subheadline)
    .foregroundStyle(AppColors.textMuted)
  }
}

/// What to turn on in the app's page in Settings, in the order it is done. A tick takes the place of a switch once the
/// app knows that it is on.
struct KeyboardPicture: View {
  @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 24
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  let isKeyboardOn: Bool
  let hasFullAccess: Bool

  var body: some View {
    SettingsCard {
      line(1, "Keyboards") {
        Image(systemName: "chevron.right").font(.subheadline.weight(.medium)).foregroundStyle(AppColors.textMuted)
      }
      SettingsIconDivider()
      line(2, "OpenWhispr Local") { mark(isKeyboardOn) }
      SettingsIconDivider()
      line(3, "Allow Full Access") { mark(hasFullAccess) }
    }
    .accessibilityElement()
    .accessibilityLabel("In Settings: tap Keyboards, turn on OpenWhispr Local, then turn on Allow Full Access.")
  }

  private func line(_ number: Int, _ title: String, @ViewBuilder _ end: () -> some View) -> some View {
    // One below the other with the largest texts, or the words are broken in two.
    let isLarge = dynamicTypeSize.isAccessibilitySize
    let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
    return layout {
      if !isLarge { Image(systemName: "\(number).circle").foregroundStyle(AppColors.textMuted).frame(width: iconWidth) }
      Text(title).foregroundStyle(AppColors.text).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
      end()
    }
    .font(.body)
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
    .frame(minHeight: 54)
  }

  @ViewBuilder
  private func mark(_ isOn: Bool) -> some View {
    if isOn {
      SetupMark(isDone: true)
    } else {
      Capsule().fill(AppColors.success).frame(width: 46, height: 28)
        .overlay(alignment: .trailing) { Circle().fill(.white).padding(2) }
    }
  }
}
