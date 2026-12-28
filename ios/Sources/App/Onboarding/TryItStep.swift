import SwiftUI

/// The last step: the person dictates into a field here. It waits for the models first, so that the text comes polished.
struct TryItStep: View {
  @ObservedObject private var setup = Setup.shared
  @ObservedObject private var downloads = ModelDownloads.shared
  @ObservedObject private var readiness = RibbonReadiness.shared

  var body: some View {
    if setup.download.isInstalled, !readiness.isGettingReady {
      TryItField()
    } else {
      SetupPage(
        icon: "arrow.down.circle", title: "Almost there",
        text: setup.download.isInstalled
          ? "Ribbon 1 is getting ready. This takes some seconds, and only once."
          : "You can try it as soon as the download is done. It goes on while you use other apps."
      ) {}
    }
  }
}

private struct TryItField: View {
  @ObservedObject private var session = DictationSession.shared
  @ViewState private var text = ""
  @ViewState private var began = Date()
  @ViewState private var keyboardOpened = false
  @ViewState private var hasLanded = false
  @ViewState private var cameUnpolished = false
  @ViewState private var keyboard = KeyboardSetup.current
  @FocusState private var isFocused: Bool

  private var stage: TryItStage {
    .now(
      keyboardOpened: keyboardOpened, isRecording: session.phase == .recording,
      isWriting: session.phase == .transcribing || session.phase == .cleaning, hasLanded: hasLanded)
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        Text(hasLanded ? "You're all set" : "Try it").font(.title.bold()).accessibilityAddTraits(.isHeader)
        if hasLanded {
          Text("Dictation works like this in every app: pick this keyboard, tap Dictate and speak.")
            .foregroundStyle(.secondary)
        } else {
          line(.pickKeyboard) { Text("Hold the \(Image(systemName: "globe")) key below and pick OpenWhispr Local") }
          line(.tapDictate) { Text("Tap Dictate and say a sentence") }
          line(.speak) { Text("Tap Done when you have finished") }
          if cameUnpolished {
            Text("Your words are in, but they were not cleaned up this time. Try once more.").foregroundStyle(.red)
              .accessibilityIdentifier("setupUnpolished")
          } else if keyboard == .added {
            // Added, but it has never opened with Full Access: it can't tell the app that it is open either.
            Text("Does the keyboard ask for Full Access? Tap Open Settings on it, then turn on Allow Full Access under Keyboards.")
              .font(.footnote).foregroundStyle(.secondary).accessibilityIdentifier("setupFullAccess")
          }
        }
        TextField("Your words land here", text: $text, axis: .vertical)
          .lineLimit(2...6)
          .focused($isFocused)
          .padding(12)
          .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
          .accessibilityIdentifier("setupTryField")
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, 24)
      .padding(.top, 8)
    }
    .scrollBounceBehavior(.basedOnSize)
    .safeAreaInset(edge: .bottom) {
      if hasLanded {
        Button { setup() } label: { Text("Done").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6) }
          .buttonStyle(.borderedProminent)
          .controlSize(.large)
          .accessibilityIdentifier("setupNext")
          .padding(.horizontal, 24)
          .padding(.vertical, 12)
          .background(Color(uiColor: .systemBackground))
      }
    }
    .onChange(of: text) { old, new in
      guard !hasLanded, let last = session.timings.first,
        TryItStage.isDictation(from: old, to: new, hasSentDictation: last.date >= began)
      else { return }
      cameUnpolished = TryItStage.cameUnpolished(mode: last.mode, notes: last.notes)
      guard !cameUnpolished else { return }
      hasLanded = true
      Setup.shared.dictated()
    }
    .task {
      isFocused = true
      // The keyboard tells the app nothing when it opens, but it notes the time.
      while !Task.isCancelled {
        keyboard = .current
        keyboardOpened = AppGroup.defaults?.double(forKey: AppGroup.keyboardSeenKey) ?? 0 >= began.timeIntervalSince1970
        try? await Task.sleep(for: .seconds(0.5))
      }
    }
  }

  private func setup() {
    isFocused = false
    Setup.shared.finish()
  }

  /// One thing to do: ticked when done, faint while it is not its turn.
  private func line(_ its: TryItStage, @ViewBuilder _ text: () -> Text) -> some View {
    let isDone = stage.rawValue > its.rawValue, isNow = stage == its
    return HStack(alignment: .firstTextBaseline, spacing: 10) {
      Image(systemName: isDone ? "checkmark.circle.fill" : "\(its.rawValue + 1).circle.fill")
        .foregroundStyle(isDone ? Color.green : isNow ? Color.accentColor : Color.secondary)
        .accessibilityLabel(isDone ? "Done" : "Step \(its.rawValue + 1)")
      text().fontWeight(isNow ? .semibold : .regular).foregroundStyle(isNow ? Color.primary : Color.secondary)
    }
    .accessibilityElement(children: .combine)
  }
}
