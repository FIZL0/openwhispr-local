import SwiftUI

/// What the screens put in and around a `SettingsCard` beside rows: buttons, small print, a problem, an empty list. The
/// buttons and the small print are the only ones of their kind: a screen with no card takes them from here too.

/// The one filled button of a screen.
struct CardPrimaryButtonStyle: ButtonStyle {
  /// Ends something that runs.
  var isEnding = false
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.headline)
      .multilineTextAlignment(.center)
      .foregroundStyle(isEnding ? .white : AppColors.page)
      .padding(.horizontal, 16)
      .padding(.vertical, 8)
      .frame(maxWidth: .infinity, minHeight: 50)
      .background(isEnding ? Self.ending : AppColors.text, in: Capsule())
      .contentShape(Capsule())
      .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.45)
  }

  /// White on it is 5.2:1, which it is not on the red of the dots.
  private static let ending = Color(red: 0xC9 / 255, green: 0x37 / 255, blue: 0x2C / 255)
}

/// A small button among others in a card, such as Copy and Delete, or at the end of a row, such as a model's Download.
struct CardSmallButtonStyle: ButtonStyle {
  /// At the end of a row: a little lower, and its title on one line.
  var isInRow = false
  /// For a button on a pill that warns without the destructive role, which has no pill.
  var color = AppColors.text
  @ScaledMetric(relativeTo: .subheadline) private var height: CGFloat = 32
  @ScaledMetric(relativeTo: .subheadline) private var rowHeight: CGFloat = 30
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    let isDestructive = configuration.role == .destructive
    configuration.label
      .font(.subheadline.weight(.medium))
      .lineLimit(isInRow ? 1 : nil)
      .foregroundStyle(isDestructive ? AppColors.recording : color)
      .padding(.horizontal, isDestructive ? 4 : 12)
      .frame(minHeight: isInRow ? rowHeight : height)
      .background(isDestructive ? Color.clear : AppColors.pill, in: Capsule())
      .contentShape(Rectangle().inset(by: isInRow ? -7 : -6))  // a finger needs 44 pt
      .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.45)
  }
}

/// Small print under a card, or in one.
struct CardNote: View {
  let text: String
  init(_ text: String) { self.text = text }

  var body: some View {
    Text(text)
      .font(.footnote)
      .foregroundStyle(AppColors.textMuted)
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, 16)
  }
}

/// Something went wrong, or with an `icon` of its own, waits for the person.
struct CardProblem: View {
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  let text: String
  var icon: String?

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      // The largest texts need the width, or words are broken in two.
      if !dynamicTypeSize.isAccessibilitySize {
        Image(systemName: icon ?? "exclamationmark.circle.fill")
          .foregroundStyle(icon == nil ? AppColors.recording : AppColors.textMuted).accessibilityHidden(true)
      }
      Text(text).foregroundStyle(AppColors.text).fixedSize(horizontal: false, vertical: true)
    }
    .font(.subheadline)
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// Something is being done.
struct CardProgress: View {
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  let text: String

  var body: some View {
    HStack(spacing: 8) {
      if !dynamicTypeSize.isAccessibilitySize { ProgressView().controlSize(.small).tint(AppColors.textMuted) }
      Text(text).font(.subheadline).foregroundStyle(AppColors.textMuted)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
  }
}

/// In place of a list with nothing in it.
struct EmptyCard: View {
  let icon: String
  let title: String
  let note: String

  var body: some View {
    SettingsCard {
      VStack(spacing: 6) {
        Image(systemName: icon).font(.title2).foregroundStyle(AppColors.textMuted).padding(.bottom, 4).accessibilityHidden(true)
        Text(title).font(.body.weight(.medium)).foregroundStyle(AppColors.text)
        Text(note).font(.subheadline).foregroundStyle(AppColors.textMuted)
      }
      .multilineTextAlignment(.center)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, 24)
      .padding(.vertical, 28)
      .accessibilityElement(children: .combine)
    }
  }
}
