// Follows Hex (https://github.com/anomalyco/hex), ios/HEXMobile/OnboardingPieces.swift (commit c9dc162), with changes.
// MIT License, Copyright (c) 2026 Christopher Langton. The full notice is in NOTICE.
// Changed: colours for light too (`AppColors`), a ring where Hex has its hexagon, both models in the download's pill, and
// room for the largest texts. Left out: the pill's flight between pages, the language and the screenshot scenes.
import SwiftUI

/// The parts of a page roll in 8 pt, one after the other, and lift away together.
enum SetupMotion {
  static let travel: CGFloat = 8
  static let enter = Animation.spring(duration: 0.34, bounce: 0)
  static let exit = Animation.spring(duration: 0.26, bounce: 0)

  static func page(reduceMotion: Bool) -> AnyTransition {
    guard !reduceMotion else { return .opacity }
    return .asymmetric(
      insertion: .identity,
      removal: AnyTransition.opacity.combined(with: .offset(y: -travel)).animation(exit))
  }
}

extension View {
  /// Rolls in when its page comes, after `rank` short steps; a plain fade with Reduce Motion.
  func setupStagger(_ rank: Int) -> some View { modifier(SetupStagger(rank: rank)) }
}

private struct SetupStagger: ViewModifier {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @ViewState private var isShown = false
  let rank: Int

  func body(content: Content) -> some View {
    content
      .opacity(isShown ? 1 : 0)
      .offset(y: isShown || reduceMotion ? 0 : SetupMotion.travel)
      .onAppear {
        guard !isShown else { return }
        withAnimation(reduceMotion ? HexMotion.reducedFade : SetupMotion.enter.delay(Double(rank) * 0.05)) { isShown = true }
      }
  }
}

/// A page's title, with a tick beside it once its step is done.
struct SetupTitle: View {
  let title: String
  var isDone = false

  var body: some View {
    HStack(spacing: 10) {
      if isDone {
        Image(systemName: "checkmark.circle.fill").font(.title2.weight(.medium)).foregroundStyle(AppColors.done)
          .accessibilityHidden(true)
      }
      Text(title).font(.title.weight(.semibold)).tracking(-0.4).foregroundStyle(AppColors.text)
        .accessibilityAddTraits(.isHeader)
        .accessibilityValue(place)
    }
  }

  /// For VoiceOver, which can't see how far along the pages are.
  private var place: String {
    guard case .step(let step) = Setup.shared.screen, let index = SetupStep.allCases.firstIndex(of: step) else { return "" }
    return "Step \(index + 1) of \(SetupStep.allCases.count)"
  }
}

/// What the setup says about both downloads together.
@MainActor
struct SetupDownloadStatus {
  enum Kind { case installed, gettingReady, running, problem }

  let kind: Kind
  let text: String
  let fraction: Double
  /// There is something to start again.
  let canTryAgain: Bool

  init(_ setup: Setup, isOffline: Bool, isGettingReady: Bool) {
    let download = setup.download
    let amount = "\(ModelDownloads.size(download.here)) of \(ModelDownloads.size(download.total))"
    fraction = min(1, Double(download.here) / Double(max(1, download.total)))
    canTryAgain = !download.stopped.isEmpty
    if download.isInstalled {
      kind = isGettingReady ? .gettingReady : .installed
      text = isGettingReady ? "Getting ready…" : ""
    } else if let problem = setup.noSpace ?? download.problem {
      kind = .problem
      text = problem
    } else if canTryAgain {
      kind = .problem
      text = "Download stopped at \(amount)"
    } else if download.isChecking {
      kind = .running
      text = "Checking the download…"
    } else if isOffline {
      kind = .problem
      text = "No internet connection. The download goes on when there is one."
    } else {
      kind = .running
      text = "Downloading: \(amount)"
    }
  }
}

/// Watches what `SetupDownloadStatus` is made of.
struct WithDownloadStatus<Content: View>: View {
  @ObservedObject private var setup = Setup.shared
  @ObservedObject private var downloads = ModelDownloads.shared
  @ObservedObject private var readiness = RibbonReadiness.shared
  @ObservedObject private var connection = Connection.shared
  @ViewBuilder let content: (SetupDownloadStatus) -> Content

