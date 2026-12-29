// The two pages follow Hex (https://github.com/anomalyco/hex), ios/HEXMobile/Onboarding.swift (commit c9dc162), rewritten for
// our own steps. MIT License, Copyright (c) 2026 Christopher Langton. The full notice is in NOTICE.
import SwiftUI

/// The last step: the person dictates into a field here. It waits for the models first, so that the text comes polished.
struct TryItStep: View {
  var body: some View {
    WithDownloadStatus { status in
      if status.kind == .installed { TryItField() } else { WaitingPage(status: status) }
    }
  }
}

private struct WaitingPage: View {
  let status: SetupDownloadStatus

  var body: some View {
    let isStopped = status.kind == .problem && status.canTryAgain
    SetupPage(
      title: "Almost ready",
      text: status.kind == .gettingReady
        ? "Ribbon 1 is getting ready. This takes some seconds, and only once."
        : isStopped ? "You can try dictation once both models are here." : "You can try it as soon as the download is done. It goes on while you use other apps.",
      showsProblem: false
    ) {
      VStack(spacing: 16) {
        if status.kind == .gettingReady {
          ProgressView().tint(AppColors.textMuted)
        } else {
          VStack(alignment: .leading, spacing: 8) {
            ProgressView(value: status.fraction).tint(AppColors.text).accessibilityHidden(true)
            if status.kind == .problem {
              SetupNote(icon: "exclamationmark.circle.fill", isProblem: true, text: Text(status.text), identifier: "setupDownload")
                .padding(.top, 4)
            } else {
              Text(status.text).font(.subheadline).monospacedDigit().foregroundStyle(AppColors.textMuted)
                .accessibilityIdentifier("setupDownload")
            }
          }
          if status.canTryAgain { SetupTryAgain() }
        }
      }
      .frame(maxWidth: 300)
      .setupStagger(1)
    }
  }
}

private struct TryItField: View {
  @ObservedObject private var session = DictationSession.shared
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @ViewState private var text = SetupFixture.current?.tryIt ?? .asked == .asked ? "" : "On my way, see you at ten."
  @ViewState private var began = Date()
  @ViewState private var keyboardOpened = false
  @ViewState private var hasLanded = SetupFixture.current?.tryIt == .landed
  @ViewState private var cameUnpolished = SetupFixture.current?.tryIt == .unpolished
  @ViewState private var keyboard = SetupFixture.current?.keyboard ?? .current
  /// A dictation that the keyboard does without the app, and when it was last there.
  @ViewState private var take: KeptRecording?
  @ViewState private var lastTake: KeptRecording?
  @ViewState private var takeSeen = Date.distantPast
  @FocusState private var isFocused: Bool

  private var stage: TryItStage {
    .now(
      keyboardOpened: keyboardOpened, isRecording: session.phase == .recording || (take != nil && take?.isWhole != true),
      isWriting: session.phase == .transcribing || session.phase == .cleaning || take != nil, hasLanded: hasLanded)
  }

