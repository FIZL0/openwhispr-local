import SwiftUI
import UIKit

/// Covers the app while the dictation keyboard has it open: it says what is happening, and how to go back when the app
/// can't do that itself. It looks like a page of the setup: what is going on in the middle, the buttons below.
struct SwipeBackView: View {
  let screen: ReturnToHost.Screen
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @ScaledMetric(relativeTo: .largeTitle) private var iconSize: CGFloat = 44

  var body: some View {
    GeometryReader { space in
      // An iPhone with a Home button has no edge to swipe along; iOS shows the way back at the top left there too.
      let hasHomeButton = space.safeAreaInsets.bottom == 0
      VStack(spacing: 0) {
        // The drawn iPhone takes the room that is left. When that is too little for it, the page scrolls.
        if screen.isWayBack, !hasHomeButton, !dynamicTypeSize.isAccessibilitySize {
          ViewThatFits(in: .vertical) {
            VStack(spacing: 20) {
              message(hasHomeButton: false)
              picture.frame(minHeight: 300, idealHeight: 300, maxHeight: 640)
            }
            .padding(.vertical, 16)
            .frame(maxHeight: .infinity)
            page(hasHomeButton: false)
          }
        } else {
          page(hasHomeButton: hasHomeButton)
        }
        VStack(spacing: 10) {
          // Below the largest texts there is no room left for what they are about: they scroll with it then.
          if !dynamicTypeSize.isAccessibilitySize { buttons }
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

  private func page(hasHomeButton: Bool) -> some View {
    GeometryReader { middle in
      ScrollView {
        VStack(spacing: 24) {
          // First, so that the largest texts don't push it off the screen.
          if screen.isWayBack, !hasHomeButton { picture.frame(height: min(max(middle.size.height * 0.5, 300), 420)) }
          message(hasHomeButton: hasHomeButton)
          if dynamicTypeSize.isAccessibilitySize { VStack(spacing: 10) { buttons } }
        }
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, minHeight: middle.size.height)
      }
      .scrollBounceBehavior(.basedOnSize)
    }
  }

  private var picture: some View { SwipeBackPicture(symbol: symbol.name, symbolColor: symbol.color) }

  private var symbol: (name: String, color: Color) {
    switch screen {
    case .textReady: return ("checkmark.circle.fill", AppColors.done)
    case .failed: return ("exclamationmark.circle.fill", AppColors.recording)
    case .starting, .cleaning, .returning, .swipeBack: return ("mic.fill", AppColors.microphone)
    }
  }

  private func message(hasHomeButton: Bool) -> some View {
    VStack(spacing: 10) {
      // The drawn iPhone has the symbol on its screen.
      if !screen.isWayBack || hasHomeButton {
        Group {
          switch screen {
          case .starting, .cleaning, .returning: ProgressView().controlSize(.large).tint(AppColors.textMuted)
          case .swipeBack, .textReady, .failed: Image(systemName: symbol.name).foregroundStyle(symbol.color)
          }
        }
        .font(.system(size: min(iconSize, 64)))
        .padding(.bottom, 10)
        .accessibilityHidden(true)
      }
      Text(title).font(.title.weight(.semibold)).tracking(-0.4).foregroundStyle(AppColors.text)
        .accessibilityAddTraits(.isHeader)
      if let text = text(hasHomeButton: hasHomeButton) {
        Text(text).font(.body).foregroundStyle(AppColors.textMuted)
          // VoiceOver has no picture to go with it.
          .accessibilityLabel(screen.isWayBack && !hasHomeButton ? Self.strokeInWords : text)
      }
    }
    .multilineTextAlignment(.center)
  }

  private static let strokeInWords =
    "To go back to your app, swipe up a little from the bottom edge of the screen, then right, in one stroke."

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
        : "To go back, swipe the bar up, then right."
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