  var body: some View {
    content(SetupDownloadStatus(
      setup, isOffline: connection.isOffline && SetupFixture.current == nil, isGettingReady: readiness.isGettingReady))
  }
}

/// The top row: how far the download is in the middle, and the way out at the right.
struct SetupTopBar: View {
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  let showsDownload: Bool
  let leaveTitle: String
  let leave: () -> Void

  var body: some View {
    // Large texts have no room for both on one line.
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 8) {
        leaveButton.hidden()  // so that the pill is in the middle
        Spacer(minLength: 0)
        pill
        Spacer(minLength: 0)
        leaveButton.accessibilityIdentifier("setupLater")
      }
      HStack(spacing: 8) {
        pill
        Spacer(minLength: 0)
        leaveButton.accessibilityIdentifier("setupLater")
      }
      VStack(alignment: .trailing, spacing: 0) {
        leaveButton.accessibilityIdentifier("setupLater")
        pill
      }
      .frame(maxWidth: .infinity, alignment: .trailing)
    }
    .frame(minHeight: 44)
    // It never scrolls, so the largest texts would take the step's own room. iOS's bars stop growing too.
    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
  }

  private var leaveButton: some View {
    Button(action: leave) {
      Text(leaveTitle).font(.body.weight(.medium)).foregroundStyle(AppColors.textMuted)
        .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .fixedSize()
  }

  @ViewBuilder
  private var pill: some View {
    if showsDownload {
      WithDownloadStatus { status in
        if status.kind == .running || status.kind == .gettingReady {
          SetupProgressPill(status: status).fixedSize()
        } else if status.kind == .problem, dynamicTypeSize.isAccessibilitySize {
          // The card that says what is wrong is further down the page then.
          HStack(spacing: 8) {
            Image(systemName: "exclamationmark.circle.fill").foregroundStyle(AppColors.microphone)
            Text("Models").foregroundStyle(AppColors.text)
          }
          .font(.subheadline.weight(.medium))
          .padding(.horizontal, 11)
          .padding(.vertical, 4)
          .background(AppColors.card, in: Capsule())
          .fixedSize()
          .accessibilityElement()
          .accessibilityLabel(status.text)
        }
      }
    }
  }
}

/// A ring that fills while the models download, with the percentage beside it.
private struct SetupProgressPill: View {
  @ScaledMetric(relativeTo: .subheadline) private var size: CGFloat = 14
  let status: SetupDownloadStatus

  var body: some View {
    HStack(spacing: 8) {
      if status.kind == .gettingReady {
        ProgressView().controlSize(.mini).tint(AppColors.textMuted)
        Text("Getting ready").foregroundStyle(AppColors.text)
      } else {
        ZStack {
          Circle().stroke(AppColors.textMuted.opacity(0.35), lineWidth: 2)
          Circle().trim(from: 0, to: max(0.02, status.fraction))
            .stroke(AppColors.text, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            .rotationEffect(.degrees(-90))
        }
        .frame(width: size, height: size)
        Text("Models").foregroundStyle(AppColors.text)
        Text(status.fraction, format: .percent.precision(.fractionLength(0))).monospacedDigit().foregroundStyle(AppColors.textMuted)
      }
    }
    .font(.subheadline.weight(.medium))
    .padding(.horizontal, 11)
    .padding(.vertical, 4)
    .frame(minHeight: 32)
    .background(AppColors.card, in: Capsule())
    .accessibilityElement()
    .accessibilityLabel(status.text)
    .accessibilityIdentifier("setupDownload")
  }
}

/// Below a page while the download can't go on: why, and Try again where that helps.
struct SetupDownloadProblem: View {
  var body: some View {
    WithDownloadStatus { status in
      if status.kind == .problem {
        SetupCard {
          VStack(alignment: .leading, spacing: 12) {
            SetupNote(icon: "exclamationmark.circle.fill", isProblem: true, text: Text(status.text), identifier: "setupDownload")
            if status.canTryAgain { SetupTryAgain() }
          }
          .padding(16)
        }
      }
    }
  }
}

struct SetupTryAgain: View {
  var body: some View {
    SetupSecondaryButton(title: "Try again", icon: "arrow.clockwise") { Setup.shared.startMissing() }
      .accessibilityIdentifier("setupTryAgain")
  }
}

/// `SettingsCard` over the whole width.
struct SetupCard<Content: View>: View {
  @ViewBuilder let content: Content

