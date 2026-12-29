import SwiftUI
import UIKit

/// Covers the app while the dictation keyboard has it open: it says what is happening, and how to go back when the app
/// can't do that itself. It looks like a page of the setup: what is going on in the middle, the buttons below.
struct SwipeBackView: View {
  let screen: ReturnToHost.Screen
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @ScaledMetric(relativeTo: .largeTitle) private var iconSize: CGFloat = 44

  var body: some View {
    GeometryReader { space in
      // An iPhone with a Home button has no edge to swipe along; iOS shows the way back at the top left there too.
      let hasHomeButton = space.safeAreaInsets.bottom == 0
      VStack(spacing: 0) {
        GeometryReader { middle in
          ScrollView {
            VStack(spacing: 24) {
              message(hasHomeButton: hasHomeButton).multilineTextAlignment(.center)
              if dynamicTypeSize.isAccessibilitySize { VStack(spacing: 10) { buttons } }
            }
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, minHeight: middle.size.height)
          }
          .scrollBounceBehavior(.basedOnSize)
        }
        VStack(spacing: 10) {
          // Below the largest texts there is no room left for what they are about: they scroll with it then.
          if !dynamicTypeSize.isAccessibilitySize { buttons }
          if screen.isWayBack, !hasHomeButton { swipe }
        }
        .padding(.top, 8)
        .padding(.bottom, 12)
      }
      .frame(maxWidth: HexLayout.compactColumn)
      .padding(.horizontal, HexTheme.pageMargin)
      .frame(maxWidth: .infinity)
    }
    .background(AppColors.page.ignoresSafeArea())
    // A container, else VoiceOver finds only the last button.
    .accessibilityElement(children: .contain)
    .accessibilityAddTraits(.isModal)
    .accessibilityAction(.escape) { ReturnToHost.shared.close() }
    .onAppear(perform: tellVoiceOver)
    .onChange(of: screen) { tellVoiceOver() }
  }

  private func tellVoiceOver() { UIAccessibility.post(notification: .screenChanged, argument: nil) }

  private func message(hasHomeButton: Bool) -> some View {
    VStack(spacing: 10) {
      Group {
        switch screen {
        case .starting, .cleaning, .returning: ProgressView().controlSize(.large).tint(AppColors.textMuted)
        case .swipeBack: Image(systemName: "mic.fill").foregroundStyle(AppColors.microphone)
        case .textReady: Image(systemName: "checkmark.circle.fill").foregroundStyle(AppColors.done)
        case .failed: Image(systemName: "exclamationmark.circle.fill").foregroundStyle(AppColors.recording)
        }
      }
      .font(.system(size: min(iconSize, 64)))
      .padding(.bottom, 10)
      .accessibilityHidden(true)
      Text(title).font(.title.weight(.semibold)).tracking(-0.4).foregroundStyle(AppColors.text)
        .accessibilityAddTraits(.isHeader)
      if let text = text(hasHomeButton: hasHomeButton) { Text(text).font(.body).foregroundStyle(AppColors.textMuted) }
    }
  }

  private var title: String {
    switch screen {
    case .starting: return "Turning the microphone on…"
    case .cleaning: return "Cleaning up your text…"
    case .returning(let host): return host.map { "Going back to \($0.name)…" } ?? "Going back…"
    case .swipeBack: return "The microphone is on"
    case .textReady: return "Your text is ready"
    case .failed: return "Dictation did not start"
    }
  }

  private func text(hasHomeButton: Bool) -> String? {
    switch screen {
    case .starting, .cleaning, .returning: return nil
    case .swipeBack, .textReady:
      return hasHomeButton
        ? "Tap the name of your app at the top left of the screen to go back to it."
        : "Swipe right along the bottom edge of the screen to go back to your app."
    case .failed(let message): return message
    }
  }

  @ViewBuilder
  private var buttons: some View {
    switch screen {
    case .starting, .cleaning, .returning: EmptyView()
    case .swipeBack(let host), .textReady(let host):
      if let host { Button("Back to \(host.name)") { ReturnToHost.shared.open(host) }.buttonStyle(CardPrimaryButtonStyle()) }
      SetupQuietButton(title: "Stay in OpenWhispr Local") { ReturnToHost.shared.close() }
    case .failed: Button("Continue in OpenWhispr Local") { ReturnToHost.shared.close() }.buttonStyle(CardPrimaryButtonStyle())
    }
  }

  /// A hand that goes along the bottom edge, to the right.
  private var swipe: some View {
    TimelineView(.animation(paused: reduceMotion)) { time in
      let part = reduceMotion ? 0.5 : time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.8) / 1.8
      HStack(spacing: 6) {
        Image(systemName: "hand.point.up.left.fill")
        Image(systemName: "arrow.right")
      }
      .font(.system(size: 28))  // a picture: it does not grow with the text
      .foregroundStyle(AppColors.textMuted)
      .offset(x: (min(part * 1.4, 1) - 0.5) * 180)
      .opacity(reduceMotion || part < 0.8 ? 1 : 0)
    }
    .frame(height: 44)
    .accessibilityHidden(true)
  }
}

private extension ReturnToHost.Screen {
  var isWayBack: Bool {
    switch self {
    case .swipeBack, .textReady: return true
    case .starting, .cleaning, .returning, .failed: return false
    }
  }
}

/// Puts the screen over everything while there is something to say.
struct SwipeBackCover: ViewModifier {
  @ObservedObject private var trip = ReturnToHost.shared

  func body(content: Content) -> some View {
    content.overlay { if let screen = TripFixture.screen ?? trip.screen { SwipeBackView(screen: screen) } }
  }
}
