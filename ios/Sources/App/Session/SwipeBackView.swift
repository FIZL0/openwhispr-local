import SwiftUI

/// Covers the app while the dictation keyboard has it open: it says what is happening, and how to go back when the app
/// can't do that itself.
struct SwipeBackView: View {
  let screen: ReturnToHost.Screen
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    VStack(spacing: 20) {
      Spacer()
      switch screen {
      case .starting:
        ProgressView().controlSize(.large)
        Text("Turning the microphone on…").font(.title2.bold())
      case .returning(let host):
        ProgressView().controlSize(.large)
        Text(host.map { "Going back to \($0.name)…" } ?? "Going back…").font(.title2.bold())
      case .swipeBack(let host):
        Image(systemName: "mic.fill").font(.system(size: 44)).foregroundStyle(Color.accentColor).accessibilityHidden(true)
        Text("The microphone is on").font(.title2.bold())
        Text("Swipe right along the bottom edge of the screen to go back to your app.")
        if let host {
          Button("Back to \(host.name)") { ReturnToHost.shared.open(host) }.buttonStyle(.borderedProminent).controlSize(.large)
        }
      case .failed(let message):
        Image(systemName: "mic.slash.fill").font(.system(size: 44)).foregroundStyle(.secondary).accessibilityHidden(true)
        Text("Dictation did not start").font(.title2.bold())
        Text(message)
      }
      Spacer()
      switch screen {
      case .starting, .returning: EmptyView()
      case .swipeBack, .failed: Button("Stay in OpenWhispr Local") { ReturnToHost.shared.close() }
      }
      if case .swipeBack = screen { swipe }
    }
    .multilineTextAlignment(.center)
    .padding(.horizontal, 32)
    .padding(.bottom, 12)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color(uiColor: .systemBackground))
    .accessibilityAddTraits(.isModal)
  }

  /// A hand that goes along the bottom edge, to the right.
  private var swipe: some View {
    TimelineView(.animation(paused: reduceMotion)) { time in
      let part = reduceMotion ? 0.5 : time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.8) / 1.8
      HStack(spacing: 6) {
        Image(systemName: "hand.point.up.left.fill")
        Image(systemName: "arrow.right")
      }
      .font(.title)
      .foregroundStyle(.secondary)
      .offset(x: (min(part * 1.4, 1) - 0.5) * 180)
      .opacity(reduceMotion || part < 0.8 ? 1 : 0)
    }
    .frame(height: 44)
    .accessibilityHidden(true)
  }
}

/// Puts the screen over everything while there is something to say.
struct SwipeBackCover: ViewModifier {
  @ObservedObject private var trip = ReturnToHost.shared

  func body(content: Content) -> some View {
    content.overlay { if let screen = trip.screen { SwipeBackView(screen: screen) } }
  }
}