  var body: some View {
    VStack(spacing: 0) {
      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          SetupTitle(title: hasLanded ? "You're all set" : "Try it", isDone: hasLanded)
          if hasLanded {
            Text("Dictation works like this in every app: pick this keyboard, tap Dictate and speak.")
              .font(.body).foregroundStyle(AppColors.textMuted)
          } else {
            VStack(alignment: .leading, spacing: 8) {
              line(.pickKeyboard) { Text("Hold the \(Image(systemName: "globe")) key below and pick OpenWhispr Local") }
              line(.tapDictate) { Text("Tap Dictate and say a sentence") }
              line(.speak) { Text("Tap Done when you have finished") }
            }
          }
          TextField("", text: $text, prompt: Text("Your words land here").foregroundStyle(AppColors.textMuted), axis: .vertical)
            .font(.body)
            .foregroundStyle(AppColors.text)
            .tint(AppColors.text)
            .lineLimit(2...6)
            .focused($isFocused)
            .accessibilityLabel("Your words land here")
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(AppColors.card, in: RoundedRectangle(cornerRadius: HexTheme.cardRadius, style: .continuous))
            .contentShape(Rectangle())
            .onTapGesture { isFocused = true }  // the edge of the box too
            .accessibilityIdentifier("setupTryField")
          if !hasLanded { note.padding(.horizontal, 4) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
        .padding(.bottom, 16)
      }
      .scrollBounceBehavior(.basedOnSize)
      if hasLanded {
        Button("Done", action: finish).buttonStyle(CardPrimaryButtonStyle()).accessibilityIdentifier("setupNext")
          .padding(.top, 8)
          .padding(.bottom, 12)
          .transition(.opacity)
      }
    }
    .setupStagger(0)
    .animation(HexMotion.settleAnimation(reduceMotion: reduceMotion), value: hasLanded)
    .onChange(of: text) { old, new in textChanged(from: old, to: new) }
    .task {
      isFocused = true
      guard SetupFixture.current == nil else { return }
      // The keyboard tells the app nothing when it opens or records, but it notes the time and keeps the recording.
      while !Task.isCancelled {
        keyboard = .current
        keyboardOpened = AppGroup.defaults?.double(forKey: AppGroup.keyboardSeenKey) ?? 0 >= began.timeIntervalSince1970
        take = TryItStage.keyboardTake(in: KeptRecordings.shared.list(), since: began)
        if let take { (lastTake, takeSeen) = (take, Date()) }
        try? await Task.sleep(for: .seconds(0.5))
      }
    }
  }

  @ViewBuilder
  private var note: some View {
    if cameUnpolished {
      SetupNote(
        icon: "exclamationmark.circle.fill", isProblem: true,
        text: Text("Your words are in, but they were not cleaned up this time. Try once more."), identifier: "setupUnpolished")
    } else if keyboard == .added {
      // Added, but it has never opened with Full Access: it can't tell the app that it is open either.
      SetupNote(
        icon: "keyboard",
        text: Text("Does the keyboard ask for Full Access? Tap Open Settings on it, then turn on Allow Full Access under Keyboards."),
        identifier: "setupFullAccess")
    }
  }

  private func textChanged(from old: String, to new: String) {
    guard !hasLanded else { return }
    let last = session.timings.first.flatMap { $0.date >= began ? $0 : nil }
    // The keyboard's own text comes just before its recording goes. One that was cancelled stays, and waits no longer.
    let wasGivenUp = KeptRecordings.shared.list().contains { $0.dictation == lastTake?.dictation && $0.waitsForKeyboard != true }
    let isFromKeyboard = Date().timeIntervalSince(takeSeen) < 2 && !wasGivenUp
    guard TryItStage.isDictation(from: old, to: new, hasSentDictation: last != nil || isFromKeyboard) else { return }
    if isFromKeyboard, let lastTake {
      cameUnpolished = TryItStage.cameUnpolished(
        lastTake, KeyboardOutcomeNote.about(lastTake.dictation, in: AppGroup.defaults ?? .standard))
    } else if let last {
      cameUnpolished = TryItStage.cameUnpolished(mode: last.mode, notes: last.notes)
    }
    guard !cameUnpolished else { return }
    hasLanded = true
    Setup.shared.dictated()
  }

  private func finish() {
    isFocused = false
    Setup.shared.finish()
  }

  /// One thing to do: ticked when done, faint while it is not its turn.
  private func line(_ its: TryItStage, @ViewBuilder _ text: () -> Text) -> some View {
    let isDone = stage.rawValue > its.rawValue, isNow = stage == its
    return HStack(alignment: .firstTextBaseline, spacing: 10) {
      Image(systemName: isDone ? "checkmark.circle.fill" : "\(its.rawValue + 1).circle")
        .foregroundStyle(isDone ? AppColors.done : isNow ? AppColors.text : AppColors.textMuted)
        .accessibilityLabel(isDone ? "Done" : "Step \(its.rawValue + 1)")
      text().fontWeight(isNow ? .medium : .regular).foregroundStyle(isNow ? AppColors.text : AppColors.textMuted)
    }
    .font(.body)
    .accessibilityElement(children: .combine)
  }
}