  var body: some View { SettingsCard { content.frame(maxWidth: .infinity, alignment: .leading) } }
}

/// A short remark with an icon.
struct SetupNote: View {
  let icon: String
  var isProblem = false
  let text: Text
  let identifier: String

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      Image(systemName: icon).font(.subheadline.weight(.medium)).foregroundStyle(isProblem ? AppColors.microphone : AppColors.textMuted)
        .accessibilityHidden(true)
      text.foregroundStyle(isProblem ? AppColors.text : AppColors.textMuted).fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier(identifier)
    }
    .font(.subheadline)
    .multilineTextAlignment(.leading)
  }
}

/// The line with the lock: where what the person says goes.
struct SetupPrivacyLine: View {
  let text: String

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 6) {
      Image(systemName: "lock").font(.caption.weight(.medium)).accessibilityHidden(true)
      Text(text)
    }
    .font(.subheadline)
    .foregroundStyle(AppColors.textMuted)
  }
}

/// A thing the app needs: icon, title, a line below it, and at the right a tick once it is there.
struct SetupNeedRow<End: View>: View {
  @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 24
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  let icon: String
  let title: String
  let detail: String
  @ViewBuilder let end: End

  var body: some View {
    // One below the other, and no icon, with the largest texts, or the words are broken in two.
    let isLarge = dynamicTypeSize.isAccessibilitySize
    let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
    layout {
      if !isLarge {
        Image(systemName: icon).font(.body).foregroundStyle(AppColors.text).frame(width: iconWidth).accessibilityHidden(true)
      }
      VStack(alignment: .leading, spacing: 2) {
        Text(title).font(.body.weight(.medium)).foregroundStyle(AppColors.text)
        Text(detail).font(.subheadline).foregroundStyle(AppColors.textMuted)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      end
    }
    .multilineTextAlignment(.leading)
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
    .frame(minHeight: 64)
    .accessibilityElement(children: .combine)
  }
}

struct SetupMark: View {
  let isDone: Bool

  var body: some View {
    Image(systemName: isDone ? "checkmark.circle.fill" : "circle.dotted").font(.title3.weight(.medium))
      .foregroundStyle(isDone ? AppColors.done : AppColors.textMuted)
      .accessibilityLabel(isDone ? "Done" : "Not done yet")
  }
}

/// The one filled button of a page.
struct SetupPrimaryButton: View {
  let title: String
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Text(title).font(.headline).foregroundStyle(AppColors.page).multilineTextAlignment(.center)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 50)
        .background(AppColors.text, in: Capsule())
        .contentShape(Capsule())
    }
    .buttonStyle(SetupPressStyle())
  }
}

/// Text alone, for the second choice on a page.
struct SetupQuietButton: View {
  let title: String
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Text(title).font(.body.weight(.medium)).foregroundStyle(AppColors.text).multilineTextAlignment(.center).frame(minWidth: 44, minHeight: 44)
        .contentShape(Rectangle())
    }
    .buttonStyle(SetupPressStyle())
  }
}

struct SetupSecondaryButton: View {
  let title: String
  let icon: String
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 7) {
        Image(systemName: icon).font(.subheadline.weight(.medium)).accessibilityHidden(true)
        Text(title).font(.body.weight(.medium))
      }
      .foregroundStyle(AppColors.text)
      .padding(.vertical, 6)
      .frame(maxWidth: .infinity, minHeight: 44)
      .background(AppColors.pill, in: Capsule())
      .contentShape(Capsule())
    }
    .buttonStyle(SetupPressStyle())
  }
}

private struct SetupPressStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View { configuration.label.opacity(configuration.isPressed ? 0.7 : 1) }
}
